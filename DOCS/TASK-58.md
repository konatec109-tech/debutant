# BE-58 — Observabilité Système, Métriques Telemetry & Healthcheck de Production

## Contexte & Objectif Système
Un ingénieur système doit pouvoir diagnostiquer l'état d'un nœud en production en temps réel : latence des transactions SQL, taille du cache CRL en mémoire ETS, nombre de transactions hors ligne réglées par minute, et disponibilité de PostgreSQL et d'Oban.

## Fichiers concernés
- `lib/kpay/telemetry.ex` (modifier — Attacher les événements `:telemetry` sur `[:kpay, :sync, :batch]` et `[:kpay, :ledger, :transfer]`)
- `lib/kpay_web/controllers/health_controller.ex` (créer — `GET /healthz` et `GET /readyz`)
- `test/kpay_web/controllers/health_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. **`GET /healthz` (Liveness) :** Retourne `200 OK` immédiatement si la VM Erlang répond.
2. **`GET /readyz` (Readiness) :** Exécute `SELECT 1` sur `Kpay.Repo`, vérifie que la clé publique serveur (`Kpay.Crypto.server_public_key/0`) est chargée (32 octets), et retourne `200 %{status: "ready", db: "ok", crypto: "ok"}` (ou `503 Service Unavailable` en cas d'anomalie).
3. **Événements Telemetry :** Émet `:telemetry.execute([:kpay, :sync, :batch], %{duration_us: duration, tx_count: count}, %{pilot_code: code})` à chaque lot traité.

## Hors périmètre
- Déploiement d'un serveur Prometheus/Grafana externe.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/health_controller_test.exs`
- `GET /healthz` et `GET /readyz` retournent `200` avec les métriques attendues.
