# BE-36 — Relevé Comptable Marchand (`Kpay.Payouts.Statement.build/3`)

## Contexte & Objectif Système
Les marchands doivent pouvoir consulter leur activité quotidienne (ventes encaissées hors ligne, reversements déjà reçus et solde actuel disponible) sur une période donnée depuis leur application mobile.

## Fichiers concernés
- `lib/kpay/payouts/statement.ex` (créer — Agrégation comptable en lecture)
- `test/kpay/payouts/statement_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `Kpay.Payouts.Statement.build/3`
```elixir
@spec build(
        merchant :: Kpay.Accounts.Account.t(),
        from_date :: Date.t() | nil,
        to_date :: Date.t() | nil
      ) ::
        {:ok, %{
          from: String.t(),
          to: String.t(),
          sales_count: non_neg_integer(),
          sales_total: non_neg_integer(),
          paid_out_total: non_neg_integer(),
          balance: integer(),
          days: [%{date: String.t(), count: non_neg_integer(), total: non_neg_integer()}]
        }}

        | {:error, :forbidden | :invalid_date_range}
```

### 2. Règles d'agrégation SQL (Comment faire)
1. **Garde d'accès :** Vérifie `merchant.role == :merchant` (sinon `{:error, :forbidden}`).
2. **Fenêtre de dates :**
   - Si `from_date` ou `to_date` est `nil`, utilise par défaut les **30 derniers jours** (`to = Date.utc_today()`, `from = Date.add(to, -29)`).
   - Vérifie `Date.compare(to, from) != :lt` et `Date.diff(to, from) <= 92` (maximum 92 jours d'écart, sinon `{:error, :invalid_date_range}`).
3. **Ventes encaissées (`sales_count`, `sales_total`, `days`) :**
   - Requête SQL sur `offline_transactions` où `payee_account_id == merchant.id`, `status in [:settled, :covered]` (les ventes couvertes par le fonds de garantie comptent bien pour le marchand), et `occurred_at` dans l'intervalle `[from 00:00:00Z, to 23:59:59Z]`.
   - Groupe par jour UTC (`DATE(occurred_at)`), trié par date croissante (`ORDER BY date ASC`), en omettant les jours sans vente.
4. **Reversements reçus (`paid_out_total`) :**
   - Somme des `amount` sur `payouts` où `account_id == merchant.id`, `status == :paid`, et `paid_at` dans la période.
5. **Solde instantané (`balance`) :**
   - Appelle `Kpay.Ledger.balance("account:#{merchant.id}")` à l'instant T (indépendamment des dates `from`/`to`).

## Hors périmètre
- Export PDF ou CSV du relevé.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payouts/statement_test.exs && mix precommit`

Cas obligatoires :
- `builds_accurate_statement_with_settled_and_covered_sales` : 2 ventes `:settled` (`1_000` et `2_000`) + 1 vente `:covered` (`500`) + 1 payout `:paid` (`1_500`) → `sales_count == 3`, `sales_total == 3_500`, `paid_out_total == 1_500`, `balance == 2_000`.
- `rejects_inverted_or_too_wide_date_range` : `to < from` ou écart de `93` jours → `{:error, :invalid_date_range}`.
- `forbids_non_merchant_account` : appeler avec un `:client` → `{:error, :forbidden}`.
