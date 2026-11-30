# BE-35 — Ressource `Kpay.Payouts.Payout` (table `payouts`) et Règle des 4 Yeux

## Contexte & Objectif Système
Les marchands encaissent les ventes hors ligne sans plafond de solde. Pour leur reverser leurs recettes en argent mobile (Wave) ou espèces sans risque de détournement interne, un processus de contrôle à **4 yeux** (*maker-checker*) est imposé : un premier administrateur Finance prépare le reversement (`:prepared`), et un **second administrateur Finance distinct** du même pilote effectue le virement réel et marque le reversement comme payé (`:paid`).

## Fichiers concernés
- `lib/kpay/payouts.ex` (créer — Domaine Ash)
- `lib/kpay/payouts/payout.ex` (créer — Ressource Ash)
- `lib/kpay/payouts/checks/not_preparer.ex` (créer — `Ash.Policy.SimpleCheck`)
- `config/config.exs` (ajouter `Kpay.Payouts` dans `ash_domains`)
- `priv/repo/migrations/*_create_payouts.exs` (générer via `mix ash.codegen`)
- `test/kpay/payouts/payout_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `payouts`

| Attribut / Relation | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `account_id` | `belongs_to :account` | `allow_nil?: false` (le marchand bénéficiaire) |
| `amount` | `:integer` | `allow_nil?: false`, `constraints: [min: 1]` |
| `status` | `:atom` | `allow_nil?: false`, `default: :prepared`, `one_of: [:prepared, :paid, :cancelled]` |
| `prepared_at` / `prepared_by_id` | `datetime / uuid` | requis à la création (`relate_actor(:prepared_by)`) |
| `paid_at` / `paid_by_id` | `datetime / uuid` | nullable (remplis lors de `:mark_paid`) |
| `cancelled_at` / `cancelled_by_id` | `datetime / uuid` | nullable (remplis lors de `:cancel`) |
| `cancel_reason` | `:string` | nullable, requis pour `:cancel` |
| `reference` | `:string` | nullable, unique (`identity :unique_reference, [:reference], all_tenants?: true`), requis pour `:mark_paid` |
| `note` | `:string` | nullable |
| `transfer_id` | `belongs_to :transfer` | nullable |

### 2. Un seul reversement `:prepared` ouvert par marchand (Comment faire)
- Ajoute dans `postgres` de `Payout` un index unique partiel PostgreSQL :
  ```elixir
  custom_indexes do
    index [:account_id], unique: true, where: "status = 'prepared'", name: "payouts_one_open_prepared_per_merchant_index"
  end
  ```
- Ainsi, PostgreSQL interdit atomiquement toute double préparation simultanée pour le même marchand.

### 3. Transitions, Règle des 4 Yeux et Comptabilité
- **`create :prepare` :**
  - Vérifie que `pilot.status != :draft` (les reversements sont autorisés en `:active`, `:closing` et `:closed` jusqu'à solde = 0, mais interdits en `:draft`).
  - Vérifie que le compte cible a `role == :merchant`.
  - Verrouille le marchand (`Kpay.Ledger.lock_account!(merchant.id)`), calcule `balance = Kpay.Ledger.balance("account:#{merchant.id}")`, et vérifie `amount <= balance` (puisqu'aucun autre `:prepared` n'est ouvert grâce à l'index unique partiel). Sinon → `{:error, field: :amount, message: "payout_exceeds_balance"}`.
  - Pose `prepared_at: DateTime.utc_now()` et `prepared_by_id: actor.id`. **N'écrit rien dans le Grand Livre.**
- **`update :mark_paid` :**
  - Policy : `actor.role == :admin`, `actor.admin_role in [:finance, :superadmin]`, `PilotAccess`, **ET** check `Kpay.Payouts.Checks.NotPreparer` (`prepared_by_id != actor.id`, sinon `%Ash.Error.Forbidden{}`).
  - Idempotence : si `status == :paid` et `reference == arg(:reference)`, retourne `{:ok, changeset.data}`.
  - Transaction : verrouille le marchand, revérifie `amount <= balance`, appelle `Kpay.Ledger.post_transfer(pilot.id, :payout, "payout:#{payout.id}", [{"account:#{merchant.id}", :debit, amount}, {"float:#{pilot.code}", :credit, amount}])`, pose `status: :paid`, `paid_at`, `paid_by_id`, `reference`, `transfer_id`.
- **`update :cancel` :**
  - Autorisé pour tout admin Finance/Superadmin du pilote (y compris le préparateur) tant que `status == :prepared`. Exige `cancel_reason` non vide. Aucune écriture comptable.

## Hors périmètre
- Virement automatique via API Wave.
- Reversement partiel d'un montant préparé.

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_payouts && MIX_ENV=test mix ecto.migrate && mix test test/kpay/payouts/payout_test.exs`

Cas obligatoires :
- `same_admin_prepare_and_mark_paid_forbidden` : admin A prépare puis A appelle `mark_paid` → `%Ash.Error.Forbidden{}`, statut reste `:prepared`, 0 écriture ledger.
- `two_admins_four_eyes_paid_ok` : admin A prépare `10_000`, admin B (même pilote) appelle `mark_paid` avec `"WAVE-TX-01"` → `:paid`, solde marchand `-10_000`, `float:<pilot_code>` crédité de `+10_000`, 1 seul `Transfer`.
- `forbids_second_open_prepared_payout_for_same_merchant` : préparation de `5_000` ouverte, nouvelle préparation de `1_000` → échoue (contrainte d'unicité partielle).
- `cancel_by_preparer_frees_merchant_for_new_prepare` : A prépare puis A annule avec motif → `:cancelled`, 0 écriture, une nouvelle préparation réussit ensuite.
- `payout_allowed_even_when_pilot_closed` : pilote en `:closed`, marchand avec `15_000` → `prepare` et `mark_paid` réussissent jusqu'à solde = `0`.
