# BE-03 — Cycle de vie du Pilote et Machine à États (`draft` → `active` → `closing` → `closed`)

## Contexte & Objectif Système
Un pilote traverse quatre états opérationnels. Pour éviter toute incohérence comptable (par exemple rouvrir un pilote déjà soldé ou modifier les frais en cours de liquidation), les transitions doivent être strictement orientées vers l'avant et les règles financières verrouillées dès l'entrée en phase de clôture.

## Fichiers concernés
- `lib/kpay/pilots/pilot.ex` (modifier)
- `lib/kpay/pilots.ex` (modifier — ajouter les fonctions dans `code_interface`)
- `test/kpay/pilots/pilot_lifecycle_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Transitions d'état autorisées

| De (`status`) | Action Ash | Vers (`status`) | Règle d'autorisation / Effet métier |
| :--- | :--- | :--- | :--- |
| `:draft` | `update :activate` | `:active` | Ouvre l'enrôlement des appareils, les topups et l'émission de certificats. |
| `:active` | `update :begin_closing` | `:closing` | Bloque les nouveaux topups et enrôlements ; permet encore le renouvellement de certificat et les payouts. |
| `:closing` | `update :close` | `:closed` | Verrouille définitivement le pilote (seuls les payouts jusqu'à solde = 0 restent autorisés). |

### 2. Implémentation dans `Kpay.Pilots.Pilot` (Comment faire)
- **Sur chacune des trois actions (`:activate`, `:begin_closing`, `:close`) :**
  1. Mets `accept([])` et `require_atomic?(false)` pour qu'aucun paramètre externe ne puisse forcer une valeur.
  2. Ajoute une validation inline vérifiant l'état actuel en base via `changeset.data.status` :
     ```elixir
     validate fn changeset, _context ->
       if changeset.data.status == :draft do
         :ok
       else
         {:error, field: :status, message: "invalid_transition"}
       end
     end
     ```
     *(Adapte `:draft` en `:active` pour `:begin_closing`, et `:closing` pour `:close`).*
  3. Applique le nouvel état avec `change set_attribute(:status, :active)` (respectivement `:closing` et `:closed`).
- **Sur l'action `update :update_rules` :**
  1. `accept([:cert_ttl_hours, :fee_bps, :max_balance, :terms_version])` et `require_atomic?(false)`.
  2. Ajoute une validation inline interdisant la modification si `changeset.data.status in [:closing, :closed]` (`{:error, field: :status, message: "pilot_rules_locked"}`).

### 3. Interface de domaine (`lib/kpay/pilots.ex`)
Dans le bloc `resource Kpay.Pilots.Pilot`, expose :
- `define :activate_pilot, action: :activate`
- `define :begin_closing_pilot, action: :begin_closing`
- `define :close_pilot, action: :close`
- `define :update_pilot_rules, action: :update_rules`

## Hors périmètre
- Vérification que tous les soldes marchands sont à zéro avant `:close` (gérée dans le module Payouts).
- Fermeture planifiée automatique par Oban.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/pilots/pilot_lifecycle_test.exs`

Cas obligatoires :
- `valid_forward_lifecycle` : enchaînement `create` (`:draft`) → `activate_pilot` (`:active`) → `begin_closing_pilot` (`:closing`) → `close_pilot` (`:closed`) réussit.
- `forbids_skipping_or_reversing_states` : tenter `close_pilot` depuis `:draft` ou `:active`, ou `activate_pilot` depuis `:closed` → `{:error, %Ash.Error.Invalid{}}`.
- `update_rules_allowed_in_draft_and_active` : modifier `cert_ttl_hours` à `12` en `:draft` et en `:active` → réussit.
- `update_rules_blocked_in_closing_and_closed` : modifier `fee_bps` en `:closing` ou `:closed` → `{:error, %Ash.Error.Invalid{}}`.
