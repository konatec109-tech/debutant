# BE-47 — API Admin Support : Comptes, Appareils Perdus et Topups (`AdminSupportController`)

## Contexte & Objectif Système
Lorsqu'un utilisateur perd son téléphone au marché ou signale une fraude, le support client (`operator`, `finance` ou `superadmin` du pilote) doit pouvoir rechercher son compte par téléphone, geler/dégeler le compte, révoquer son appareil actif (ce qui met immédiatement à jour la CRL globale), et valider les rechargements en espèces.

## Fichiers concernés
- `lib/kpay_web/controllers/admin/support_controller.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/admin/support_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### Routes à exposer sous `/api/v1/admin/pilots/:pilot_id`

| Méthode | Route | Rôle requis | Réponses |
| :--- | :--- | :--- | :--- |
| `GET` | `/accounts?phone=` | `:operator`, `:finance`, `:superadmin` | `200 %{account, balance, devices}` ; `404 not_found` |
| `POST` | `/accounts/:id/freeze` | `:operator`, `:finance`, `:superadmin` | `200 %{account}` |
| `POST` | `/accounts/:id/unfreeze` | `:finance`, `:superadmin` | `200 %{account}` |
| `POST` | `/devices/:id/revoke` | `:operator`, `:finance`, `:superadmin` | `200 %{device}` (`reason: "lost" \| "fraud" \| "admin"`) ; `409 already_revoked` |
| `POST` | `/topups/:id/confirm` | `:finance`, `:superadmin` | `200 %{topup}` (`provider_ref`) ; `422 invalid_transition` |

## Hors périmètre
- Création manuelle d'écritures comptables arbitraires hors topup/payout.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/admin/support_controller_test.exs`

Cas obligatoires :
- `revoke_lost_device_updates_global_crl_immediately` : appel `POST /devices/:id/revoke` avec `reason: "lost"` → `200`, puis `GET /api/v1/crl` contient la clé et `version` a augmenté de 1.
- `operator_can_freeze_and_revoke_but_cannot_confirm_topup` : `:operator` → `200` sur freeze/revoke, `403` sur `topups/:id/confirm`.
- `cross_pilot_device_revocation_returns_403_or_404` : un admin du pilote A ne peut pas révoquer un appareil du pilote B.
