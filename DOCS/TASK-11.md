# BE-11 — Renouvellement des Dates de Certificat (`:renew_certificate`) et Policies `Device`

## Contexte & Objectif Système
Les timestamps `last_cert_issued_at` et `last_cert_expires_at` d'un appareil ne doivent jamais être modifiables directement par une requête HTTP externe : ils sont mis à jour exclusivement par le service interne d'émission de certificats (`Certificates.issue/1`), uniquement si l'appareil est actif et que le pilote n'est pas clôturé.

## Fichiers concernés
- `lib/kpay/accounts/device.ex` (modifier — ajouter `:renew_certificate` et le bloc `policies`)
- `test/kpay/accounts/device_policies_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Action interne `update :renew_certificate`
- **Signature :** `accept([])`, `require_atomic?(false)`.
- **Arguments internes :**
  - `argument(:issued_at, :utc_datetime_usec, allow_nil?: false)`
  - `argument(:expires_at, :utc_datetime_usec, allow_nil?: false)`
- **Validations :**
  1. Vérifie que `changeset.data.status == :active` (sinon `{:error, field: :status, message: "device_revoked"}`).
  2. Charge `:pilot` sur `changeset.data` (`Ash.load!(changeset.data, :pilot, authorize?: false)`) et vérifie que `device.pilot.status in [:active, :closing]` (le renouvellement reste autorisé pendant `:closing` pour permettre aux utilisateurs d'écouler leur solde, mais interdit en `:draft` ou `:closed` → `{:error, field: :pilot_id, message: "pilot_closed"}`).
- **Changements :** `set_attribute(:last_cert_issued_at, arg(:issued_at))` et `set_attribute(:last_cert_expires_at, arg(:expires_at))`.

### 2. Verrouillage des `policies` sur `Device` (Comment faire)
**Attention :** Ne jamais écrire `policy always() do forbid_if always() end`, car Ash exige que toutes les policies qui matchent autorisent. Sans policy qui matche, Ash refuse déjà par défaut.
- `policy action(:enroll)` :
  - `forbid_if actor_attribute_equals(:role, :admin)`
  - `forbid_unless Kpay.Accounts.Checks.ActiveAccount`
  - `forbid_unless Kpay.Accounts.Checks.TermsAccepted`
  - `authorize_if always()`
- `policy action(:renew_certificate)` :
  - `forbid_unless Kpay.Accounts.Checks.ActiveAccount`
  - `authorize_if expr(account_id == ^actor(:id))`
- `policy action(:revoke)` :
  - `forbid_unless actor_attribute_equals(:role, :admin)`
  - `authorize_if Kpay.Accounts.Checks.PilotAccess`
- `policy action_type(:read)` :
  - `authorize_if Kpay.Accounts.Checks.PilotAccess`
  - `authorize_if expr(account_id == ^actor(:id))`

## Hors périmètre
- Endpoint HTTP `POST /devices/{id}/certificate` (traité dans le Bloc 5).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/accounts/device_policies_test.exs`

Cas obligatoires :
- `enroll_admin_forbidden` : un admin tentant `:enroll` → `%Ash.Error.Forbidden{}`.
- `enroll_frozen_forbidden` : un compte `:frozen` tentant `:enroll` → `%Ash.Error.Forbidden{}`.
- `enroll_terms_required_forbidden` : un compte avec `terms_version_accepted: nil` ou `"v0.9"` → `%Ash.Error.Forbidden{}`.
- `renew_revoked_rejected` : renouveler un appareil `:revoked` → échoue avec `"device_revoked"`.
- `renew_allowed_when_pilot_closing_but_forbidden_when_closed` : renouvellement réussit en `:closing`, échoue avec `"pilot_closed"` en `:closed`.
- `cross_account_read_and_renew_forbidden` : client B ne peut ni lire ni renouveler l'appareil de client A.
