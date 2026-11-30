# BE-41 — Endpoint de Synchronisation Hors Ligne (`POST /api/v1/sync/batch`)

## Contexte & Objectif Système
C'est le point de jonction central entre le monde hors ligne (Bluetooth) et le noyau bancaire en ligne. Lorsqu'un téléphone retrouve le réseau, il envoie son lot de transactions hors ligne signées et reçoit en une seule transaction réseau : le statut de règlement de chaque transaction, un certificat renouvelé à jour, et la dernière CRL si nécessaire.

## Fichiers concernés
- `lib/kpay_web/controllers/sync_controller.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/sync_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Déclare `post "/sync/batch", SyncController, :batch` dans `:api_authenticated` (couplé au plug `Idempotency`).
2. **Validation de l'appareil appelant :**
   - Extrait `device_id`, `transactions` (liste de maps) et `known_crl_version` (entier `>= 0`, défaut `0`) depuis `params`.
   - Vérifie que le `device_id` appartient bien à `current_account` (sinon `404 not_found`).
3. **Exécution :**
   - Appelle `Kpay.Payments.SyncBatch.process(current_account, device, %{transactions: transactions, known_crl_version: known_crl_version})`.
   - Traduit `{:error, :batch_too_large}` en `400 validation_failed`.
   - Retourne `200 OK` avec `%{results, certificate, crl, server_time}`.

## Hors périmètre
- Synchronisation en streaming WebSocket.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/sync_controller_test.exs`

Cas obligatoires :
- `sync_batch_settles_transactions_and_returns_updated_certificate` : un marchand synchronise 2 ventes clients → `200`, solde marchand crédité, certificat retourné.
- `sync_batch_with_double_spend_revokes_payer_and_returns_crl` : synchroniser 2 ventes dépassant le solde d'un client → la 2ᵉ est `:covered`, l'appareil client est révoqué, et la CRL retournée contient sa clé.
- `rejects_sync_for_other_account_device_with_404` : tenter de synchroniser avec le `device_id` d'un autre compte → `404`.
