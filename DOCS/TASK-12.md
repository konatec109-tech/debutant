# BE-12 — Audit de Sécurité & Qualification du Sous-Système Identité/Appareils

## Contexte & Objectif Système
Avant d'attaquer la couche financière (Grand Livre ACID), ce jalon valide l'étanchéité complète de la gestion des identités, des sessions et des appareils matériels sous analyse statique stricte.

## Fichiers concernés
- `lib/kpay/accounts/*`
- `lib/kpay/pilots/*`
- `test/kpay/accounts/*`
- `test/kpay/pilots/*`

## Ce que tu dois faire & Comment le faire
1. Exécute `mix precommit` pour vérifier l'absence totale de warnings de compilation et d'alertes Credo.
2. Exécute `mix dialyzer` pour vérifier la cohérence des types sur tous les modules créés de `BE-01` à `BE-11`.
3. Audite les fichiers de logs et les messages d'erreur de `OtpChallenge`, `ApiToken` et `Device` pour garantir qu'aucun `code_hash`, `token_hash` ou `raw_token` n'est jamais exposé dans les inspections de structs (`sensitive?: true`).

## Hors périmètre
- Toute écriture comptable (démarrée dans BE-13).

## C'est fini quand (test)
Commande de validation :
`mix precommit && mix dialyzer`
- 0 warning, 0 erreur Dialyzer, 100 % des tests des Blocs 1 et 2 au vert.
