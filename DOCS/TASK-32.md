# BE-32 — Vérificateur Cryptographique de Paquet Hors Ligne (`Kpay.Payments.OfflineVerifier`)

## Contexte & Objectif Système
Avant d'inscrire la moindre écriture dans le Grand Livre lors d'une synchronisation Bluetooth, le serveur doit vérifier la chaîne de confiance cryptographique complète de chaque paiement hors ligne : authenticité du certificat du payeur signé par le serveur, validité temporelle au moment du paiement (`occurred_at`), absence de révocation du téléphone à cet instant, et authenticité de la signature Ed25519 du payeur sur l'ordre de virement.

## Fichiers concernés
- `lib/kpay/payments/offline_verifier.ex` (créer — Module pur de vérification cryptographique)
- `test/kpay/payments/offline_verifier_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `Kpay.Payments.OfflineVerifier.verify_packet/1`
```elixir
@type raw_packet :: %{
        tx_id: String.t(),
        payer_cert_payload_b64: String.t(),
        payer_cert_signature_b64: String.t(),
        payee_account_id: String.t(),
        amount: pos_integer(),
        occurred_at: String.t(),
        payer_signature_b64: String.t()
      }

@spec verify_packet(raw_packet()) ::
        {:ok, verified_tx :: map()}

        | {:error, :invalid_cert_signature | :cert_expired_at_tx_time | :device_revoked_before_tx | :invalid_payer_signature | :malformed_packet}
```

### 2. Les 5 étapes de vérification stricte (Comment faire)
1. **Décodage Base64 & JSON du certificat payeur :**
   - Décode `payer_cert_payload_b64` et `payer_cert_signature_b64` via `Base.decode64/1`.
   - Vérifie la signature serveur : `Kpay.Crypto.verify(cert_payload, cert_sig, Kpay.Crypto.server_public_key())`. Si `false` → `{:error, :invalid_cert_signature}`.
   - Parse le JSON du certificat (`Jason.decode/1`) pour extraire `device_id`, `device_public_key`, `account_id` (`payer_account_id`), `pilot_code`, `spendable`, `issued_at`, `expires_at`.
2. **Cohérence temporelle (`occurred_at` dans la fenêtre du certificat) :**
   - Parse `occurred_at`, `issued_at` et `expires_at` en `DateTime`.
   - Vérifie que `occurred_at >= issued_at` et `occurred_at <= expires_at` (avec une tolérance d'horloge de 60 secondes maximum). Sinon → `{:error, :cert_expired_at_tx_time}`.
3. **Vérification de révocation antérieure (`Revocation`) :**
   - Recherche si une révocation existe en base pour `device_id` (ou `device_public_key`).
   - Si l'appareil a été révoqué **avant** `occurred_at` (`revocation.inserted_at < occurred_at`), rejette avec `{:error, :device_revoked_before_tx}`. *(Si la révocation a eu lieu après, la transaction hors ligne effectuée avant la perte du téléphone reste honnête et légitime).*
4. **Vérification de la signature Ed25519 du téléphone payeur :**
   - Reconstruit la map canonique de l'ordre signé par le téléphone :
     ```elixir
     tx_fields = %{
       tx_id: packet.tx_id,
       payer_account_id: cert["account_id"],
       payee_account_id: packet.payee_account_id,
       amount: packet.amount,
       occurred_at: packet.occurred_at
     }
     ```
   - Sérialise `tx_fields` en JSON trié canonique et appelle `Kpay.Crypto.verify(tx_bytes, payer_sig, Base.decode16!(cert["device_public_key"], case: :lower))`.
   - Si `false` → `{:error, :invalid_payer_signature}`.
5. **Validation des montants :**
   - Vérifie `packet.amount > 0` et `packet.amount <= cert["spendable"]` (un téléphone ne peut jamais signer un paiement unitaire supérieur à son plafond certifié).

## Hors périmètre
- Écriture en base de données ou débit du Grand Livre (traités dans BE-33).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payments/offline_verifier_test.exs`

Cas obligatoires :
- `verifies_authentic_offline_packet_ok` : certificat valide + ordre signé avec la clé privée Ed25519 du client → `{:ok, verified_tx}`.
- `rejects_tampered_cert_or_forged_payer_signature` : modifier `amount` de `1_000` à `10_000` dans le paquet → `{:error, :invalid_payer_signature}`.
- `rejects_transaction_occurred_after_cert_expiration` : `occurred_at` 1 heure après `expires_at` → `{:error, :cert_expired_at_tx_time}`.
- `rejects_transaction_signed_by_already_revoked_device` : appareil révoqué à 10h00, transaction datée de 10h05 → `{:error, :device_revoked_before_tx}`.
