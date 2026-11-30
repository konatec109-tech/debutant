# BE-24 — Audit & Qualification du Sous-Système Financier (Ledger + Funding)

## Contexte & Objectif Système
Ce jalon clôture toute la couche comptable en ligne (Grand Livre, Lots FIFO, Topups et Idempotence HTTP) avant d'attaquer la cryptographie Ed25519 et la synchronisation hors ligne.

## Fichiers concernés
- `lib/kpay/ledger/*`
- `lib/kpay/funding/*`
- `lib/kpay/idempotency/*`
- `test/kpay/ledger/*`
- `test/kpay/funding/*`

## Ce que tu dois faire & Comment le faire
1. Exécute `mix precommit && mix dialyzer`.
2. Vérifie que toutes les tables financières (`ledger_transfers`, `ledger_entries`, `credit_lots`, `topups`, `idempotency_records`) ont leurs index et contraintes `CHECK` PostgreSQL actifs.

## Hors périmètre
- Signature cryptographique et certificats hors ligne (démarrés dans BE-25).

## C'est fini quand (test)
Commande de validation :
`mix precommit && mix dialyzer`
- 0 warning, 0 erreur Dialyzer, 100 % des tests de BE-01 à BE-23 au vert.
