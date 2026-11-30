# BE-33 — Règlement Atomique Hors Ligne (`Settler`), Mode Découvert (`:covered`) et Révocation Fraude

## Contexte & Objectif Système
Lorsqu'une transaction hors ligne est cryptographiquement authentique, le serveur doit honorer le paiement envers le marchand même si le client a dépensé plus que son solde réel en effectuant plusieurs paiements hors ligne successifs (attaque par double dépense hors ligne). Dans ce cas :
- Si le client a un solde suffisant : la transaction est réglée normalement (`status: :settled`).
- Si le client n'a pas assez de fonds : le fonds de garantie du pilote (`float:<pilot_code>`) couvre la différence auprès du marchand (`status: :covered`), le compte client est débité de tout son solde disponible, et son appareil est **immédiatement révoqué pour fraude (`reason: :fraud`)** et ajouté à la CRL globale.

## Fichiers concernés
- `lib/kpay/payments/settler.ex` (créer — Règlement atomique d'une transaction vérifiée)
- `test/kpay/payments/settler_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `Kpay.Payments.Settler.settle/1`
```elixir
@spec settle(raw_packet :: map()) ::
        {:ok, OfflineTransaction.t()} | {:error, term()}
```

### 2. Algorithme Transactionnel ACID (Comment faire)
1. **Idempotence immédiate (`tx_id`) :**
   - Vérifie si `OfflineTransaction` avec `tx_id` existe déjà en base. Si oui, retourne `{:ok, existing_tx}` sans rien réexécuter.
2. **Vérification cryptographique :**
   - Appelle `OfflineVerifier.verify_packet(raw_packet)`.
   - Si `{:error, reason}` : insère une `OfflineTransaction` avec `status: :rejected`, `rejection_reason: Atom.to_string(reason)`, `transfer_id: nil`, et retourne `{:ok, rejected_tx}` (ainsi le client mobile sait que ce paquet a été traité et rejeté définitivement, sans le renvoyer en boucle).
3. **Règlement dans `Kpay.Repo.transaction/1` :**
   - Verrouille les deux comptes (`Kpay.Ledger.lock_accounts!([payer_id, payee_id])`).
   - Vérifie que `payer_id != payee_id` et que `payee.role == :merchant`.
   - Calcule les frais du pilote via `Kpay.Ledger.Fees.calculate(amount, pilot.fee_bps)` (`%{gross: amount, fee: fee, net: net}`).
   - Lit `payer_balance = Kpay.Ledger.balance("account:#{payer_id}")`.
   - **Cas A — Solde suffisant (`payer_balance >= amount`) :**
     - `status = :settled`
     - `legs = [{"account:#{payer_id}", :debit, amount}, {"account:#{payee_id}", :credit, net}, {"fees:#{pilot.code}", :credit, fee}]` (en omettant `fees` si `fee == 0`).
   - **Cas B — Double dépense hors ligne détectée (`payer_balance < amount`) :**
     - `status = :covered`
     - `deficit = amount - payer_balance` (le montant couvert par le fonds de garantie `float:<pilot.code>`).
     - `legs` : débite `"account:#{payer_id}"` de `payer_balance` (si `> 0`), débite `"float:#{pilot.code}"` de `deficit`, crédite `"account:#{payee_id}"` de `net`, et crédite `"fees:#{pilot.code}"` de `fee` (si `> 0`). Vérifie que `SUM(debits) == SUM(credits) == amount`.
     - **Sanction immédiate :** Révoque l'appareil du payeur avec `reason: :fraud` (ce qui crée automatiquement l'entrée dans `revocations` et invalide le cache CRL) et passe le compte payeur en `status: :frozen`.
   - Poste le `Transfer` (`kind: :p2p_offline`, `idempotency_key: "offline:#{tx_id}"`) et crée l'enregistrement `OfflineTransaction`.

## Hors périmètre
- Recouvrement juridique de la créance sur le client fraudeur.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payments/settler_test.exs`

Cas obligatoires :
- `settles_valid_offline_tx_and_credits_merchant` : client avec `10_000`, paiement `4_000` (`fee_bps: 100`) → `status == :settled`, client `6_000`, marchand `+3_960`, `fees` `+40`.
- `covers_double_spend_and_revokes_device_for_fraud` : client avec certificat à `10_000` signe deux paiements hors ligne de `7_000` chacun (`tx_1` et `tx_2`). `tx_1` passe en `:settled` (reste `3_000`) ; `tx_2` passe en `:covered` (`float` couvre `4_000`, marchand reçoit `6_930`), l'appareil du client passe en `:revoked` (`reason: :fraud`), sa clé entre dans `Crl.current()`, et son compte est `:frozen`.
- `idempotent_sync_does_not_double_debit` : soumettre `tx_1` deux fois → 1 seul `Transfer`, client reste à `6_000`.
