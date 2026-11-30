# BE-09 — Ressource `Kpay.Accounts.Device` (table `devices`) et Unicité Globale

## Contexte & Objectif Système
Chaque téléphone mobile est ancré cryptographiquement par une paire de clés Ed25519 générée dans le Secure Enclave / Keystore matériel. Sa clé publique (32 octets hexadécimaux) doit être strictement unique à travers **tous les pilotes** de la plateforme afin que la liste de révocation globale (CRL) puisse l'identifier sans ambiguïté.

## Fichiers concernés
- `lib/kpay/accounts/device.ex` (créer — Ressource Ash)
- `lib/kpay/accounts.ex` (modifier — ajouter `Device`)
- `priv/repo/migrations/*_create_devices.exs` (générer via `mix ash.codegen`)
- `test/kpay/accounts/device_schema_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `devices`

| Attribut / Relation | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `belongs_to :pilot` | `allow_nil?: false`, `attribute_writable?: false`, multitenancy `:attribute` |
| `account_id` | `belongs_to :account` | `allow_nil?: false`, `attribute_writable?: false`, FK `on_delete: :restrict` |
| `public_key` | `:string` | `allow_nil?: false`, regex `~r/^[0-9a-f]{64}$/` (64 hex minuscules stricts) |
| `platform` | `:atom` | `allow_nil?: false`, `one_of: [:ios, :android]` |
| `app_version` | `:string` | `allow_nil?: false`, `max_length: 32` |
| `status` | `:atom` | `allow_nil?: false`, `default: :active`, `one_of: [:active, :revoked]` |
| `revoked_at` | `:utc_datetime_usec` | `allow_nil?: true` |
| `revoked_reason` | `:atom` | `allow_nil?: true`, `one_of: [:lost, :fraud, :replaced, :admin]` |
| `last_cert_issued_at` | `:utc_datetime_usec` | `allow_nil?: true` |
| `last_cert_expires_at` | `:utc_datetime_usec` | `allow_nil?: true` |
| `last_synced_at` | `:utc_datetime_usec` | `allow_nil?: true` |
| `inserted_at` / `updated_at` | `utc_datetime_usec` | `timestamps(type: :utc_datetime_usec)` |

### 2. Unicité globale multi-pilotes (Comment faire)
- **Piège classique Ash :** Avec `multitenancy :attribute, attribute :pilot_id`, Ash préfixe automatiquement les identités par `pilot_id` (`[:pilot_id, :public_key]`). Cela permettrait à la même clé d'être enrôlée dans deux pilotes différents.
- **Solution obligatoire :** Déclare l'identité avec `all_tenants?: true` :
  ```elixir
  identities do
    identity :unique_public_key, [:public_key], all_tenants?: true
  end
  ```
- Vérifie dans la migration générée que l'index unique PostgreSQL porte uniquement sur `[:public_key]` (`create unique_index(:devices, [:public_key], name: "devices_unique_public_key_index")`).

## Hors périmètre
- Logique d'enrôlement avec révocation de l'ancien appareil (traitée dans BE-10).
- Policies d'autorisation (traitées dans BE-11).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_devices && MIX_ENV=test mix ecto.migrate && mix test test/kpay/accounts/device_schema_test.exs`

Cas obligatoires :
- `enforces_64_lowercase_hex_public_key` : 63 caractères, 65 caractères, majuscules (`"A"`), ou caractères non-hex (`"g"`) → `{:error, %Ash.Error.Invalid{}}`.
- `enforces_global_uniqueness_across_pilots` : insérer la même `public_key` dans `pilot_a` puis dans `pilot_b` → échoue avec erreur d'unicité sur `:public_key`.
