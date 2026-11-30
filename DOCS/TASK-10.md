# BE-10 — Enrôlement Atomique (`:enroll`) et Protection Anti-Race-Condition

## Contexte & Objectif Système
Un compte utilisateur ne peut posséder qu'un seul appareil actif à la fois. Lorsqu'un utilisateur change de téléphone et enrôle une nouvelle clé publique, son ancien appareil actif doit être immédiatement révoqué (`reason: :replaced`) dans la même transaction SQL. Si deux requêtes d'enrôlement arrivent simultanément (double-clic ou attaque concurrente), un verrouillage pessimiste doit empêcher que deux appareils restent actifs.

## Fichiers concernés
- `lib/kpay/accounts/device.ex` (modifier — ajouter `create :enroll` et `update :revoke`)
- `test/kpay/accounts/device_enroll_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Action `create :enroll`
- **Entrées :** `accept([:public_key, :platform, :app_version])`. (Ne jamais mettre `writable?(false)` sur ces 3 attributs, leur immutabilité vient du fait qu'aucune action `update` ne les accepte).
- **Liaison de l'acteur :** Utilise `change relate_actor(:account)` pour remplir `account_id`, et laisse `multitenancy :attribute` remplir `pilot_id` depuis le `tenant`.
- **Validation du tenant et du pilote :**
  1. Vérifie que `context.actor` existe et que `changeset.tenant == context.actor.pilot_id` (sinon `{:error, field: :pilot_id, message: "invalid_pilot_tenant"}`).
  2. Charge le pilote (`Kpay.Pilots.get_pilot(changeset.tenant, authorize?: false)`) et vérifie que `pilot.status == :active`. Si `pilot.status in [:draft, :closing, :closed]`, retourne `{:error, field: :pilot_id, message: "pilot_closed"}`.

### 2. Verrouillage Pessimiste dans `after_action` (Comment faire)
Dans `create :enroll`, ajoute un hook `change after_action(fn changeset, device -> ... end)` (qui s'exécute à l'intérieur de la transaction PostgreSQL ouverte par Ash) :
```elixir
query =
  Kpay.Accounts.Device
  |> Ash.Query.new()
  |> Ash.Query.filter(expr(account_id == ^device.account_id and status == :active and id != ^device.id))
  |> Ash.Query.lock("FOR UPDATE")
```
- Pour chaque ancien appareil actif trouvé, appelle `Ash.Changeset.for_update(:revoke, %{reason: :replaced})` et `Ash.update!(authorize?: false)`.

### 3. Action `update :revoke`
- `accept([])`, `require_atomic?(false)`.
- `argument(:reason, :atom, allow_nil?: false, constraints: [one_of: [:lost, :fraud, :replaced, :admin]])`.
- Validation inline : si `changeset.data.status == :revoked`, retourne `{:error, field: :status, message: "already_revoked"}`.
- Changements : `set_attribute(:status, :revoked)`, `set_attribute(:revoked_at, &DateTime.utc_now/0)`, `set_attribute(:revoked_reason, arg(:reason))`.

## Hors périmètre
- Création d'une entrée dans la table `revocations` de la CRL (sera branchée lors de la tâche CRL dans le Bloc 4).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/accounts/device_enroll_test.exs`

Cas obligatoires :
- `enroll_ok` : enrôlement nominal → `status == :active`, `account_id == actor.id`, `pilot_id == pilot.id`.
- `enroll_second_device_revokes_first` : enrôler `key_1` puis `key_2` sur le même compte → `key_1` passe en `:revoked` avec `revoked_reason == :replaced` et `revoked_at != nil` ; `key_2` est `:active`.
- `enroll_same_key_conflict_even_when_revoked` : tenter de réenrôler `key_1` après sa révocation → `{:error, %Ash.Error.Invalid{}}`.
- `no_enroll_when_pilot_not_active` : pilote en `:draft`, `:closing` ou `:closed` → échoue avec `"pilot_closed"`.
- `concurrent_enrollments_leave_single_active_device` : lancer 5 enrôlements concurrents (`Task.async_stream`) avec 5 clés différentes pour le même compte → à la fin, exactement **1 seul appareil** est `:active` et les 4 autres sont `:revoked`.
