# BE-23 — Middleware d'Idempotence HTTP (`KpayWeb.Plugs.Idempotency`)

## Contexte & Objectif Système
Sur les réseaux mobiles instables en Côte d'Ivoire, une application mobile peut perdre la connexion juste après avoir envoyé un `POST /devices` ou un `POST /topups` et renvoyer automatiquement la même requête avec le même en-tête `Idempotency-Key`. Ce Plug intercepte les requêtes d'écriture, verrouille la clé en cours d'exécution et rejoue exactement la réponse HTTP d'origine sans réexécuter l'action.

## Fichiers concernés
- `lib/kpay/idempotency.ex` (créer — Domaine Ash)
- `lib/kpay/idempotency/record.ex` (créer — Ressource Ash, table `idempotency_records`)
- `lib/kpay/idempotency/purge.ex` (créer — Worker Oban de nettoyage > 24h)
- `lib/kpay_web/plugs/idempotency.ex` (créer — `Plug`)
- `priv/repo/migrations/*_create_idempotency_records.exs` (générer via `mix ash.codegen`)
- `test/kpay_web/plugs/idempotency_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Ressource `Kpay.Idempotency.Record` (table `idempotency_records`)

| Attribut | Type | Contraintes |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `scope` | `:string` | requis (ex: `"#{account_id}:#{method}:#{request_path}"`) |
| `idempotency_key` | `:string` | requis, max 128 caractères |
| `request_hash` | `:string` | requis (SHA-256 du corps JSON canonique) |
| `state` | `:atom` | `one_of: [:in_progress, :completed]`, défaut `:in_progress` |
| `response_status` | `:integer` | nullable |
| `response_body` | `:string` | nullable |
| `inserted_at` | `utc_datetime_usec` | indexé pour purge > 24h |

- Identité unique : `identity :unique_scope_key, [:scope, :idempotency_key]`.

### 2. Algorithme du Plug (`KpayWeb.Plugs.Idempotency`) (Comment faire)
1. Si `conn.method` n'est pas dans `["POST", "PUT", "PATCH"]` ou que l'en-tête `idempotency-key` est absent → laisse passer (`conn`).
2. Calcule `request_hash = :crypto.hash(:sha256, raw_body) |> Base.encode16(case: :lower)`.
3. Tente d'insérer un `Record` en `:in_progress`.
   - **Si l'insertion réussit :** Enregistre un callback `Plug.Conn.register_before_send/2` qui sauvegarde `conn.status` et `conn.resp_body` et passe le `Record` en `:completed`.
   - **Si conflit d'unicité (`Record` déjà présent) :**
     - Si `existing.request_hash != request_hash` → renvoie `422 Unprocessable Entity` (`idempotency_key_reused_with_different_payload`).
     - Si `existing.state == :in_progress` → renvoie `409 Conflict` (`request_already_in_progress`).
     - Si `existing.state == :completed` → renvoie immédiatement `send_resp(conn, existing.response_status, existing.response_body)` et `halt(conn)`.

## Hors périmètre
- Idempotence sur les requêtes `GET`.

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen idempotency && MIX_ENV=test mix ecto.migrate && mix test test/kpay_web/plugs/idempotency_test.exs`

Cas obligatoires :
- `replays_cached_response_for_identical_retry` : 2 requêtes identiques avec la même clé → le contrôleur n'est exécuté qu'une fois, les 2 réponses sont identiques.
- `rejects_same_key_with_different_body` : même `Idempotency-Key` avec un montant différent → `422`.
- `returns_409_when_concurrent_request_in_progress` : clé bloquée en `:in_progress` → `409`.
