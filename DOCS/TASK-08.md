# BE-08 — Sessions et Tokens d'Authentification (`Kpay.Accounts.ApiToken`)

## Contexte & Objectif Système
Une fois l'OTP validé, l'application mobile reçoit un jeton d'accès opaque (ou signé) lié au compte et au pilote. Contrairement à un JWT pur impossible à invalider avant expiration, un token adossé à la table `api_tokens` permet de révoquer instantanément une session compromise ou gelée.

## Fichiers concernés
- `lib/kpay/accounts/api_token.ex` (créer — Ressource Ash)
- `lib/kpay/accounts/auth.ex` (créer — Orchestrateur `verify_otp_and_login/3` et `authenticate_token/1`)
- `lib/kpay/accounts.ex` (modifier)
- `priv/repo/migrations/*_create_api_tokens.exs` (générer via `mix ash.codegen`)
- `test/kpay/accounts/auth_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `api_tokens`

| Attribut / Relation | Type | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `account_id` | `belongs_to :account` | `allow_nil?: false`, FK `on_delete: :restrict` |
| `token_hash` | `:string` | `allow_nil?: false`, unique, `sensitive?: true` |
| `expires_at` | `:utc_datetime_usec` | `allow_nil?: false` (ex: `now + 30 jours`) |
| `revoked_at` | `:utc_datetime_usec` | `allow_nil?: true` |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` |

### 2. Flux d'émission et de vérification (Comment faire)
- **Émission (`ApiToken` action `create :issue`) :**
  1. Génère 32 octets aléatoires : `raw_token = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)`.
  2. Calcule le hash SHA-256 : `token_hash = :crypto.hash(:sha256, raw_token) |> Base.encode16(case: :lower)`.
  3. Enregistre `token_hash` en base et expose `raw_token` via `Ash.Resource.put_metadata(token, :raw_token, raw_token)`.
- **Orchestrateur `Kpay.Accounts.Auth.authenticate_token(raw_token)` :**
  1. Calcule `token_hash` depuis `raw_token`.
  2. Recherche le token en base (sans filtre de tenant initial, en chargeant `:account` et `:pilot`).
  3. Vérifie : token existant, `is_nil(token.revoked_at)`, `DateTime.compare(DateTime.utc_now(), token.expires_at) == :lt`, et `token.account.status == :active`.
  4. Retourne `{:ok, account}` (avec `account.pilot` préchargé) ou `{:error, :unauthorized | :account_frozen}`.

## Hors périmètre
- Refresh tokens séparés.
- Plug Phoenix HTTP (traité dans le Bloc 5).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen api_tokens && MIX_ENV=test mix ecto.migrate && mix test test/kpay/accounts/auth_test.exs`

Cas obligatoires :
- `issue_and_authenticate_token_ok` : le `raw_token` retourné authentifie le compte et retourne `{:ok, account}`.
- `rejects_revoked_or_expired_token` : un token révoqué (`revoked_at` posé) ou expiré retourne `{:error, :unauthorized}`.
- `blocks_authentication_when_account_frozen` : geler le compte après émission du token → `authenticate_token` retourne `{:error, :account_frozen}`.
