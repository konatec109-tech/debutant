# BE-17 — Test de Stress Concurrence & Vérification des Invariants Comptables

## Contexte & Objectif Système
La preuve ultime de la solidité d'un moteur financier réside dans sa résistance aux accès simultanés. Cette tâche soumet le Grand Livre à une rafale de transactions concurrentes pour prouver mathématiquement qu'aucune double dépense ni création monétaire ex nihilo n'est possible.

## Fichiers concernés
- `test/kpay/ledger/concurrency_stress_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. **Scénario 1 — Rafale de débits concurrents sur un même compte :**
   - Approvisionne un client à `10_000` FCFA.
   - Lance 20 tâches concurrentes (`Task.async_stream(1..20, ..., max_concurrency: 20)`) qui tentent chacune de transférer `1_000` FCFA vers un marchand (avec 20 `idempotency_key` distinctes).
   - Vérifie : exactement **10** retours `{:ok, _}`, exactement **10** retours `{:error, :insufficient_funds}`, solde final du client == `0`, somme des soldes marchand + frais == `10_000`.
2. **Scénario 2 — Rafale de rejeux idempotents concurrents :**
   - Lance 15 tâches simultanées appelant `transfer_p2p` avec la **même** `idempotency_key` pour `2_000` FCFA.
   - Vérifie : le client n'est débité qu'une seule fois (`8_000` FCFA restants), un seul `Transfer` existe en base.
3. **Invariant global :**
   - À la fin du test, requête toutes les lignes de `ledger_entries` et vérifie que `SUM(credit) - SUM(debit) == 0`.

## Hors périmètre
- Benchmarks de latence réseau HTTP.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/ledger/concurrency_stress_test.exs --repeat 5`
- Les 5 exécutions consécutives passent à 100 % sans aucun deadlock ni solde négatif.
