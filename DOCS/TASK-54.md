# BE-54 — Benchmarking de Débit Transactionnel & Optimisation d'Index PostgreSQL

## Contexte & Objectif Système
Sur le terrain, des centaines de marchands synchronisent leurs ventes au même moment en fin de journée. Cette tâche mesure le débit réel (transactions par seconde) du moteur de règlement `SyncBatch` et de `Ledger.balance/1`, et valide via `EXPLAIN ANALYZE` qu'aucune requête critique ne fait de balayage séquentiel de table (*Seq Scan*).

## Fichiers concernés
- `priv/repo/migrations/*_add_performance_indexes.exs` (créer)
- `mix/tasks/kpay.bench.ex` (créer — Script de mesure de débit local)

## Ce que tu dois faire & Comment le faire
1. **Audit des plans d'exécution PostgreSQL (`EXPLAIN ANALYZE`) :**
   - Vérifie la présence d'index composites couvrants sur :
     - `ledger_entries (ledger_account, direction, amount)` (Index-Only Scan pour `Ledger.balance/1`).
     - `offline_transactions (payee_account_id, status, occurred_at)` (pour `Statement.build/3`).
     - `devices (account_id, status)` (pour le verrouillage rapide lors de `:enroll`).
2. **Tâche de benchmark (`mix kpay.bench`) :**
   - Crée 50 comptes clients et 10 marchands, puis exécute **1 000 règlements de transactions hors ligne** répartis sur 10 processus concurrents.
   - Mesure et affiche la latence médiane (`p50`), la latence au 99ᵉ centile (`p99`) et le débit global (`tx/sec`).

## Hors périmètre
- Tests de charge distribués multi-machines (k6 / Locust).

## C'est fini quand (test)
Commande de validation :
`mix ecto.migrate && mix kpay.bench`
- Latence `p99` d'un règlement transactionnel `< 50 ms` en local, et aucun `Seq Scan` sur `ledger_entries` ou `offline_transactions`.
