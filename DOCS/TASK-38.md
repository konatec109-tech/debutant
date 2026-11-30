# BE-38 — Endpoints d'Authentification OTP & Profil Mobile (`AuthController` & `ProfileController`)

## Contexte & Objectif Système
Cette tâche expose les routes d'entrée de l'application mobile : demande d'OTP (`POST /auth/otp/request`), vérification et connexion (`POST /auth/otp/verify`), acceptation des CGU (`POST /profile/accept-terms`) et mise à jour du nom affiché (`PATCH /profile`).

## Fichiers concernés
- `lib/kpay_web/controllers/auth_controller.ex` (créer)
- `lib/kpay_web/controllers/profile_controller.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/auth_controller_test.exs` (créer)
- `test/kpay_web/controllers/profile_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Routes à déclarer dans `lib/kpay_web/router.ex`

| Méthode | Route | Pipeline | Réponses attendues |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/auth/otp/request` | `:api_public` | `200 %{challenge_id, expires_in: 300}` ; `400 validation_failed` ; `404 not_found` (pilote/compte inconnu) |
| `POST` | `/api/v1/auth/otp/verify` | `:api_public` | `200 %{token, account}` ; `401 invalid_otp_code` ; `403 account_frozen` ; `429 otp_max_attempts` |
| `POST` | `/api/v1/profile/accept-terms` | `:api_authenticated` | `200 %{account}` ; `400 validation_failed` ; `403 account_frozen` |
| `PATCH` | `/api/v1/profile` | `:api_authenticated` | `200 %{account}` ; `400 validation_failed` ; `403 account_frozen` |

### 2. Règles d'implémentation (Comment faire)
- **`POST /auth/otp/request` :** Prend `%{pilot_code, phone}`. Résout le pilote par `code`, vérifie que le compte existe dans ce pilote (sinon `404` pour éviter le spam SMS sur des numéros non inscrits), crée l'`OtpChallenge` et retourne `200` avec `challenge_id` (jamais le code en clair dans la réponse HTTP en production).
- **`POST /auth/otp/verify` :** Prend `%{challenge_id, code}`. Vérifie le défi via `OtpChallenge.verify`, émet un `ApiToken`, et retourne `{token: raw_token, account: %{id, phone, role, display_name, terms_version_accepted, pilot_code}}`.

## Hors périmètre
- Envoi réel de SMS via passerelle opérateur.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/auth_controller_test.exs test/kpay_web/controllers/profile_controller_test.exs`

Cas obligatoires :
- `full_otp_login_and_terms_acceptance_flow` : demande OTP → vérifie OTP → reçoit le token → appelle `POST /profile/accept-terms` → `terms_version_accepted` mis à jour.
- `wrong_otp_returns_401_and_locks_after_3_tries` : 3 échecs → `429 otp_max_attempts`.
- `update_profile_sanitizes_display_name` : `"Boutique Fatou"` → `200` ; `"Fatou|Shop"` → `400 validation_failed`.
