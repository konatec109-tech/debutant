# BE-44 — Branchement de l'Audit sur les Actions Critiques

## Contexte & Objectif Système
Pour qu'aucun développeur n'oublie d'enregistrer un événement d'audit lors d'un appel depuis un contrôleur, un CLI ou une tâche interne, l'écriture dans `audit_events` doit être déclenchée directement au cœur des ressources Ash via des hooks `after_action` transactionnels.

## Fichiers concernés
- `lib/kpay/pilots/pilot.ex` (modifier — audit sur `:activate`, `:begin_closing`, `:close`, `:update_rules`)
- `lib/kpay/accounts/account.ex` (modifier — audit sur `:freeze`, `:unfreeze`)
- `lib/kpay/accounts/device.ex` (modifier — audit sur `:revoke`)
- `lib/kpay/payouts/payout.ex` (modifier — audit sur `:prepare`, `:mark_paid`, `:cancel`)
- `test/kpay/audit/integration_audit_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Crée une fonction helper `Kpay.Audit.log!(attrs)` qui insère un `Kpay.Audit.Event` (avec `authorize?: false`) à l'intérieur de la transaction SQL courante.
2. Branche `Kpay.Audit.log!` dans les `after_action` de :
   - `Pilot` (`:activate`, `:begin_closing`, `:close`, `:update_rules` en enregistrant les anciennes et nouvelles valeurs).
   - `Account` (`:freeze`, `:unfreeze`).
   - `Device` (`:revoke` en enregistrant `reason` et `public_key`).
   - `Payout` (`:prepare`, `:mark_paid` avec `reference` et `transfer_id`, `:cancel` avec `cancel_reason`).
3. **Invariant transactionnel :** Si l'écriture de l'audit échoue, toute la transaction métier doit être annulée (`rollback`).

## Hors périmètre
- Audit des requêtes de lecture (`GET`).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/audit/integration_audit_test.exs`

Cas obligatoires :
- `audits_device_revocation_and_account_freeze` : révoquer un appareil et geler un compte → 2 événements exacts dans `audit_events` avec `target_id` et `actor_id` correspondants.
- `audits_full_four_eyes_payout_lifecycle` : `prepare` puis `mark_paid` → 2 événements (`"payout.prepared"` et `"payout.marked_paid"`) portant les deux `actor_id` distincts.
