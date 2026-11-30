# BE-20 — Initiation de Rechargement (`Topup.request`) et Plafond Dynamique du Pilote

## Contexte & Objectif Système
Lorsqu'un client initie un rechargement, le système doit vérifier avant même de contacter Wave/Orange Money que : le compte cible est un client actif, le pilote est ouvert (`:active`), et le futur solde après rechargement ne dépassera pas le plafond réglementaire `pilot.max_balance` (en tenant compte des topups `:requested` encore en attente).

## Fichiers concernés
- `lib/kpay/funding/request_rules.ex` (créer — Validations métier pures)
- `lib/kpay/funding/topup.ex` (modifier — ajouter `create :request`)
- `test/kpay/funding/request_topup_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Règles d'éligibilité (`Kpay.Funding.RequestRules`)
- **Règle 1 (Statut du pilote) :** Le pilote doit être strictement `:active`. Si `:draft`, `:closing` ou `:closed` → `{:error, :pilot_closed}`.
- **Règle 2 (Rôle et statut du compte) :** Seul un compte `:client` avec `status == :active` peut initier un topup. Un `:merchant` ou `:admin` reçoit `{:error, :forbidden}`.
- **Règle 3 (Plafond `max_balance` incluant les demandes ouvertes) :**
  1. Calcule `current_balance = Kpay.Ledger.balance("account:#{account.id}")`.
  2. Calcule `pending_topups = SUM(amount)` des topups du compte ayant `status == :requested` et `expires_at > now`.
  3. Vérifie `current_balance + pending_topups + amount <= pilot.max_balance`. Sinon → `{:error, :max_balance_exceeded}`.

### 2. Génération de référence et tarification (`create :request`)
- `accept([:amount, :provider])`, lie l'acteur via `relate_actor(:account)`.
- Génère une référence lisible unique : `"TOP-" <> Calendar.strftime(DateTime.utc_now(), "%Y%m%d") <> "-" <> Base.encode16(:crypto.strong_rand_bytes(4), case: :upper)`.
- Calcule `fee_amount` à partir de `pilot.fee_bps` via `Kpay.Ledger.Fees.calculate/2`.
- Pose `expires_at: DateTime.add(DateTime.utc_now(), 900, :second)`.

## Hors périmètre
- Confirmation et crédit effectif dans le Grand Livre (traités dans BE-21).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/funding/request_topup_test.exs`

Cas obligatoires :
- `request_topup_ok` : pilote `max_balance: 500_000`, solde `100_000`, demande `50_000` → `:requested`, `reference` générée, `expires_at` à +15 min.
- `rejects_when_exceeding_pilot_max_balance_including_pending` : solde `400_000`, topup ouvert `80_000`, nouvelle demande `20_001` → `{:error, %Ash.Error.Invalid{}}` (`max_balance_exceeded`).
- `rejects_merchant_and_frozen_account` : marchand ou client gelé → `{:error, %Ash.Error.Forbidden{}}`.
- `rejects_when_pilot_closing_or_closed` : pilote en `:closing` → échoue avec `"pilot_closed"`.
