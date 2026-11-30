# BE-46 — API Admin : Gestion des Pilotes et des Droits d'Accès (`AdminPilotController`)

## Contexte & Objectif Système
Permet au `superadmin` de créer de nouveaux pilotes régionaux, d'ajuster leurs règles financières (`cert_ttl_hours`, `fee_bps`, `max_balance`, `terms_version`), de piloter leur cycle de vie (`activate`, `begin_closing`, `close`) et d'assigner des administrateurs opérationnels ou financiers à chaque pilote.

## Fichiers concernés
- `lib/kpay_web/controllers/admin/pilot_controller.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/admin/pilot_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### Routes à exposer sous `/api/v1/admin`

| Méthode | Route | Rôle requis | Réponses |
| :--- | :--- | :--- | :--- |
| `GET` | `/pilots` | Tous admins (filtré par `PilotAccess`) | `200 %{items}` |
| `POST` | `/pilots` | `:superadmin` uniquement | `201 %{pilot}` ; `400/422 validation_failed` |
| `PATCH` | `/pilots/:id/rules` | `:superadmin` uniquement | `200 %{pilot}` ; `409 pilot_rules_locked` |
| `POST` | `/pilots/:id/transition` | `:superadmin` uniquement | `200 %{pilot}` (`action: "activate" \| "begin_closing" \| "close"`) ; `422 invalid_transition` |
| `POST` | `/pilots/:id/admins` | `:superadmin` uniquement | `201 %{access}` (`account_id`) ; `403/422` |

## Hors périmètre
- Suppression d'un pilote.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/admin/pilot_controller_test.exs`

Cas obligatoires :
- `superadmin_creates_and_activates_pilot` : création en `:draft` puis transition `activate` → `:active`.
- `finance_admin_sees_only_assigned_pilots_in_index` : `GET /pilots` ne retourne que les pilotes autorisés.
- `non_superadmin_cannot_create_pilot_or_change_rules` : `:finance` ou `:operator` → `403`.
