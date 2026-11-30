# BE-07 — Défis OTP (`Kpay.Accounts.OtpChallenge`) et Protection Anti-Brute-Force

## Contexte & Objectif Système
L'authentification mobile sur REMA/Kpay repose sur un code OTP à 6 chiffres envoyé par SMS. Pour éviter le devinement par force brute (1 million de combinaisons possibles), chaque défi OTP est haché en base (jamais stocké en clair), expire au bout de 5 minutes, et se verrouille définitivement après 3 tentatives erronées.

## Fichiers concernés
- `lib/kpay/accounts/otp_challenge.ex` (créer — Ressource Ash)
- `lib/kpay/accounts.ex` (modifier — ajouter `OtpChallenge`)
- `priv/repo/migrations/*_create_otp_challenges.exs` (générer via `mix ash.codegen`)
- `test/kpay/accounts/otp_challenge_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `otp_challenges`

| Attribut | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, multitenancy `:attribute` |
| `phone` | `:string` | `allow_nil?: false`, format E.164 `~r/^\+[1-9]\d{7,14}$/` |
| `code_hash` | `:string` | `allow_nil?: false`, `sensitive?: true` (hash SHA-256 hex du code + salt) |
| `attempts` | `:integer` | `allow_nil?: false`, `default: 0`, `min: 0`, `max: 3` |
| `expires_at` | `:utc_datetime_usec` | `allow_nil?: false` (`now + 300s`) |
| `consumed_at` | `:utc_datetime_usec` | `allow_nil?: true` |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` |

### 2. Mécanisme de hachage et vérification en temps constant (Comment faire)
- **Génération & Hachage (`create :request`) :**
  1. Accepte `[:phone]`, génère un entier aléatoire cryptographique entre `0` et `999_999` via `:rand.uniform(1_000_000) - 1` (ou `:crypto.strong_rand_bytes(4)`), formaté sur 6 chiffres avec zéros initiaux (`String.pad_leading(Integer.to_string(n), 6, "0")`).
  2. Calcule le hash SHA-256 : `:crypto.hash(:sha256, "#{challenge_id}:#{code}") |> Base.encode16(case: :lower)`.
  3. Stocke uniquement `code_hash` et `expires_at: DateTime.add(DateTime.utc_now(), 300, :second)`. Retourne le code en clair dans les métadonnées (`Ash.Resource.put_metadata(challenge, :plain_code, code)`) uniquement pour l'adaptateur SMS (et les tests).
- **Vérification (`update :verify`) :**
  1. `accept([])`, `require_atomic?(false)`, `argument(:code, :string, allow_nil?: false)`.
  2. Vérifie que `is_nil(changeset.data.consumed_at)` (sinon `{:error, field: :consumed_at, message: "otp_already_used"}`).
  3. Vérifie que `DateTime.compare(DateTime.utc_now(), changeset.data.expires_at) == :lt` (sinon `{:error, field: :expires_at, message: "otp_expired"}`).
  4. Vérifie que `changeset.data.attempts < 3` (sinon `{:error, field: :attempts, message: "otp_max_attempts"}`).
  5. Compare le hash calculé avec `changeset.data.code_hash` en **temps constant** via `Plug.Crypto.secure_compare/2` (pour prévenir toute attaque temporelle).
  6. Si invalide : incrémente `attempts` (`attempts + 1`) en base et retourne `{:error, field: :code, message: "invalid_otp_code"}`.
  7. Si valide : pose `consumed_at: DateTime.utc_now()`.

## Hors périmètre
- Intégration HTTP avec un fournisseur SMS réel (Twilio / Orange SMS API).
- Rate-limiting par adresse IP (géré au niveau Plug/API).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen otp_challenges && MIX_ENV=test mix ecto.migrate && mix test test/kpay/accounts/otp_challenge_test.exs`

Cas obligatoires :
- `request_and_verify_otp_ok` : demande un OTP, récupère `plain_code` dans les métadonnées, valide → `consumed_at` est renseigné.
- `prevents_replay_of_consumed_otp` : tenter de valider une deuxième fois le même code → échoue avec `"otp_already_used"`.
- `locks_challenge_after_three_wrong_attempts` : 3 mauvais codes incrémentent `attempts` à `3` ; la 4ᵉ tentative (même avec le bon code) échoue avec `"otp_max_attempts"`.
- `rejects_expired_otp` : défi avec `expires_at` dans le passé → échoue avec `"otp_expired"`.
- `code_never_stored_in_plaintext` : inspecter l'enregistrement brut en base (`Repo.get!`) → le code à 6 chiffres n'apparaît nulle part.
