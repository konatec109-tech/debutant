# BE-02 — Ressource `Kpay.Pilots.Pilot` (table `pilots`), Contraintes SQL et Validation

## Contexte & Objectif Système
Chaque déploiement régional (ex: Cocody, Bouaké, Soubré) est un pilote isolé portant ses propres règles financières et légales (durée de validité des certificats hors ligne, taux de frais, plafond de solde client, version des CGU). Plutôt que de coder ces règles en dur dans le code Elixir, elles sont portées dynamiquement par l'enregistrement `Pilot` en base de données.

## Fichiers concernés
- `lib/kpay/pilots.ex` (créer — Domaine Ash)
- `lib/kpay/pilots/pilot.ex` (créer — Ressource Ash)
- `config/config.exs` (ajouter `Kpay.Pilots` dans `ash_domains`)
- `priv/repo/migrations/*_create_pilots.exs` (générer via `mix ash.codegen`)
- `test/kpay/pilots/pilot_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `pilots` et Attributs Ash

| Attribut | Type Ash | Contraintes & Valeurs par défaut |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | généré automatiquement par PostgreSQL |
| `code` | `:string` | `allow_nil?: false`, `constraints: [match: ~r/^[a-z]{3}-\d{4}-\d{2}$/]` |
| `name` | `:string` | `allow_nil?: false`, `constraints: [min_length: 2, max_length: 80]` |
| `status` | `:atom` | `allow_nil?: false`, `default: :draft`, `constraints: [one_of: [:draft, :active, :closing, :closed]]` |
| `cert_ttl_hours` | `:integer` | `allow_nil?: false`, `default: 24`, `constraints: [min: 1, max: 168]` |
| `fee_bps` | `:integer` | `allow_nil?: false`, `default: 100`, `constraints: [min: 0, max: 1000]` |
| `max_balance` | `:integer` | `allow_nil?: false`, `default: 500_000`, `constraints: [min: 10_000]` |
| `terms_version` | `:string` | `allow_nil?: false`, `default: "v1.0"`, `constraints: [match: ~r/^v\d+\.\d+$/]` |
| `inserted_at` / `updated_at` | `utc_datetime_usec` | `timestamps(type: :utc_datetime_usec)` |

### 2. Identités et Contraintes PostgreSQL bas niveau
- **Identité Ash :** Déclare `identity :unique_code, [:code]` dans le bloc `identities` pour générer un index unique PostgreSQL (`pilots_unique_code_index`).
- **Contraintes `CHECK` SQL (Comment faire) :** Dans `postgres do ... end` de la ressource `Pilot`, ajoute un bloc `check_constraints` pour que PostgreSQL lui-même rejette toute donnée invalide même en cas d'insertion SQL directe hors Ash :
  ```elixir
  check_constraints do
    check_constraint :cert_ttl_hours, "cert_ttl_hours_range", check: "cert_ttl_hours >= 1 AND cert_ttl_hours <= 168"
    check_constraint :fee_bps, "fee_bps_range", check: "fee_bps >= 0 AND fee_bps <= 1000"
    check_constraint :max_balance, "max_balance_min", check: "max_balance >= 10000"
  end
  ```

### 3. Actions et Interface de Domaine (`code_interface`)
- **Actions :**
  - `defaults [:read]`
  - `create :create` avec `accept [:code, :name, :cert_ttl_hours, :fee_bps, :max_balance, :terms_version]` (remarque : `status` n'est pas dans `accept`, il démarre toujours à `:draft` par défaut).
- **Interface de domaine (`lib/kpay/pilots.ex`) :**
  Déclare dans `resources` :
  ```elixir
  resource Kpay.Pilots.Pilot do
    define :create_pilot, action: :create
    define :get_pilot, action: :read, get_by: [:id]
    define :get_pilot_by_code, action: :read, get_by: [:code]
  end
  ```

### 4. Génération de la migration
- Exécute `mix ash.codegen create_pilots` puis `mix ecto.migrate` (et `MIX_ENV=test mix ecto.migrate`).
- Vérifie dans le fichier de migration généré que les `create constraint(:pilots, ...)` et `create unique_index(:pilots, [:code])` sont bien présents.

## Hors périmètre
- Transitions de statut du pilote (`activate`, `begin_closing`, `close` — traitées dans BE-03).
- Policies d'autorisation RBAC (traitées dans BE-05).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/pilots/pilot_test.exs`

Cas obligatoires :
- `create_pilot_with_defaults` : créer un pilote avec uniquement `%{code: "abj-2026-10", name: "Abidjan Cocody"}` → `status == :draft`, `cert_ttl_hours == 24`, `fee_bps == 100`, `max_balance == 500_000`, `terms_version == "v1.0"`.
- `rejects_invalid_code_format` : `"ABJ-2026-10"` (majuscules), `"abj-26-10"` ou `"abj_2026_10"` → `{:error, %Ash.Error.Invalid{}}`.
- `rejects_duplicate_code` : créer deux pilotes avec `"abj-2026-10"` → le second échoue avec erreur d'unicité sur `:code`.
- `rejects_out_of_bounds_rules` : `cert_ttl_hours: 0`, `cert_ttl_hours: 169`, `fee_bps: -1`, `fee_bps: 1001`, `max_balance: 9_999` → chacun retourne `{:error, %Ash.Error.Invalid{}}`.
- `db_check_constraints_enforced` : tenter un `Kpay.Repo.insert_all("pilots", ...)` avec `cert_ttl_hours: 0` → lève `Postgrex.Error` (`check_violation`).
