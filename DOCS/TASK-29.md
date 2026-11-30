# BE-29 — Service CRL Signée (`Kpay.Payments.Crl`), Cache `:persistent_term` et Hook `Device.revoke`

## Contexte & Objectif Système
Les téléphones hors ligne téléchargent périodiquement la liste noire officielle (CRL) signée par le serveur. Pour supporter des milliers de requêtes `GET /crl` par minute sans solliciter PostgreSQL, la CRL signée est mise en cache en mémoire vive (`:persistent_term`), invalidée instantanément à chaque révocation d'appareil, et régénérée toutes les heures par un job Oban pour que son horodatage `issued_at` reste toujours frais (< 24h).

## Fichiers concernés
- `lib/kpay/payments/crl.ex` (créer — Construction, signature et cache)
- `lib/kpay/payments/refresh_crl.ex` (créer — Worker Oban horaire)
- `lib/kpay/accounts/device.ex` (modifier — hook `after_action` sur `:revoke`)
- `config/config.exs` (ajouter le cron Oban horaire pour `RefreshCrl`)
- `test/kpay/payments/crl_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `Kpay.Payments.Crl`
```elixir
@spec current() :: %{
        version: non_neg_integer(),
        issued_at: String.t(),
        revoked_public_keys: [String.t()],
        signature_b64: String.t()
      }
@spec invalidate_cache() :: :ok
```

### 2. Construction déterministe et Cache `:persistent_term` (Comment faire)
1. **Lecture en cache (`current/0`) :**
   - Vérifie `:persistent_term.get({__MODULE__, :cached_crl}, nil)`. Si présent, retourne la map immédiatement en O(1) sans requête SQL.
2. **Reconstruction si cache vide (`rebuild!/0`) :**
   - Interroge la table `revocations` :
     - `version`: `COALESCE(MAX(crl_version), 0)` (vaut `0` s'il n'y a encore aucune révocation).
     - `revoked_public_keys`: liste de toutes les `public_key` triées par ordre lexicographique croissant (`ORDER BY public_key ASC`).
   - Génère `issued_at = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()`.
   - Signe via `Kpay.Crypto.sign_crl(%{version: version, issued_at: issued_at, revoked_public_keys: revoked_public_keys})`.
   - Assemble la map finale avec `signature_b64: Base.encode64(signature)`, la stocke via `:persistent_term.put({__MODULE__, :cached_crl}, crl)` et la retourne.
3. **Invalidation (`invalidate_cache/0`) :**
   - Appelle `:persistent_term.erase({__MODULE__, :cached_crl})` et retourne `:ok`.

### 3. Liaison atomique avec `Device.revoke`
- Dans `lib/kpay/accounts/device.ex`, ajoute un hook `after_action` sur l'action `update :revoke` :
  1. Insère l'enregistrement correspondant dans `Kpay.Payments.Revocation` (`device_id: device.id`, `public_key: device.public_key`, `reason: device.revoked_reason`) à l'intérieur de la même transaction SQL.
  2. Appelle `Kpay.Payments.Crl.invalidate_cache()` une fois l'insertion réussie.

## Hors périmètre
- Endpoint HTTP `GET /crl` (traité dans le Bloc 8).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payments/crl_test.exs`

Cas obligatoires :
- `empty_crl_starts_at_version_zero` : base vide → `version == 0`, `revoked_public_keys == []`, signature Ed25519 valide.
- `revoked_device_appears_in_crl_sorted_and_increments_version` : révoquer 2 appareils dans deux pilotes différents (pilote A et pilote B) → `Crl.current()` contient les 2 clés triées alphabétiquement, `version == 2`, signature valide.
- `crl_is_stable_between_calls_without_revocation` : deux appels consécutifs à `Crl.current()` retournent exactement la même version, la même liste et le même `issued_at` (provenant du cache).
- `refresh_crl_worker_regenerates_timestamp` : exécuter `RefreshCrl.perform(%Oban.Job{})` invalide le cache et régénère une CRL fraîchement signée.
