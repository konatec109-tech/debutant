# BE-49 — Tâches Mix d'Exploitation (`mix kpay.bootstrap` & `mix kpay.pilot`)

## Contexte & Objectif Système
Lors du déploiement initial d'un nœud serveur (ou d'un nouveau pilote sur le terrain), l'équipe d'exploitation a besoin de commandes CLI déterministes et idempotentes pour créer le premier compte `superadmin`, initialiser un pilote, et inspecter l'état financier (trésorerie `float`, frais collectés, encours clients/marchands) sans passer par une console IEx interactive risquée.

## Fichiers concernés
- `lib/mix/tasks/kpay.bootstrap.ex` (créer — Création idempotente du premier `superadmin` et pilote)
- `lib/mix/tasks/kpay.reconcile.ex` (créer — Audit comptable complet d'un pilote en CLI)
- `test/mix/tasks/kpay_tasks_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. **`mix kpay.bootstrap --phone +2250700000000 --pilot-code abj-2026-10 --pilot-name "Abidjan"` :**
   - Démarre l'application (`Mix.Task.run("app.start")`).
   - Crée le pilote s'il n'existe pas encore, crée le compte `superadmin` s'il n'existe pas encore, et lui accorde `AdminPilotAccess`.
   - Idempotent : relancer la commande deux fois affiche `"Already bootstrapped"` et réussit sans erreur.
2. **`mix kpay.reconcile --pilot-code abj-2026-10` :**
   - Calcule et affiche un tableau récapitulatif :
     - Solde `float:<pilot_code>` (passif émis)
     - Solde `fees:<pilot_code>` (revenus collectés)
     - Somme des soldes clients (`SUM(account:<client>)`)
     - Somme des soldes marchands (`SUM(account:<merchant>)`)
     - **Écart comptable (`float + fees + clients + marchands`)** : doit être strictement égal à **`0`**. Si `!= 0`, le CLI quitte avec un code d'erreur système `exit({:shutdown, 1})`.

## Hors périmètre
- Import massif CSV d'utilisateurs (peut être ajouté ultérieurement).

## C'est fini quand (test)
Commande de validation :
`mix test test/mix/tasks/kpay_tasks_test.exs`

Cas obligatoires :
- `bootstrap_is_idempotent` : exécuter deux fois `Mix.Tasks.Kpay.Bootstrap.run/1` crée exactement 1 pilote et 1 superadmin.
- `reconcile_verifies_zero_sum_invariant` : après topups, paiements P2P et payouts, `reconcile` confirme que la somme algébrique globale vaut strictement `0`.
