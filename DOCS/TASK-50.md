# BE-50 — Audit & Qualification Complète de la Couche API et Administration

## Contexte & Objectif Système
Ce jalon valide l'ensemble des endpoints mobiles, des contrôleurs d'administration, du journal d'audit immuable et des outils CLI avant d'entrer dans le bloc final consacré à l'ingénierie de résilience (tests de propriétés, chaos, benchmarking et pont binaire Rust).

## Fichiers concernés
- `lib/kpay_web/*`
- `lib/kpay/audit/*`
- `lib/mix/tasks/*`

## Ce que tu dois faire & Comment le faire
1. Exécute `mix precommit && mix dialyzer`.
2. Vérifie via `mix phx.routes` que toutes les routes respectent le préfixe `/api/v1`, que `GET /api/v1/crl` est bien public, et qu'aucune route `POST /api/v1/payouts` n'est exposée côté mobile.

## Hors périmètre
- Tests de propriétés stochastiques et pont Rust (traités dans BE-51 à BE-60).

## C'est fini quand (test)
Commande de validation :
`mix precommit && mix dialyzer`
- 0 warning, 0 erreur Dialyzer, 100 % des tests de BE-01 à BE-49 au vert.
