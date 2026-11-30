# BE-01 — Socle de compilation stricte, Analyse statique et Gestion des Secrets

## Contexte & Objectif Système
Sur un système financier manipulé sans relecteur humain permanent, le compilateur Elixir, Credo et Dialyzer doivent agir comme une barrière infranchissable contre les erreurs de typage, le code mort et les fuites de secrets. Cette tâche verrouille l'environnement d'exécution de `kpay` avant d'écrire la moindre logique métier.

## Fichiers concernés
- `mix.exs` (modifier)
- `.credo.exs` (créer via `mix credo.gen.config`)
- `config/runtime.exs` (modifier)
- `config/test.exs` (modifier)
- `config/dev.exs` (modifier)
- `test/kpay/config_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Verrouillage du compilateur (`mix.exs`)
- **Action :** Dans la fonction `project/0` de `mix.exs`, ajoute l'option `elixirc_options: [warnings_as_errors: Mix.env() in [:dev, :test]]`.
- **Comment faire :** Ne l'active pas en `:prod` pour éviter qu'un avertissement mineur n'empêche un redémarrage critique en production, mais rends-le bloquant en `:dev` et `:test`.
- **Dépendances à ajouter dans `deps/0` :**
  - `{:credo, "~> 1.7", only: [:dev, :test], runtime: false}`
  - `{:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}`
- **Alias `precommit` dans `aliases/0` :**
  ```elixir
  precommit: [
    "compile --warnings-as-errors",
    "format --check-formatted",
    "credo --strict",
    "test"
  ]
  ```

### 2. Chargement sécurisé de la graine Ed25519 (`config/runtime.exs`)
- **Contrat :**
  - Variable d'environnement attendue : `KPAY_SERVER_SIGNING_SEED` (chaîne hexadécimale de exactement 64 caractères représentant 32 octets bruts).
  - Clé de configuration interne : `config :kpay, :server_signing_seed, binary_seed` (où `is_binary(binary_seed)` et `byte_size(binary_seed) == 32`).
- **Comment faire (Mécanisme étape par étape) :**
  1. Crée une fonction privée ou un module helper `Kpay.Config.parse_signing_seed!(hex_string)` qui :
     - Vérifie que `is_binary(hex_string)` et que `String.trim(hex_string) != ""`.
     - Décode l'hexadécimal avec `Base.decode16(hex_string, case: :mixed)`.
     - Vérifie par pattern matching que le résultat est `{:ok, <<seed::binary-size(32)>>}`.
     - Si le décodage échoue ou si la taille n'est pas exactement 32 octets, lève une exception explicite (`raise ArgumentError, "KPAY_SERVER_SIGNING_SEED must be a valid 32-byte hex string"`). **Ne jamais interpoler `hex_string` dans le message d'erreur** pour éviter qu'une clé partielle n'apparaisse dans les crash dumps ou les logs.
  2. Dans `config/runtime.exs`, appelle ce parseur uniquement si `config_env() == :prod` (ou si `System.get_env("KPAY_SERVER_SIGNING_SEED")` est présent).
  3. Dans `config/test.exs` et `config/dev.exs`, configure une graine fixe de 32 octets (`:binary.copy(<<1>>, 32)` ou `Base.decode16!("0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20")`) avec le commentaire `# TEST ONLY - DO NOT USE IN PRODUCTION`.

## Hors périmètre
- Génération automatique de clé si la variable est absente.
- Implémentation des fonctions `sign_cert/1` ou `verify/3` (traitées dans le Bloc 4).

## C'est fini quand (test)
Commande de validation :
`mix deps.get && mix test test/kpay/config_test.exs && mix precommit`

Cas obligatoires :
- `valid_hex_seed_loads_32_bytes` : une chaîne de 64 caractères hexadécimaux retourne un binaire de `byte_size == 32`.
- `rejects_short_or_long_seed` : 62 caractères ou 66 caractères → lève `ArgumentError`.
- `rejects_non_hex_characters` : 64 caractères contenant `"zz"` → lève `ArgumentError`.
- `never_leaks_secret_in_error_or_logs` : capturer `ExUnit.CaptureLog` et inspecter le message d'erreur de `ArgumentError` → aucune sous-chaîne de la graine testée n'est présente.
