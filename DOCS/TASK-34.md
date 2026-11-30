# BE-34 — Synchronisation par Lots (`Kpay.Payments.SyncBatch.process/2`)

## Contexte & Objectif Système
Lorsqu'un marchand ou un client retrouve une connexion Internet en fin de journée, son téléphone envoie en une seule requête HTTP (`POST /sync/batch`) un lot de transactions hors ligne accumulées (ex: jusqu'à 100 transactions) et reçoit en retour : le statut individuel de chaque transaction (`settled`, `covered`, `rejected`), un **certificat neuf** régénéré avec son nouveau solde, et la **CRL à jour** si sa version locale est en retard.

## Fichiers concernés
- `lib/kpay/payments/sync_batch.ex` (créer — Orchestrateur de lot)
- `test/kpay/payments/sync_batch_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `Kpay.Payments.SyncBatch.process/3`
```elixir
@spec process(
        account :: Kpay.Accounts.Account.t(),
        device :: Kpay.Accounts.Device.t(),
        params :: %{
          transactions: [map()],
          known_crl_version: non_neg_integer()
        }
      ) ::
        {:ok, %{
          results: [%{tx_id: String.t(), status: atom(), rejection_reason: String.t() | nil}],
          certificate: map() | nil,
          crl: map() | nil,
          server_time: String.t()
        }}
```

### 2. Règles d'exécution du lot (Comment faire)
1. **Validation de taille du lot :** Limite le lot à **100 transactions maximum** par appel (`length(transactions) <= 100`, sinon `{:error, :batch_too_large}`).
2. **Tri chronologique avant règlement :** Trie les transactions du lot par `occurred_at` croissant avant d'appeler `Settler.settle/1` sur chacune. *(Cela garantit que la première dépense légitime d'un client est traitée en `:settled` avant un éventuel dépassement en `:covered`).*
3. **Isolation des erreurs par transaction :** Si une transaction est mal formée ou falsifiée (`:rejected`), elle n'annule **pas** les autres transactions valides du lot. Chaque transaction produit son entrée dans `results`.
4. **Mise à jour de `device.last_synced_at` :** Pose `last_synced_at: DateTime.utc_now()` sur l'appareil qui synchronise.
5. **Régénération du certificat :** Appelle `Kpay.Payments.Certificates.issue(device)`. Si le téléphone synchronisant a lui-même été révoqué pendant le lot (par exemple s'il a commis une double dépense), `certificate` vaut `nil`.
6. **Delta CRL :** Appelle `crl = Kpay.Payments.Crl.current()`. Si `crl.version > known_crl_version`, inclut `crl` dans la réponse ; sinon retourne `crl: nil` pour économiser la bande passante mobile.

## Hors périmètre
- Contrôleur HTTP Phoenix `SyncController` (traité dans le Bloc 8).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payments/sync_batch_test.exs`

Cas obligatoires :
- `processes_mixed_batch_and_returns_fresh_cert` : lot contenant 2 transactions valides et 1 falsifiée → 2 `:settled`, 1 `:rejected`, `certificate` neuf reflétant le nouveau solde, `last_synced_at` mis à jour.
- `includes_crl_only_when_version_is_newer` : `known_crl_version: 0` alors que CRL est en v2 → `crl` présent ; `known_crl_version: 2` → `crl == nil`.
- `rejects_batch_exceeding_100_transactions` : 101 transactions → `{:error, :batch_too_large}`.
