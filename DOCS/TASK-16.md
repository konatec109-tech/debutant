# BE-16 — Transfert P2P Atomique avec Frais Dynamiques (`Kpay.Ledger.transfer_p2p/4`)

## Contexte & Objectif Système
Lors d'un paiement ou d'un transfert entre deux acteurs d'un pilote, le système prélève les frais configurés sur le pilote (`fee_bps` en points de base, 100 bps = 1 %) et ventile en une seule transaction atomique : le débit total chez le payeur, le crédit net chez le bénéficiaire, et le crédit des frais sur le compte technique `fees:<pilot_code>`.

## Fichiers concernés
- `lib/kpay/ledger/fees.ex` (créer — Calcul pur des frais en centimes/FCFA entiers)
- `lib/kpay/ledger.ex` (modifier — ajouter `transfer_p2p/4`)
- `test/kpay/ledger/transfer_p2p_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Calcul déterministe des frais (`Kpay.Ledger.Fees.calculate/2`)
```elixir
@spec calculate(amount :: pos_integer(), fee_bps :: non_neg_integer()) ::
        %{gross: pos_integer(), fee: non_neg_integer(), net: pos_integer()}
```
- **Formule entière (sans virgule flottante — jamais de `Float` en finance) :**
  - `fee = div(amount * fee_bps, 10_000)` (arrondi entier inférieur, ou arrondi supérieur selon règle métier documentée — reste cohérent partout).
  - `net = amount - fee`.
  - Invariant : `net + fee == gross`.

### 2. Exécution de `transfer_p2p(payer, payee, amount, idempotency_key)`
1. Ouvre `Kpay.Repo.transaction/1`.
2. Appelle `lock_accounts!([payer.id, payee.id])`.
3. Vérifie `payer.id != payee.id` (sinon `Repo.rollback(:same_account)`).
4. Vérifie `payer.status == :active` et `payee.status == :active` (sinon `Repo.rollback(:account_frozen)`).
5. Vérifie `balance("account:#{payer.id}") >= amount` (sinon `Repo.rollback(:insufficient_funds)`).
6. Charge le pilote pour obtenir `pilot.code` et `pilot.fee_bps`, calcule `%{fee: fee, net: net}`.
7. Construit les écritures (`legs`) :
   - Si `fee > 0` : `[{"account:#{payer.id}", :debit, amount}, {"account:#{payee.id}", :credit, net}, {"fees:#{pilot.code}", :credit, fee}]`.
   - Si `fee == 0` : `[{"account:#{payer.id}", :debit, amount}, {"account:#{payee.id}", :credit, amount}]`.
8. Appelle `post_transfer(pilot.id, :p2p_online, idempotency_key, legs)`.

## Hors périmètre
- Règlement des transactions hors ligne Bluetooth (qui peuvent passer en découvert `:covered` — traité dans le Bloc 6).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/ledger/transfer_p2p_test.exs`

Cas obligatoires :
- `transfers_net_amount_and_credits_pilot_fees` : montant `10_000`, `fee_bps: 150` (1.5 %) → payeur `-10_000`, marchand `+9_850`, `fees:<pilot_code>` `+150`.
- `zero_fee_pilot_creates_only_two_entries` : `fee_bps: 0` → 2 écritures uniquement (pas de ligne `fees:` à 0).
- `rejects_insufficient_funds_without_side_effects` : solde `5_000`, transfert `5_001` → `{:error, :insufficient_funds}`, soldes inchangés.
