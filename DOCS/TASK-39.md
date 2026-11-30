# BE-39 — Endpoints Appareils & Certificats (`DeviceController` & `CertificateJSON`)

## Contexte & Objectif Système
Cette tâche expose les deux endpoints critiques permettant à un téléphone d'ancrer sa clé publique matérielle Ed25519 et d'obtenir ou renouveler son certificat hors ligne de 24 heures.

## Fichiers concernés
- `lib/kpay_web/controllers/device_controller.ex` (créer)
- `lib/kpay_web/controllers/certificate_json.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/device_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Routes et Contrats JSON

| Méthode | Route | Pipeline | Réponses attendues |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/devices` | `:api_authenticated` + `Idempotency` | `201 %{device_id, certificate, server_public_key}` ; `400 validation_failed` ; `403 terms_required / account_frozen / forbidden` ; `409 device_already_enrolled / pilot_closed` |
| `POST` | `/api/v1/devices/:device_id/certificate` | `:api_authenticated` | `200 %{certificate}` ; `403 account_frozen` ; `404 not_found` ; `409 pilot_closed` ; `410 device_revoked` |

- **`CertificateJSON` :** Formate `%{payload_b64, signature_b64, issued_at, expires_at}` (dates au format ISO-8601 UTC). `server_public_key` est encodée en hexadécimal minuscule (64 caractères).

### 2. Orchestration dans `DeviceController` (Comment faire)
- **`create/2` (`POST /devices`) :**
  1. Appelle `Device` action `:enroll` avec `%{public_key, platform, app_version}`, `actor: current_account`, `tenant: tenant`.
  2. Si l'enrôlement réussit (`{:ok, device}`), appelle immédiatement `Kpay.Payments.Certificates.issue(device)`.
  3. Retourne `201 Created` avec `device.id`, le certificat signé et `Base.encode16(Kpay.Crypto.server_public_key(), case: :lower)`.
- **`renew/2` (`POST /devices/:device_id/certificate`) :**
  1. Charge le `Device` par `id` avec `actor: current_account`, `tenant: tenant`. Si introuvable ou appartenant à un autre compte → `404 not_found`.
  2. Appelle `Kpay.Payments.Certificates.issue(device)`.
  3. Traduit `{:error, :device_revoked}` en HTTP **`410 Gone`**, `{:error, :pilot_closed}` en **`409 Conflict`**, et `{:error, :account_frozen}` en **`403 Forbidden`**.

## Hors périmètre
- Révocation d'appareil par l'utilisateur depuis l'application mobile (passe par le support admin).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/device_controller_test.exs`

Cas obligatoires :
- `enroll_ok_returns_201_with_verifiable_certificate` : client avec `12_500` FCFA → `201`, signature vérifiable avec `server_public_key`.
- `enroll_terms_required_returns_403` : CGU non acceptées → `403 terms_required`.
- `enroll_same_key_returns_409_even_after_revocation` : réenrôler une clé déjà connue → `409 device_already_enrolled`.
- `renew_revoked_device_returns_410` : appareil révoqué → `410 device_revoked`.
- `renew_other_account_device_returns_404` : client B appelant `/devices/:id_client_a/certificate` → `404 not_found`.
- `renew_while_pilot_closing_returns_200_and_closed_returns_409` : vérifie les deux statuts de pilote.
