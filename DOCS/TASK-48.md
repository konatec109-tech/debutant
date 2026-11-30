# BE-48 — API Admin Finance : Reversements Marchands à 4 Yeux (`AdminPayoutController`)

## Contexte & Objectif Système
Expose le flux complet des reversements marchands à double validation (4 yeux) : consultation des marchands éligibles au paiement (`merchants_to_pay`), préparation d'un reversement par un premier admin Finance, validation du virement Wave et marquage comme payé par un second admin Finance distinct, ou annulation avec motif.

## Fichiers concernés
- `lib/kpay_web/controllers/admin/payout_controller.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/admin/payout_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### Routes à exposer sous `/api/v1/admin/pilots/:pilot_id`

| Méthode | Route | Rôle requis | Réponses |
| :--- | :--- | :--- | :--- |
| `GET` | `/payouts/to-pay` | `:operator`, `:finance`, `:superadmin` | `200 %{merchants: [%{id, display_name, phone, balance, open_prepared_amount}]}` |
| `GET` | `/payouts` | `:operator`, `:finance`, `:superadmin` | `200 %{items}` (filtrable par `?status=prepared\|paid\|cancelled`) |
| `POST` | `/payouts/prepare` | `:finance`, `:superadmin` | `201 %{payout}` (`account_id, amount, note`) ; `409 payout_already_prepared` ; `422 payout_exceeds_balance` |
| `POST` | `/payouts/:id/mark-paid` | `:finance`, `:superadmin` | `200 %{payout}` (`reference`) ; `403 forbidden` (si même admin que préparateur) ; `422` |
| `POST` | `/payouts/:id/cancel` | `:finance`, `:superadmin` | `200 %{payout}` (`reason`) ; `422 validation_failed` |

## Hors périmètre
- Paiement groupé en lot de plusieurs marchands en un seul clic.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/admin/payout_controller_test.exs`

Cas obligatoires :
- `four_eyes_enforced_over_http` : admin A appelle `POST /payouts/prepare` (`201`), puis admin A appelle `POST /payouts/:id/mark-paid` → `403 forbidden` ; admin B (du même pilote) appelle `mark-paid` → `200`, solde marchand débité, écriture comptable enregistrée.
- `returns_409_when_merchant_already_has_prepared_payout` : double préparation → `409 payout_already_prepared`.
- `returns_422_when_amount_exceeds_merchant_balance` : préparation > solde → `422 payout_exceeds_balance`.
