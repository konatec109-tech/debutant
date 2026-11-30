# BE-60 — Qualification Finale du Système & Livre Blanc d'Architecture

## Contexte & Objectif Système
Dernier jalon du projet : exécuter l'intégralité de la suite de tests (unitaires, concurrence, propriétés, attaques et vecteurs cryptographiques), vérifier l'absence totale de warnings Credo/Dialyzer, et documenter l'architecture complète de `kpay` dans `ARCHITECTURE.md` (diagrammes de flux, invariants ACID, format binaire `CORE-1` et procédure de reprise sur incident).

## Fichiers concernés
- `ARCHITECTURE.md` (créer)
- `README.md` (mettre à jour avec le guide de démarrage rapide)

## Ce que tu dois faire & Comment le faire
1. Rédige `ARCHITECTURE.md` en documentant de mémoire (sans copier-coller) :
   - Le cycle de vie d'un franc CFA numérique (Topup → CreditLot FIFO → Certificat Ed25519 → Paiement BLE → SyncBatch → Payout à 4 yeux).
   - Comment le verrouillage `FOR UPDATE` et l'ordonnancement des UUID empêchent les deadlocks et doubles dépenses.
   - Comment la CRL globale et le mode `:covered` protègent les marchands contre la fraude hors ligne.
2. Lance la validation globale complète : `mix precommit && mix dialyzer`.

## Hors périmètre
- Nouvelles fonctionnalités métier.

## C'est fini quand (test)
Commande de validation :
`mix precommit && mix dialyzer`
- 0 warning, 0 erreur Dialyzer, 100 % des tests des 60 tâches au vert.
