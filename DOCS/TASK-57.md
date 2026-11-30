# BE-57 — Squelette du Moteur Système Rust (`native/kpay_core`) et FFI (`Rustler`)

## Contexte & Objectif Système
C'est l'étape charnière vers l'ingénierie système bas niveau : isoler les primitives critiques (encodage binaire `WireCodec`, signature Ed25519 via la crate `ed25519-dalek`, et vérification batch de signatures) dans une bibliothèque **Rust** compilée en NIF natif chargé directement dans l'espace mémoire de la machine virtuelle Erlang (BEAM).

## Fichiers concernés
- `native/kpay_core/Cargo.toml` (créer — Crate Rust avec `rustler` et `ed25519-dalek`)
- `native/kpay_core/src/lib.rs` (créer — Fonctions natives `sign_ed25519`, `verify_ed25519`, `verify_batch_ed25519`)
- `lib/kpay/crypto/rust_nif.ex` (créer — Module Elixir chargeant le NIF et implémentant `@behaviour Kpay.Crypto`)
- `test/kpay/crypto/rust_nif_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. **Sécurité mémoire en Rust (Comment faire) :**
   - Aucun `unwrap()` ou `panic!()` autorisé dans `src/lib.rs` (un `panic!` dans un NIF C/Rust fait crasher toute la VM Erlang). Toutes les erreurs doivent retourner `Result<T, rustler::Error>`.
   - Utilise la vérification par lot `ed25519_dalek::verify_batch` pour vérifier 100 signatures d'un lot `SyncBatch` en une seule passe vectorisée SIMD.
2. **Interchangeabilité totale :**
   - `Kpay.Crypto.RustNif` implémente exactement les mêmes 4 callbacks que `Kpay.Crypto.Native` et passe les mêmes vecteurs de test `priv/vectors/core1.json`.

## Hors périmètre
- Gestion de la base de données depuis Rust (PostgreSQL reste piloté par Elixir/Ecto).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/crypto/rust_nif_test.exs`
- Les vecteurs de `priv/vectors/core1.json` passent à l'identique sur `Kpay.Crypto.Native` et `Kpay.Crypto.RustNif`.
