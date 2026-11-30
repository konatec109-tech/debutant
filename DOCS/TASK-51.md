# BE-51 — Limiteur de Débit en Mémoire ETS (`KpayWeb.Plugs.RateLimiter`)

## Contexte & Objectif Système
Les endpoints publics sensibles (`POST /auth/otp/request`, `POST /auth/otp/verify`) sont exposés aux attaques par déni de service et au spam SMS. Plutôt que d'ajouter une dépendance externe Redis coûteuse en latence réseau, nous implémentons un compteur atomique glissant directement dans une table **ETS** (*Erlang Term Storage*) en mémoire vive de la BEAM, avec nettoyage périodique automatique.

## Fichiers concernés
- `lib/kpay/rate_limit.ex` (créer — Table ETS et opération atomique `:ets.update_counter/4`)
- `lib/kpay/application.ex` (modifier — démarrer la table ETS au boot de l'arbre de supervision)
- `lib/kpay_web/plugs/rate_limiter.ex` (créer — Plug HTTP `429 Too Many Requests`)
- `test/kpay_web/plugs/rate_limiter_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Mécanisme Atomique ETS (`Kpay.RateLimit.check/3`) — Comment faire
```elixir
@spec check(bucket :: String.t(), max_requests :: pos_integer(), window_seconds :: pos_integer()) ::
        :ok | {:error, :rate_limited, retry_after_seconds :: pos_integer()}
```
1. Au démarrage de `Kpay.Application`, crée une table ETS nommée `:kpay_rate_limits` avec les options `[:set, :public, :named_table, write_concurrency: true, read_concurrency: true]`.
2. Calcule la fenêtre temporelle courante : `window_id = div(System.system_time(:second), window_seconds)`.
3. Utilise la primitive atomique verrou-libre d'Erlang :
   ```elixir
   key = {bucket, window_id}
   count = :ets.update_counter(:kpay_rate_limits, key, {2, 1}, {key, 0})
   ```
   *(Cette opération incrémente le compteur en une seule instruction atomique C sans race condition même sous 10 000 requêtes simultanées).*
4. Si `count <= max_requests`, retourne `:ok`. Sinon calcule `retry_after = window_seconds - rem(System.system_time(:second), window_seconds)` et retourne `{:error, :rate_limited, retry_after}`.

### 2. Branchement HTTP (`KpayWeb.Plugs.RateLimiter`)
- Applique sur `POST /api/v1/auth/otp/request` : maximum **3 requêtes par 10 minutes** par numéro de téléphone et **10 requêtes par minute** par adresse IP.
- En cas de dépassement, ajoute l'en-tête `Retry-After` et renvoie `429 Too Many Requests` (`%{error: %{code: "rate_limited", message: "Too many requests"}}`).

## Hors périmètre
- Synchronisation distribuée des compteurs entre plusieurs nœuds (un nœud unique gère facilement > 50 000 req/s en ETS).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/plugs/rate_limiter_test.exs`

Cas obligatoires :
- `allows_up_to_limit_and_blocks_exceeding_requests_with_429` : 3 appels réussissent, le 4ᵉ renvoie `429` avec header `retry-after`.
- `thread_safe_under_concurrent_burst` : 50 processus concurrents frappent le même bucket avec limite `20` → exactement `20` reçoivent `:ok` et `30` reçoivent `:rate_limited`.
