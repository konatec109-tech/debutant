# BE-30 — Audit Cryptographique & Qualification du Bloc 4

## Contexte & Objectif Système
Ce jalon valide l'intégralité de la chaîne de confiance cryptographique (génération Ed25519 native, émission de certificats de 24h, révocation globale et CRL mise en cache) avant d'aborder le règlement des paiements hors ligne Bluetooth.

## Fichiers concernés
- `lib/kpay/crypto/*`
- `lib/kpay/payments/certificates.ex`
- `lib/kpay/payments/revocation.ex`
- `lib/kpay/payments/crl.ex`

## Ce que tu dois faire & Comment le faire
1. Exécute `mix precommit && mix dialyzer`.
2. Vérifie via `grep -rn ":crypto\." lib/` que **seul** `lib/kpay/crypto/native.ex` (et le hachage OTP/Token) appelle `:crypto`, et qu'aucun module métier n'effectue d'encodage JSON ou binaire directement.

## Hors périmètre
- Synchronisation par lots (`POST /sync/batch`, démarrée dans BE-31).

## C'est fini quand (test)
Commande de validation :
`mix precommit && mix dialyzer`
- 0 warning, 0 erreur Dialyzer, 100 % des tests de BE-01 à BE-29 au vert.
