# BE-04 — Ressource `Kpay.Accounts.Account` (table `accounts`) et Multitenancy

## Contexte & Objectif Système
Tous les acteurs humains (clients, marchands et administrateurs) partagent la table `accounts`, isolée par `pilot_id`. Le cloisonnement multitenant garantit qu'un numéro de téléphone peut participer à deux pilotes régionaux distincts sans collision, tout en empêchant un client de modifier son propre rôle ou statut.

## Fichiers concernés
- `lib/kpay/accounts.ex` (créer ou mettre à jour — Domaine Ash)
- `lib/kpay/accounts/account.ex` (créer ou mettre à jour — Ressource Ash)
- `priv/repo/migrations/*_create_or_update_accounts.exs` (générer via `mix ash.codegen`)
- `test/kpay/accounts/account_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `accounts` et Attributs

| Attribut | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | généré automatiquement |
| `phone` | `:string` | `allow_nil?: false`, regex E.164 `~r/^\+[1-9]\d{7,14}$/` |
| `role` | `:atom` | `allow_nil?: false`, `one_of: [:client, :merchant, :admin]` |
| `admin_role` | `:atom` | `allow_nil?: true`, `one_of: [:operator, :finance, :superadmin]` |
| `status` | `:atom` | `allow_nil?: false`, `default: :active`, `one_of: [:active, :frozen]` |
| `display_name` | `:string` | `allow_nil?: true` |
| `terms_version_accepted` | `:string` | `allow_nil?: true` |
| `inserted_at` / `updated_at` | `utc_datetime_usec` | `timestamps(type: :utc_datetime_usec)` |

- **Relation & Multitenancy (Comment faire) :**
  - Déclare `belongs_to :pilot, Kpay.Pilots.Pilot, allow_nil?: false, attribute_writable?: false`.
  - Active le multitenancy par attribut :
    ```elixir
    multitenancy do
      strategy :attribute
      attribute :pilot_id
    end
    ```
  - Déclare `identity :unique_phone, [:phone]` (avec `multitenancy :attribute`, Ash crée automatiquement l'index unique composite `[:pilot_id, :phone]`).

### 2. Validation stricte de `display_name` et `admin_role` (Comment faire)
- **Cohérence `role` / `admin_role` :** Écris une validation inline dans un bloc `validations do ... end` (exécutée sur toutes les créations/mises à jour) :
  - Si `Ash.Changeset.get_attribute(changeset, :role) == :admin` et `is_nil(Ash.Changeset.get_attribute(changeset, :admin_role))` → `{:error, field: :admin_role, message: "required_for_admin"}`.
  - Si `Ash.Changeset.get_attribute(changeset, :role) != :admin` et `not is_nil(Ash.Changeset.get_attribute(changeset, :admin_role))` → `{:error, field: :admin_role, message: "forbidden_for_non_admin"}`.
- **Sanitisation de `display_name` :** Valide que s'il n'est pas `nil`, `byte_size(name)` est entre `2` et `40`, qu'il ne contient pas le caractère `"|"` (séparateur réservé du format binaire de certificat), ni de caractères de contrôle (`~r/[\x00-\x1F\x7F]/`).

### 3. Actions à définir
- `defaults [:read]`
- `create :register` : `accept([:phone, :role, :display_name])`, valide que `role in [:client, :merchant]` (interdit de créer un admin via `:register`).
- `create :create_admin` : `accept([:phone, :admin_role, :display_name])`, force `change set_attribute(:role, :admin)`.
- `update :update_profile` : `accept([:display_name])`.
- `update :accept_terms` : `accept([:terms_version_accepted])`.
- `update :freeze` : `accept([])`, `change set_attribute(:status, :frozen)`.
- `update :unfreeze` : `accept([])`, `change set_attribute(:status, :active)`.

## Hors périmètre
- Envoi et vérification des codes OTP (traités dans BE-07/BE-08).
- Policies RBAC détaillées (traitées dans BE-05 et BE-06).

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen accounts_setup && MIX_ENV=test mix ecto.migrate && mix test test/kpay/accounts/account_test.exs`

Cas obligatoires :
- `same_phone_allowed_across_pilots` : enregistrer `+2250700000001` avec `tenant: pilot_a.id` et `tenant: pilot_b.id` → les deux réussissent.
- `duplicate_phone_same_pilot_rejected` : enregistrer deux fois `+2250700000001` dans `pilot_a` → erreur d'unicité sur `:phone`.
- `rejects_invalid_phone_and_display_name` : `"0700000001"` (sans `+`), `"Boutique|Fatou"`, `"A"` (1 octet) ou chaîne de 41 octets → `{:error, %Ash.Error.Invalid{}}`.
- `enforces_admin_role_invariant` : `:register` avec `role: :admin` échoue ; `:create_admin` sans `admin_role` échoue.
