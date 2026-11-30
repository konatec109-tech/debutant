# BE-37 — Plug d'Authentification Bearer, Contexte Tenant et Normalisation d'Erreurs API

## Contexte & Objectif Système
L'application mobile communique avec le serveur via une API REST JSON stricte. Chaque endpoint protégé doit extraire le jeton `Authorization: Bearer <token>`, authentifier le compte actif, injecter automatiquement `current_account` et le `tenant` (`account.pilot_id`) dans `conn.assigns`, et traduire toute erreur Ash ou métier (`:account_frozen`, `:device_revoked`, `:pilot_closed`, `:terms_required`) en un contrat JSON uniforme.

## Fichiers concernés
- `lib/kpay_web/plugs/authenticate.ex` (créer — Plug d'extraction et validation Bearer)
- `lib/kpay_web/controllers/error_json.ex` (créer ou mettre à jour — Mapping des erreurs HTTP)
- `lib/kpay_web/router.ex` (modifier — pipelines `:api_public` et `:api_authenticated`)
- `test/kpay_web/plugs/authenticate_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Plug `KpayWeb.Plugs.Authenticate` (Comment faire)
1. Extrait l'en-tête `Plug.Conn.get_req_header(conn, "authorization")`.
2. Vérifie le préfixe `"Bearer " <> raw_token` (insensible à la casse sur `Bearer`).
3. Appelle `Kpay.Accounts.Auth.authenticate_token(raw_token)` :
   - Si `{:ok, account}` : assigne `:current_account` (`account`) et `:tenant` (`account.pilot_id`), puis appelle `Ash.PlugHelpers.set_actor(conn, account)` et `Ash.PlugHelpers.set_tenant(conn, account.pilot_id)`.
   - Si `{:error, :account_frozen}` : répond `403` avec `%{error: %{code: "account_frozen", message: "Account is frozen"}}` et `halt(conn)`.
   - Si `{:error, _}` ou en-tête absent : répond `401` avec `%{error: %{code: "unauthorized", message: "Invalid or missing bearer token"}}` et `halt(conn)`.

### 2. Table de correspondance des erreurs HTTP (`KpayWeb.ErrorJSON`)
Toute erreur retournée par les contrôleurs API doit suivre le format `{ "error": { "code": "<snake_case>", "message": "<description>" } }` :

| Code HTTP | Code interne (`error.code`) | Déclencheur |
| :--- | :--- | :--- |
| `400` | `validation_failed` | Format invalide (téléphone, clé hex, plage de dates, JSON mal formé) |
| `401` | `unauthorized` | Token absent, expiré ou révoqué |
| `403` | `terms_required` / `account_frozen` / `forbidden` | CGU non acceptées, compte gelé ou rôle non autorisé |
| `404` | `not_found` | Ressource inexistante ou appartenant à un autre compte/pilote |
| `409` | `device_already_enrolled` / `pilot_closed` / `payout_already_prepared` | Conflit d'unicité ou pilote fermé |
| `410` | `device_revoked` | Tentative d'utiliser ou renouveler un appareil révoqué |
| `422` | `insufficient_funds` / `max_balance_exceeded` / `amount_out_of_range` | Règle financière violée |

## Hors périmètre
- Authentification par cookie ou session navigateur (réservée au back-office).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/plugs/authenticate_test.exs`

Cas obligatoires :
- `authenticates_valid_bearer_and_sets_ash_actor_and_tenant` : requête avec token valide → `conn.assigns.current_account` et `conn.assigns.tenant` peuplés.
- `returns_401_when_token_missing_or_revoked` : sans header ou token révoqué → `401` + `error.code == "unauthorized"`.
- `returns_403_account_frozen_when_account_locked` : compte gelé → `403` + `error.code == "account_frozen"`.
