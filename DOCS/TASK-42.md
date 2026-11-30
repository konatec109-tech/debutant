# BE-42 — Endpoints Financiers Mobiles (`BalanceController`, `PayoutController`, `StatementController`)

## Contexte & Objectif Système
Cette tâche clôture l'API mobile en exposant la consultation du solde et de l'historique récent (`GET /balance`), la liste des reversements payés pour les marchands (`GET /payouts` avec pagination par curseur *keyset*), et le relevé d'activité marchand (`GET /merchant/statement`).

## Fichiers concernés
- `lib/kpay_web/controllers/balance_controller.ex` (créer)
- `lib/kpay_web/controllers/payout_controller.ex` (créer)
- `lib/kpay_web/controllers/statement_controller.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/mobile_finance_controllers_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Routes et Contrats JSON

| Méthode | Route | Accès | Réponses attendues |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/balance` | `:client` ou `:merchant` | `200 %{balance, currency: "XOF", recent_entries}` |
| `GET` | `/api/v1/payouts` | `:merchant` uniquement | `200 %{items: [%{id, amount, paid_at, reference}], next_cursor}` ; `403 forbidden` si `:client` |
| `GET` | `/api/v1/merchant/statement?from=&to=` | `:merchant` uniquement | `200 Statement` ; `400 validation_failed` ; `403 forbidden` si `:client` |

- **Sécurité explicite :** Aucune route `POST /payouts` ne doit exister sur l'API mobile (un marchand ne peut jamais initier lui-même un reversement ; un appel `POST /api/v1/payouts` doit retourner `404`).

### 2. Pagination Keyset sur `GET /payouts` (Comment faire)
- Interroge uniquement les `Payout` où `account_id == current_account.id` et `status == :paid`, triés par `order_by: [desc: :paid_at, desc: :id]`, limite `20` éléments (ou `limit` passé en query param, max `50`).
- Utilise la pagination par curseur natif d'Ash (`page: [limit: limit, after: cursor]`) pour garantir des performances constantes O(1) sans `OFFSET` SQL lent.

## Hors périmètre
- Endpoints d'administration (`prepare`, `mark_paid`, `cancel` — traités dans le Lot 9).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/mobile_finance_controllers_test.exs && mix precommit`

Cas obligatoires :
- `merchant_post_payouts_returns_404` : `POST /api/v1/payouts` → `404`.
- `list_my_payouts_returns_only_paid_for_authenticated_merchant` : masque les `:prepared`, `:cancelled` et les payouts d'autres marchands.
- `get_statement_returns_totals_and_rejects_client_with_403` : vérifie `sales_count`, `sales_total`, `paid_out_total`, `balance` pour un marchand, et `403` pour un client.
