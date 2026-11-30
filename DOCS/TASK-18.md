# BE-18 — Lots de Crédit et Expiration Automatique (`Kpay.Ledger.CreditLot`)

## Contexte & Objectif Système
Dans le cadre réglementaire des pilotes de monnaie électronique expérimentale, les fonds chargés par un client ont une durée de validité limitée (ex: 90 jours). Lorsqu'un client dépense de l'argent, les lots les plus anciens sont consommés en premier (règle comptable **FIFO** — *First In, First Out*), et les fonds non dépensés à l'échéance expirent automatiquement vers un compte de récupération du pilote.

## Fichiers concernés
- `lib/kpay/ledger/credit_lot.ex` (créer — Ressource Ash)
- `lib/kpay/ledger/lots.ex` (créer — Logique FIFO et expiration)
- `lib/kpay/ledger/expire_credits.ex` (créer — Worker Oban horaire)
- `priv/repo/migrations/*_create_credit_lots.exs` (générer via `mix ash.codegen`)
- `test/kpay/ledger/credit_lots_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Ressource `Kpay.Ledger.CreditLot` (table `credit_lots`)

| Attribut | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `account_id` | `belongs_to :account` | `allow_nil?: false`, FK `on_delete: :restrict` |
| `transfer_id` | `belongs_to :transfer` | `allow_nil?: false` (le topup d'origine) |
| `initial_amount` | `:integer` | `allow_nil?: false`, `min: 1` |
| `remaining_amount` | `:integer` | `allow_nil?: false`, `min: 0` |
| `expires_at` | `:utc_datetime_usec` | `allow_nil?: false` |
| `expired_at` | `:utc_datetime_usec` | `allow_nil?: true` |

### 2. Consommation FIFO et Worker Oban `ExpireCredits` (Comment faire)
- **Consommation FIFO (`Lots.consume_fifo!(account_id, amount)`) :**
  - Dans une transaction verrouillant le compte (`lock_account!`), récupère tous les lots du compte où `remaining_amount > 0` et `is_nil(expired_at)`, triés par `order_by: [asc: :expires_at, asc: :inserted_at]`.
  - Déduit `amount` en entamant les lots les plus proches de l'expiration en premier.
- **Expiration horaire (`Kpay.Ledger.ExpireCredits` — `use Oban.Worker, queue: :ledger`) :**
  - Sélectionne tous les lots où `remaining_amount > 0`, `is_nil(expired_at)` et `expires_at <= now`.
  - Pour chaque lot, verrouille le compte, poste un `Transfer` de type `:expiry` (`[{"account:#{lot.account_id}", :debit, lot.remaining_amount}, {"float:#{pilot.code}", :credit, lot.remaining_amount}]`), puis met `remaining_amount: 0` et `expired_at: now`.

## Hors périmètre
- Notification push envoyée à l'utilisateur avant expiration.

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen credit_lots && MIX_ENV=test mix ecto.migrate && mix test test/kpay/ledger/credit_lots_test.exs`

Cas obligatoires :
- `consumes_oldest_lot_first_fifo` : lot A (`5_000`, expire J+10) et lot B (`5_000`, expire J+30) ; dépense de `7_000` → lot A passe à `0`, lot B passe à `3_000`.
- `expires_only_remaining_unspent_amount` : lot de `10_000` dont `6_000` ont été dépensés arrive à échéance → seuls les `4_000` restants sont débités vers `float:<pilot_code>`.
- `expire_job_is_idempotent` : exécuter `ExpireCredits.perform/1` deux fois de suite ne débite pas les `4_000` une seconde fois.
