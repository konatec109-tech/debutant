# BE-22 — Expiration Automatique des Topups Non Payés (`Kpay.Funding.ExpireTopups`)

## Contexte & Objectif Système
Un topup resté en `:requested` au-delà de 15 minutes bloque artificiellement la capacité de rechargement du client (`max_balance`). Un worker Oban périodique bascule automatiquement les topups périmés en `:expired` pour libérer le plafond du compte.

## Fichiers concernés
- `lib/kpay/funding/expire_topups.ex` (créer — `Oban.Worker`)
- `config/config.exs` (ajouter le cron Oban toutes les 5 minutes)
- `test/kpay/funding/expire_topups_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Implémente `Kpay.Funding.ExpireTopups` avec `use Oban.Worker, queue: :funding, max_attempts: 3`.
2. Dans `perform(_job)`, sélectionne tous les `Topup` où `status == :requested` et `expires_at <= DateTime.utc_now()`.
3. Pour chacun, exécute l'action `:expire` (`status: :expired`).
4. Vérifie qu'une fois expiré, ce topup n'est plus comptabilisé dans `pending_topups` lors d'un nouveau `Topup.request`.

## Hors périmètre
- Relance SMS au client.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/funding/expire_topups_test.exs`

Cas obligatoires :
- `expires_stale_requested_topups_and_frees_max_balance` : client avec `max_balance: 20_000` fait un topup de `20_000` qui expire ; après exécution du worker, il peut demander un nouveau topup de `20_000`.
- `leaves_fresh_topups_untouched` : un topup dont `expires_at` est dans le futur reste `:requested`.
