# BE-19 — Domaine `Kpay.Funding` et Ressource `Kpay.Funding.Topup` (table `topups`)

## Contexte & Objectif Système
Avant de pouvoir payer hors ligne en Bluetooth, un client charge son portefeuille numérique depuis Mobile Money (Wave, Orange Money) ou auprès d'un agent agréé. Chaque demande de rechargement crée un `Topup` en état `:requested` qui porte un code de référence unique et verrouille la tarification du pilote au moment de l'initiation.

## Fichiers concernés
- `lib/kpay/funding.ex` (créer — Domaine Ash)
- `lib/kpay/funding/topup.ex` (créer — Ressource Ash)
- `config/config.exs` (ajouter `Kpay.Funding` dans `ash_domains`)
- `priv/repo/migrations/*_create_topups.exs` (générer via `mix ash.codegen`)
- `test/kpay/funding/topup_schema_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `topups`

| Attribut / Relation | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `account_id` | `belongs_to :account` | `allow_nil?: false`, FK `on_delete: :restrict` |
| `reference` | `:string` | `allow_nil?: false`, unique globalement (`all_tenants?: true`, ex: `"TOP-202611-XXXXXX"`) |
| `amount` | `:integer` | `allow_nil?: false`, `constraints: [min: 100]` (montant net crédité) |
| `fee_amount` | `:integer` | `allow_nil?: false`, `default: 0`, `constraints: [min: 0]` |
| `provider` | `:atom` | `allow_nil?: false`, `one_of: [:wave, :orange_money, :agent_cash]` |
| `provider_ref` | `:string` | `allow_nil?: true` (référence externe renvoyée par Wave/OM) |
| `status` | `:atom` | `allow_nil?: false`, `default: :requested`, `one_of: [:requested, :confirmed, :expired, :failed]` |
| `expires_at` | `:utc_datetime_usec` | `allow_nil?: false` (`now + 900s` = 15 min) |
| `confirmed_at` / `confirmed_by_id` | `datetime / uuid` | nullable (rempli par webhook ou admin finance) |
| `transfer_id` | `belongs_to :transfer` | nullable (rempli uniquement lors de `:confirm`) |
| `inserted_at` / `updated_at` | `utc_datetime_usec` | `timestamps(type: :utc_datetime_usec)` |

### 2. Identités et Contraintes SQL (Comment faire)
- Déclare `identity :unique_reference, [:reference], all_tenants?: true`.
- Ajoute une identité unique partielle sur `provider_ref` (lorsqu'il n'est pas `nil`) dans `postgres`:
  ```elixir
  identity_wheres_to_sql unique_provider_ref: "provider_ref IS NOT NULL"
  ```
  et `identity :unique_provider_ref, [:provider_ref], all_tenants?: true` pour empêcher qu'un même reçu Wave ne soit validé deux fois.

## Hors périmètre
- Transitions d'état `request` et `confirm` (traitées dans BE-20 et BE-21).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_topups && MIX_ENV=test mix ecto.migrate && mix test test/kpay/funding/topup_schema_test.exs`

Cas obligatoires :
- `enforces_minimum_amount_and_providers` : `amount: 50` (< 100) ou `provider: :paypal` → `{:error, %Ash.Error.Invalid{}}`.
- `enforces_unique_reference_and_provider_ref` : deux topups confirmés avec le même `provider_ref` → erreur d'unicité.
