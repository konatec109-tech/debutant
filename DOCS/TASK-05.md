# BE-05 — Gouvernance des Administrateurs (`AdminPilotAccess`) et Check `PilotAccess`

## Contexte & Objectif Système
Dans un déploiement multi-pilotes, un administrateur opérationnel (`operator`) ou financier (`finance`) affecté à Abidjan ne doit ni voir ni manipuler les comptes, appareils ou reversements du pilote de Bouaké. Seul le `superadmin` dispose d'une visibilité globale.

## Fichiers concernés
- `lib/kpay/accounts/admin_pilot_access.ex` (créer — Ressource Ash)
- `lib/kpay/accounts/checks/pilot_access.ex` (créer — `Ash.Policy.SimpleCheck`)
- `lib/kpay/accounts.ex` (modifier — ajouter `AdminPilotAccess`)
- `priv/repo/migrations/*_create_admin_pilot_accesses.exs` (générer via `mix ash.codegen`)
- `test/kpay/accounts/pilot_access_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Ressource `Kpay.Accounts.AdminPilotAccess` (table `admin_pilot_accesses`)
Cette table est **globale** (pas de bloc `multitenancy`) afin de pouvoir lier n'importe quel compte administrateur à un ou plusieurs pilotes.

| Attribut / Relation | Type | Contraintes |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `account_id` | `belongs_to :account` (`Kpay.Accounts.Account`) | `allow_nil?: false`, `attribute_writable?: false` |
| `pilot_id` | `belongs_to :pilot` (`Kpay.Pilots.Pilot`) | `allow_nil?: false`, `attribute_writable?: false` |
| `granted_by_id` | `belongs_to :granted_by` (`Kpay.Accounts.Account`) | `allow_nil?: false`, `attribute_writable?: false` |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` (immuable) |

- **Identité :** `identity :unique_admin_pilot, [:account_id, :pilot_id]`.
- **Actions :** `defaults [:read, :destroy]`, `create :grant` (accepte `argument :account_id, :uuid`, `argument :pilot_id, :uuid`, lie `granted_by` via `relate_actor(:granted_by)`).
- **Validation sur `:grant` (Comment faire) :** Charge le compte cible `account_id` (avec `authorize?: false`) et vérifie que `target.role == :admin`. Si `target.role in [:client, :merchant]`, retourne `{:error, field: :account_id, message: "target_must_be_admin"}`.

### 2. Implémentation du Check `Kpay.Accounts.Checks.PilotAccess` (Comment faire)
Implémente le behaviour `Ash.Policy.SimpleCheck` (`describe/1` et `match?/3`) :
1. Pattern match sur `actor` :
   - Si `%{role: :admin, admin_role: :superadmin}` → retourne `true` immédiatement (accès universel).
   - Si `%{role: :admin, id: admin_id}` → détermine le `target_pilot_id` en extrayant soit `context.changeset.tenant`, soit `context.query.tenant`, soit `Map.get(context[:resource_record] || %{}, :pilot_id)`.
   - Si `is_binary(target_pilot_id)` → interroge `AdminPilotAccess` (`Ash.exists?`) pour vérifier s'il existe une ligne avec `account_id == ^admin_id` et `pilot_id == ^target_pilot_id`.
   - Dans tous les autres cas (`nil`, `:client`, `:merchant`, ou `target_pilot_id == nil`) → retourne `false`.

## Hors périmètre
- Attribution d'accès temporaires avec expiration.
- Interface LiveView d'attribution des droits.

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen admin_pilot_access && MIX_ENV=test mix ecto.migrate && mix test test/kpay/accounts/pilot_access_test.exs`

Cas obligatoires :
- `superadmin_has_universal_pilot_access` : `PilotAccess.match?(superadmin, %{query: %{tenant: pilot_a.id}}, []) == true` et idem pour `pilot_b.id`.
- `finance_admin_isolated_to_granted_pilot` : accorder l'accès à `finance_admin` sur `pilot_a` uniquement → `match?` retourne `true` pour `pilot_a` et `false` pour `pilot_b`.
- `forbids_granting_access_to_client_or_merchant` : tenter `grant` sur un `:client` → `{:error, %Ash.Error.Invalid{}}`.
- `duplicate_grant_rejected` : accorder deux fois le même `(account_id, pilot_id)` → erreur d'unicité.

