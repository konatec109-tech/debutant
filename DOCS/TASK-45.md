# BE-45 — Plug d'Autorisation Admin (`RequireAdmin`) et Routes Back-Office API

## Contexte & Objectif Système
Les opérations d'administration (gestion des pilotes, support client, validation des rechargements espèces et exécution des reversements marchands) passent par un espace d'API dédié `/api/v1/admin/*`, protégé par un contrôle d'accès strict vérifiant le rôle `:admin`, son sous-rôle (`:operator`, `:finance`, `:superadmin`) et son rattachement au pilote ciblé.

## Fichiers concernés
- `lib/kpay_web/plugs/require_admin.ex` (créer — Plug de filtrage RBAC admin)
- `lib/kpay_web/router.ex` (modifier — scope `/api/v1/admin`)
- `test/kpay_web/plugs/require_admin_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Crée le Plug `KpayWeb.Plugs.RequireAdmin` prenant en option `roles: [:operator, :finance, :superadmin]`.
2. Vérifie que `conn.assigns.current_account` a `role == :admin` et `admin_role in allowed_roles`. Sinon renvoie `403 Forbidden` (`%{error: %{code: "forbidden", message: "Insufficient admin privileges"}}`) et `halt(conn)`.
3. Si la route contient `:pilot_id` ou `:pilot_code`, résout le pilote et vérifie `Kpay.Accounts.Checks.PilotAccess.match?(current_account, %{resource_record: pilot}, [])`. Sinon `403 Forbidden`.

## Hors périmètre
- Interface web LiveView (l'API JSON est consommée par le back-office).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/plugs/require_admin_test.exs`

Cas obligatoires :
- `blocks_client_and_merchant_with_403` : un client ou marchand appelant `/api/v1/admin/*` → `403`.
- `blocks_operator_from_finance_only_routes` : un `:operator` appelant une route réservée à `[:finance, :superadmin]` → `403`.
- `blocks_admin_from_unassigned_pilot` : un admin du pilote A appelant `/api/v1/admin/pilots/:pilot_b/...` → `403`.
