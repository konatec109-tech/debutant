# BE-21 — Confirmation Atomique de Rechargement (`Topup.confirm`) et Création de Lot

## Contexte & Objectif Système
Lorsqu'un paiement Wave est confirmé par webhook ou validé en espèces par un administrateur Finance, le topup passe de `:requested` à `:confirmed`. Cette transition doit, dans une seule transaction SQL : verrouiller le topup et le compte, créditer le Grand Livre depuis le compte technique `float:<pilot_code>`, créer un `CreditLot` avec date d'expiration, et enregistrer le `transfer_id`.

## Fichiers concernés
- `lib/kpay/funding/confirm_rules.ex` (créer)
- `lib/kpay/funding/topup.ex` (modifier — ajouter `update :confirm` et `update :fail`)
- `test/kpay/funding/confirm_topup_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Machine à états de `Topup`

| De | Action | Vers | Effet comptable |
| :--- | :--- | :--- | :--- |
| `:requested` | `confirm` | `:confirmed` | Débite `float:<pilot_code>`, crédite `account:<id>` + `fees:<pilot_code>`, crée `CreditLot` |
| `:requested` | `fail` | `:failed` | Aucune écriture comptable |
| `:requested` | `expire` | `:expired` | Aucune écriture comptable (worker Oban BE-22) |
| `:confirmed` / `:failed` / `:expired` | toute action | — | États finaux (`Ash.Error.Invalid`), sauf `confirm` idempotent avec le même `provider_ref` |

### 2. Exécution transactionnelle de `update :confirm` (Comment faire)
1. `accept([])`, `require_atomic?(false)`, `argument(:provider_ref, :string, allow_nil?: false)`.
2. **Idempotence :** Si `changeset.data.status == :confirmed` et `changeset.data.provider_ref == provider_ref`, retourne `{:ok, changeset.data}` sans rien réécrire.
3. Si `changeset.data.status != :requested`, retourne `{:error, field: :status, message: "invalid_transition"}`.
4. Dans un hook `change after_action(fn changeset, topup -> ... end)` :
   - Appelle `Kpay.Ledger.lock_account!(topup.account_id)`.
   - Appelle `Kpay.Ledger.post_transfer(topup.pilot_id, :topup, "topup:#{topup.id}", legs)` où `float:<pilot_code>` est débité de `topup.amount + topup.fee_amount`, `account:<id>` est crédité de `topup.amount`, et `fees:<pilot_code>` est crédité de `topup.fee_amount` (si `> 0`).
   - Crée le `Kpay.Ledger.CreditLot` associé (`initial_amount: topup.amount`, `remaining_amount: topup.amount`, `expires_at: DateTime.add(DateTime.utc_now(), 90, :day)`).
   - Met à jour `transfer_id` sur le `topup`.

## Hors périmètre
- Vérification cryptographique de la signature HMAC du webhook Wave (traitée dans l'adaptateur HTTP).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/funding/confirm_topup_test.exs`

Cas obligatoires :
- `confirm_credits_account_and_creates_credit_lot` : topup `10_000` + frais `100` → `balance("account:<id>") == 10_000`, `balance("float:<code") == -10_100`, `balance("fees:<code") == 100`, 1 `CreditLot` créé.
- `confirm_is_idempotent_with_same_provider_ref` : appeler `:confirm` deux fois avec `"WAVE-999"` → 1 seul `Transfer`, solde à `10_000`.
- `confirm_fails_if_already_expired_or_failed` : topup passé en `:failed` puis `:confirm` → `{:error, %Ash.Error.Invalid{}}`.
