# BE-59 — Durcissement Docker de Production (Multi-Stage Release) & Sécurité Réseau

## Contexte & Objectif Système
Prépare l'artefact de déploiement final de `kpay` sous forme d'une image Docker minimale (utilisateur non-root, release Elixir compilée avec ERTS embarqué, zéro outil de build ou code source exposé) prête à tourner sur n'importe quel serveur Linux.

## Fichiers concernés
- `Dockerfile` (créer — Build multi-stage : `builder` Alpine/Debian → `runner` minimal non-root)
- `rel/overlays/bin/migrate` (créer — Script d'exécution des migrations avant démarrage du serveur)
- `docker-compose.prod.yml` (créer — Orchestration `kpay` + `postgres:16`)

## Ce que tu dois faire & Comment le faire
1. Configure `mix release` dans `mix.exs`.
2. Dans le stage final du `Dockerfile`, crée un utilisateur système dédié (`adduser -D -u 10001 kpay`) et bascule avec `USER kpay` (interdiction absolue de faire tourner le serveur en `root`).
3. Vérifie que `KPAY_SERVER_SIGNING_SEED` et `DATABASE_URL` sont injectés uniquement au runtime via variables d'environnement.

## Hors périmètre
- Configuration Kubernetes / Terraform.

## C'est fini quand (test)
Commande de validation :
`docker build -t kpay:local .`
- L'image compile sans erreur et l'exécution de `id` dans le conteneur confirme l'utilisateur non-root `10001`.
