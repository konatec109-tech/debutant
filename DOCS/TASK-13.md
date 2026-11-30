# BE-13 — Domaine `Kpay.Ledger` et Ressources Immuables (`Transfer` & `Entry`)

## Contexte & Objectif Système
Dans un noyau bancaire, on ne stocke jamais un solde modifiable directement sur un compte : un solde n'est que la résultante mathématique d'écritures comptables immuables en partie double (*double-entry ledger*). Chaque mouvement financier génère un `Transfer` regroupant au minimum deux écritures (`Entry`) de somme algébrique nulle (`SUM(credits) == SUM(debits)`).

## Fichiers concernés
- `lib/kpay/ledger.ex` (créer — Domaine Ash)
- `lib/kpay/ledger/transfer.ex` (créer — Ressource Ash)
- `lib/kpay/ledger/entry.ex` (créer — Ressource Ash)
- `config/config.exs` (ajouter `Kpay.Ledger` dans `ash_domains`)
- `priv/repo/migrations/*_create_ledger_tables.exs` (générer via `mix ash.codegen`)
- `test/kpay/ledger/schema_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Ressource `Kpay.Ledger.Transfer` (table `ledger_transfers`)
Cette ressource est **append-only** (aucune action `update` ni `destroy`).

| Attribut | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `kind` | `:atom` | `allow_nil?: false`, `one_of: [:topup, :p2p_offline, :p2p_online, :payout, :fee, :expiry]` |
| `idempotency_key` | `:string` | `allow_nil?: false`, unique globalement (`all_tenants?: true`, ex: `"topup:<id>"`, `"offline:<tx_id>"`) |
| `metadata` | `:map` | `default: %{}` |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` (immuable) |

### 2. Ressource `Kpay.Ledger.Entry` (table `ledger_entries`)
Chaque ligne représente un débit ou un crédit sur un **compte comptable** identifié par une chaîne typée (`ledger_account`).

| Attribut | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `transfer_id` | `belongs_to :transfer` | `allow_nil?: false`, FK `on_delete: :restrict` |
| `ledger_account` | `:string` | `allow_nil?: false`, regex `~r/^(account:[0-9a-f-]{36}|float:[a-z0-9-]+|fees:[a-z0-9-]+)$/` |
| `direction` | `:atom` | `allow_nil?: false`, `one_of: [:credit, :debit]` |
| `amount` | `:integer` | `allow_nil?: false`, `constraints: [min: 1]` |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` |

### 3. Contraintes SQL bas niveau (Comment faire)
- Ajoute dans `postgres` de `Entry` :
  ```elixir
  check_constraints do
    check_constraint :amount, "ledger_entries_amount_positive", check: "amount > 0"
  end
  ```
- Déclare `identity :unique_idempotency_key, [:idempotency_key], all_tenants?: true` sur `Transfer` pour garantir au niveau PostgreSQL qu'aucune opération financière ne peut être comptabilisée deux fois.

## Hors périmètre
- Fonction transactionnelle `post_transfer/4` (traitée dans BE-14).
- Expiration des lots de crédit (traitée dans le Lot 5).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_ledger_tables && MIX_ENV=test mix ecto.migrate && mix test test/kpay/ledger/schema_test.exs`

Cas obligatoires :
- `enforces_positive_amount_in_db` : insérer `amount: 0` ou `-500` échoue via Ash ET via SQL brut (`Postgrex.Error`).
- `enforces_ledger_account_format` : `"account:<uuid>"`, `"float:abj-2026-10"`, `"fees:abj-2026-10"` acceptés ; `"invalid_acct"` rejeté.
- `enforces_idempotency_key_uniqueness` : deux `Transfer` avec la même `idempotency_key` → erreur d'unicité.
