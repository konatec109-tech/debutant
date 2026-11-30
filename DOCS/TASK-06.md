# BE-06 — Checks Transversaux (`ActiveAccount`, `TermsAccepted`, `SamePilot`) et Policies `Account`

## Contexte & Objectif Système
Les règles de sécurité fondamentales (compte non gelé, acceptation de la dernière version des CGU du pilote, étanchéité inter-pilotes) doivent être évaluées au niveau de la couche d'autorisation Ash (`policies`) et non par des `raise` dispersés dans le code métier. Cette tâche crée les trois checks réutilisables et verrouille les policies de `Kpay.Accounts.Account`.

## Fichiers concernés
- `lib/kpay/terms.ex` (créer — Helper de version des CGU)
- `lib/kpay/accounts/checks/active_account.ex` (créer)
- `lib/kpay/accounts/checks/terms_accepted.ex` (créer)
- `lib/kpay/accounts/checks/same_pilot.ex` (créer)
- `lib/kpay/accounts/account.ex` (modifier — ajouter le bloc `policies`)
- `test/kpay/accounts/checks_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Helper `Kpay.Terms` (`lib/kpay/terms.ex`)
- `@spec current(map() | nil) :: String.t() | nil`
- **Comment faire :**
  - Clause 1 : `def current(%{pilot: %{terms_version: v}}) when is_binary(v), do: v`
  - Clause 2 : `def current(%{pilot_id: pilot_id}) when is_binary(pilot_id)` → appelle `Kpay.Pilots.get_pilot(pilot_id, authorize?: false)` et retourne `pilot.terms_version` (ou `nil` si introuvable). Cela évite la faille où `actor.pilot` vaut `%Ash.NotLoaded{}` après décodage d'un JWT.
  - Clause 3 : `def current(_), do: nil`

### 2. Les trois `Ash.Policy.SimpleCheck`
- **`Kpay.Accounts.Checks.ActiveAccount`** :
  - Retourne `true` si et seulement si `match?(%{status: :active}, actor)`. Retourne `false` pour `:frozen` ou `nil`.
- **`Kpay.Accounts.Checks.TermsAccepted`** :
  - Vérifie que `actor` possède `terms_version_accepted` (chaîne non vide) ET que `current = Kpay.Terms.current(actor)` n'est pas `nil` et vaut strictement `actor.terms_version_accepted`.
- **`Kpay.Accounts.Checks.SamePilot`** :
  - Extrait le `tenant` depuis `context.changeset` ou `context.query` et vérifie `is_binary(tenant) and actor.pilot_id == tenant`.

### 3. Verrouillage des `policies` sur `Kpay.Accounts.Account`
Ajoute le bloc `policies do ... end` dans `lib/kpay/accounts/account.ex` :
- `policy action([:register, :create_admin])` : `authorize_if always()` (l'inscription publique ou le seed CLI n'ont pas encore d'acteur connecté).
- `policy action(:read)` :
  - `authorize_if Kpay.Accounts.Checks.PilotAccess`
  - `authorize_if expr(id == ^actor(:id))`
- `policy action([:update_profile, :accept_terms])` :
  - `forbid_unless Kpay.Accounts.Checks.ActiveAccount`
  - `authorize_if expr(id == ^actor(:id))`
- `policy action([:freeze, :unfreeze])` :
  - `forbid_unless actor_attribute_equals(:role, :admin)`
  - `authorize_if Kpay.Accounts.Checks.PilotAccess`

## Hors périmètre
- Vérification de l'existence physique des fichiers `.md` de CGU sur le disque.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/accounts/checks_test.exs && mix precommit`

Cas obligatoires :
- `terms_accepted_safe_when_pilot_not_loaded` : un acteur chargé sans `:pilot` (`%Ash.NotLoaded{}`) avec `terms_version_accepted: nil` → `TermsAccepted.match?` retourne `false` (ne passe jamais).
- `terms_accepted_rejects_outdated_version` : pilote en `"v2.0"`, acteur avec `"v1.0"` → `false` ; après `accept_terms("v2.0")` → `true`.
- `frozen_account_cannot_update_profile` : un compte `:frozen` appelant `:update_profile` reçoit `%Ash.Error.Forbidden{}`.
- `client_cannot_freeze_self_or_others` : un `:client` appelant `:freeze` reçoit `%Ash.Error.Forbidden{}`.
- `admin_cannot_freeze_account_in_other_pilot` : un admin du pilote A appelant `:freeze` sur un compte du pilote B reçoit `%Ash.Error.Forbidden{}`.
