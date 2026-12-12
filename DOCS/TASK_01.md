# BE-01 — Socle de compilation stricte, Analyse statique et Gestion des Secrets

## Contexte & Objectif Système
Sur un système financier manipulé sans relecteur humain permanent, le compilateur Elixir, Credo et Dialyzer doivent agir comme une barrière infranchissable contre les erreurs de typage, le code mort et les fuites de secrets. Cette tâche verrouille l'environnement d'exécution de `kpay` avant d'écrire la moindre logique métier.

## Fichiers concernés
- `mix.exs` (modifier — options de compilation, Credo, Dialyzer, alias `precommit`)
- `.credo.exs` (créer via `mix credo.gen.config`)
- `lib/kpay/config.ex` (créer — parseur pur de la graine Ed25519)
- `config/runtime.exs` (créer — lecture de la variable d'environnement en `:prod`)
- `config/dev.exs` (modifier — graine fixe de développement)
- `config/test.exs` (modifier — graine fixe de test)
- `test/kpay/config_test.exs` (créer — tests unitaires du parseur et anti-fuite)

## Ce que tu dois faire & Comment le faire

### 1. Verrouillage du compilateur (`mix.exs`)
- Dans `project/0`, ajoute `elixirc_options: [warnings_as_errors: Mix.env() in [:dev, :test]]` et `aliases: aliases()`.
- Dans `application/0`, ajoute `:crypto` dans `extra_applications: [:logger, :crypto]`.
- Dans `deps/0`, ajoute `{:credo, "~> 1.7", only: [:dev, :test], runtime: false}` et `{:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}`.
- Définis l'alias `precommit` enchaînant : `compile --warnings-as-errors`, `format --check-formatted`, `credo --strict`, `test`.

### 2. Module pur de validation (`lib/kpay/config.ex`)
- Crée `Kpay.Config.parse_signing_seed!(hex)` (`@spec parse_signing_seed!(String.t() | nil) :: <<_::256>>`).
- Nettoie avec `String.trim/1`, décode en hexadécimal avec `Base.decode16(..., case: :mixed)` et vérifie par pattern matching binaire `{:ok, <<seed::binary-size(32)>>}`.
- En cas d'échec (`nil`, mauvaise longueur, caractères invalides), lève `ArgumentError` avec un message **statique** sans jamais interpoler `hex`.

### 3. Branchement par environnement (`runtime.exs`, `dev.exs`, `test.exs`)
- **`config/runtime.exs` (`:prod` uniquement) :** Lit `System.get_env("KPAY_SERVER_SIGNING_SEED")`, appelle `Kpay.Config.parse_signing_seed!/1`, et enregistre `config :kpay, server_signing_seed: seed`.
- **`config/dev.exs` et `config/test.exs` :** Définissent une fausse graine fixe de 32 octets (`# TEST/DEV ONLY - DO NOT USE IN PRODUCTION`).

## Hors périmètre
- Génération automatique de clé si la variable est absente.
- Implémentation des fonctions `sign_cert/1` ou `verify/3` (traitées dans le Bloc 5).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/config_teshttps://docs.google.com/forms/d/1ilqHy9qChWpblARh3DPfaPAnklK18yf60KxKEpeuLz0/edit#settingst.exs && mix precommit`

Cas obligatoires :
- `valid_hex_seed_loads_32_bytes` : 64 caractères hexadécimaux (majuscules/minuscules, avec espaces) → binaire de `byte_size == 32`.
- `rejects_short_or_long_seed` : 62 caractères, 66 caractères ou `nil` → lève `ArgumentError`.
- `rejects_non_hex_characters` : 64 caractères contenant `"zz"` → lève `ArgumentError`.
- `never_leaks_secret_in_error_or_logs` : capturer `ExUnit.CaptureLog` et inspecter `err.message` → aucune sous-chaîne du secret testé n'apparaît.
