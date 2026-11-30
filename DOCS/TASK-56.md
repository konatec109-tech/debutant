# BE-56 — Vecteurs de Test Déterministes Inter-Langages (`priv/vectors/core1.json`)

## Contexte & Objectif Système
Lorsqu'un noyau cryptographique est réécrit dans un autre langage (comme Rust pour `kpay-core` ou Kotlin/Swift sur mobile), la seule garantie qu'Elixir, Rust et les téléphones calculent exactement les mêmes signatures au bit près consiste à partager un fichier de **vecteurs de test canoniques** (`Golden Test Vectors`).

## Fichiers concernés
- `priv/vectors/core1.json` (créer — Vecteurs de référence : graines, clés publiques, certificats encodés hex, signatures attendues, CRL)
- `test/kpay/crypto/vectors_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Génère un fichier JSON statique contenant au moins 4 vecteurs complets :
   - Vecteur 1 : Certificat client nominal (`spendable: 12500`, `pilot_code: "abj-2026-10"`, `display_name: "Kouassi Jean"`).
   - Vecteur 2 : Certificat marchand avec caractères UTF-8 accentués (`display_name: "Épicerie Éléphant"`, `spendable: 0`).
   - Vecteur 3 : CRL vide (`version: 0`, `revoked_public_keys: []`).
   - Vecteur 4 : CRL avec 2 clés triées (`version: 2`).
2. Écris un test ExUnit qui lit `priv/vectors/core1.json` et vérifie que `WireCodec` et `Kpay.Crypto` reproduisent **exactement** chaque octet hexadécimal et chaque signature attendue.

## Hors périmètre
- Génération automatique du fichier à chaque test (le fichier est figé et versionné dans Git).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/crypto/vectors_test.exs`
- 100 % des vecteurs de référence passent au bit près.
