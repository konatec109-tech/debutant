# BE-28 — Ressource Globale de Révocation (`Kpay.Payments.Revocation`) et Séquence PostgreSQL

## Contexte & Objectif Système
Lorsqu'un téléphone est perdu, volé, remplacé ou banni pour fraude, sa clé publique doit être inscrite dans une table globale `revocations` (non multitenant, partagée par tous les pilotes). Chaque nouvelle révocation incrémente de manière atomique une séquence PostgreSQL globale (`crl_version_seq`) afin de garantir un numéro de version de CRL strictement croissant sans verrous applicatifs.

## Fichiers concernés
- `lib/kpay/payments/revocation.ex` (créer — Ressource Ash)
- `lib/kpay/payments.ex` (modifier — ajouter `Revocation`)
- `priv/repo/migrations/*_create_revocations_and_sequence.exs` (générer et compléter avec `crl_version_seq`)
- `test/kpay/payments/revocation_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Ressource `Kpay.Payments.Revocation` (table `revocations`)
Cette ressource est **globale** (aucun bloc `multitenancy`) et **create-only** (aucune action `update` ni `destroy`).

| Attribut / Relation | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `device_id` | `belongs_to :device` (`Kpay.Accounts.Device`) | `allow_nil?: false`, `attribute_writable?: false`, FK `on_delete: :restrict` |
| `public_key` | `:string` | `allow_nil?: false`, copie de `device.public_key` (64 hex) |
| `reason` | `:atom` | `allow_nil?: false`, `one_of: [:lost, :fraud, :replaced, :admin]` |
| `crl_version` | `:integer` | `allow_nil?: false`, `writable?: false`, alimenté par `nextval('crl_version_seq')` |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` |

- **Identités :**
  - `identity :unique_device, [:device_id]`
  - `identity :unique_public_key, [:public_key]`

### 2. Séquence PostgreSQL `crl_version_seq` (Comment faire)
- Dans la migration générée par `mix ash.codegen create_revocations`, ajoute avant `create table(:revocations)` :
  ```elixir
  execute "CREATE SEQUENCE crl_version_seq START WITH 1 INCREMENT BY 1",
          "DROP SEQUENCE IF EXISTS crl_version_seq"
  ```
- Sur la colonne `:crl_version` de la table `revocations`, configure la valeur par défaut SQL :
  `add :crl_version, :bigint, null: false, default: fragment("nextval('crl_version_seq')")`
- Dans la ressource Ash `Revocation`, déclare l'attribut `crl_version` avec `generated?: true` et `allow_nil?: false` pour qu'Ash lise automatiquement la valeur retournée par PostgreSQL (`RETURNING crl_version`) après l'insertion.

## Hors périmètre
- Construction et mise en cache de la CRL signée (traitées dans BE-29).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_revocations && MIX_ENV=test mix ecto.migrate && mix test test/kpay/payments/revocation_test.exs`

Cas obligatoires :
- `creates_monotonic_crl_versions` : créer 3 révocations successives → `crl_version` vaut `1`, puis `2`, puis `3`.
- `forbids_duplicate_device_or_public_key` : tenter d'insérer deux fois le même `device_id` → erreur d'unicité.
- `revocation_is_immutable` : aucune action `update` ni `destroy` n'existe sur `Revocation`.
