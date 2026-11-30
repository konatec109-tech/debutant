# BE-31 — Ressource `Kpay.Payments.OfflineTransaction` (table `offline_transactions`) et Anti-Rejeu

## Contexte & Objectif Système
Lors d'un paiement hors ligne en Bluetooth, le téléphone du payeur génère un identifiant unique (`tx_id`, UUID v4), signe l'ordre de paiement avec la clé privée matérielle de son téléphone, et le transmet au téléphone du marchand avec son certificat serveur de 24h. Dès que le marchand (ou le payeur) retrouve du réseau, il soumet ce paquet au serveur. La table `offline_transactions` garantit qu'un même `tx_id` ne peut jamais être réglé deux fois.

## Fichiers concernés
- `lib/kpay/payments/offline_transaction.ex` (créer — Ressource Ash)
- `lib/kpay/payments.ex` (modifier — ajouter `OfflineTransaction`)
- `priv/repo/migrations/*_create_offline_transactions.exs` (générer via `mix ash.codegen`)
- `test/kpay/payments/offline_tx_schema_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `offline_transactions`

| Attribut / Relation | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire serveur |
| `tx_id` | `:uuid` | `allow_nil?: false`, unique globalement (`all_tenants?: true`, nonce généré par l'app) |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `payer_account_id` | `belongs_to :payer_account` (`Account`) | `allow_nil?: false`, FK `on_delete: :restrict` |
| `payee_account_id` | `belongs_to :payee_account` (`Account`) | `allow_nil?: false`, FK `on_delete: :restrict` |
| `payer_device_public_key` | `:string` | `allow_nil?: false`, regex `~r/^[0-9a-f]{64}$/` |
| `amount` | `:integer` | `allow_nil?: false`, `constraints: [min: 1]` |
| `fee_amount` | `:integer` | `allow_nil?: false`, `default: 0`, `constraints: [min: 0]` |
| `status` | `:atom` | `allow_nil?: false`, `one_of: [:settled, :covered, :rejected]` |
| `rejection_reason` | `:string` | `allow_nil?: true` (ex: `"invalid_signature"`, `"revoked_device"`, `"expired_cert"`) |
| `payer_signature_b64` | `:string` | `allow_nil?: false` |
| `occurred_at` | `:utc_datetime_usec` | `allow_nil?: false` (timestamp signé par le payeur) |
| `transfer_id` | `belongs_to :transfer` | `allow_nil?: true` (nul si `:rejected`) |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` (date de synchronisation serveur) |

### 2. Contraintes SQL & Immutabilité (Comment faire)
- **Append-only strict :** Aucune action `update` ni `destroy` sur `OfflineTransaction`. Une fois synchronisée et tranchée (`:settled`, `:covered` ou `:rejected`), une transaction hors ligne est figée pour l'audit.
- **Unicité du nonce (`tx_id`) :** Déclare `identity :unique_tx_id, [:tx_id], all_tenants?: true` pour bloquer tout rejeu au niveau PostgreSQL.

## Hors périmètre
- Vérification cryptographique des paquets hors ligne (traitée dans BE-32).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_offline_transactions && MIX_ENV=test mix ecto.migrate && mix test test/kpay/payments/offline_tx_schema_test.exs`

Cas obligatoires :
- `enforces_unique_tx_id_globally` : insérer deux transactions avec le même `tx_id` → erreur d'unicité PostgreSQL.
- `enforces_positive_amount` : `amount: 0` ou `-100` → `{:error, %Ash.Error.Invalid{}}`.
