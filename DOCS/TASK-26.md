# BE-26 — Fabrique de Certificats Hors Ligne (`Kpay.Payments.Certificates.issue/1`)

## Contexte & Objectif Système
Pour autoriser un téléphone à effectuer des paiements hors ligne pendant 24 heures (ou la durée configurée sur son pilote), le serveur émet un certificat signé contenant l'identité de l'appareil, l'identifiant du compte, le nom affiché vérifié, le code du pilote, et le montant maximum dépensable (`spendable`) calculé depuis le Grand Livre au moment de l'émission.

## Fichiers concernés
- `lib/kpay/payments.ex` (créer — Domaine Ash)
- `lib/kpay/payments/certificates.ex` (créer — Service d'émission de certificats)
- `config/config.exs` (ajouter `Kpay.Payments` dans `ash_domains`)
- `test/kpay/payments/certificates_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `Kpay.Payments.Certificates.issue/1`
```elixir
@spec issue(Kpay.Accounts.Device.t()) ::
        {:ok, %{
          payload_b64: String.t(),
          signature_b64: String.t(),
          issued_at: DateTime.t(),
          expires_at: DateTime.t()
        }}

        | {:error, :device_revoked | :account_frozen | :pilot_closed | :validation_failed | term()}
```

### 2. Règles métier et construction du `fields_map` (Comment faire)
1. **Préchargement & Gardes de sécurité :**
   - Précharge `:account` et `:pilot` sur `device` (`Ash.load!(device, [:account, :pilot], authorize?: false)`).
   - Vérifie dans l'ordre strict :
     1. `device.status != :active` → `{:error, :device_revoked}`.
     2. `account.status != :active` → `{:error, :account_frozen}`.
     3. `pilot.status not in [:active, :closing]` → `{:error, :pilot_closed}` (un pilote `:draft` ou `:closed` n'émet plus de certificats).
     4. Valide `account.display_name` (doit être une chaîne non vide de 2 à 40 octets UTF-8 sans `"|"` ni caractère de contrôle → sinon `{:error, :validation_failed}`).
2. **Calcul du solde dépensable (`spendable`) :**
   - Si `account.role == :merchant` → `spendable = 0` (un marchand encaisse hors ligne mais n'émet pas de paiements clients).
   - Si `account.role == :client` → `spendable = max(0, Kpay.Ledger.balance("account:#{account.id}"))`.
3. **Horodatage et TTL dynamique du pilote :**
   - `issued_at = DateTime.utc_now() |> DateTime.truncate(:second)`
   - `expires_at = DateTime.add(issued_at, pilot.cert_ttl_hours * 3600, :second)`
4. **Assemblage de `fields_map` (Version v2) :**
   ```elixir
   fields_map = %{
     cert_version: 2,
     device_id: device.id,
     device_public_key: device.public_key,
     account_id: account.id,
     role: Atom.to_string(account.role),
     display_name: account.display_name,
     pilot_code: pilot.code,
     spendable: spendable,
     issued_at: DateTime.to_iso8601(issued_at),
     expires_at: DateTime.to_iso8601(expires_at)
   }
   ```
5. **Signature & Mise à jour du `Device` :**
   - Appelle `{:ok, %{payload: payload, signature: signature}} = Kpay.Crypto.sign_cert(fields_map)`.
   - Met à jour le `Device` via l'action `:renew_certificate` (`issued_at: issued_at, expires_at: expires_at`, en passant `actor: account`).
   - Retourne `{:ok, %{payload_b64: Base.encode64(payload), signature_b64: Base.encode64(signature), issued_at: issued_at, expires_at: expires_at}}`.

## Hors périmètre
- Stockage des certificats signés en base de données (les certificats sont régénérables à la demande ; seules les dates `last_cert_issued_at` / `last_cert_expires_at` sont persistées sur `Device`).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payments/certificates_test.exs`

Cas obligatoires :
- `enroll_ok_client_certificate` : client avec solde `12_500`, pilote `cert_ttl_hours: 24`, `pilot_code: "abj-2026-10"` → `spendable == 12_500`, `expires_at - issued_at == 86_400`, `cert_version == 2`, `pilot_code == "abj-2026-10"`, signature Ed25519 vérifiable avec `Kpay.Crypto.verify/3`.
- `merchant_certificate_has_zero_spendable_and_display_name` : marchand `"Boutique Fatou"` → `display_name == "Boutique Fatou"`, `spendable == 0`.
- `cert_rules_from_pilot_ttl` : pilote configuré avec `cert_ttl_hours: 12` → `expires_at - issued_at == 43_200` s.
- `cert_refused_for_revoked_frozen_or_closed_pilot` : teste les 3 cas d'erreur exacts (`:device_revoked`, `:account_frozen`, `:pilot_closed`).
- `cert_refused_for_invalid_display_name` : compte forcé en base (`Repo.update_all`) avec `"Fatou|Shop"` → `{:error, :validation_failed}`.
- `cert_issued_while_closing_but_refused_when_closed` : pilote en `:closing` → `{:ok, cert}` ; pilote en `:closed` → `{:error, :pilot_closed}`.
