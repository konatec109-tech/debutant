# BE-14 — Moteur Transactionnel en Partie Double (`Kpay.Ledger.post_transfer/4`)

## Contexte & Objectif Système
Toute écriture dans le Grand Livre doit passer par une porte d'entrée unique (`post_transfer/4`) qui garantit l'équilibre comptable strict (somme des débits == somme des crédits), l'atomicité ACID (tout passe ou rien n'est écrit) et l'idempotence en cas de nouvelle tentative réseau.

## Fichiers concernés
- `lib/kpay/ledger.ex` (modifier — ajouter `post_transfer/4` et `balance/1`)
- `test/kpay/ledger/post_transfer_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat de `post_transfer/4`
```elixir
@type leg :: {ledger_account :: String.t(), direction :: :debit | :credit, amount :: pos_integer()}
@spec post_transfer(
        pilot_id :: Ecto.UUID.t(),
        kind :: atom(),
        idempotency_key :: String.t(),
        legs :: [leg()]
      ) :: {:ok, Transfer.t()} | {:error, :unbalanced_transfer | :empty_legs | term()}
```

### 2. Algorithme et Invariants Comptables (Comment faire)
1. **Validation préalable en mémoire :**
   - Vérifie que `length(legs) >= 2` (sinon `{:error, :empty_legs}`).
   - Vérifie que chaque `amount` est un entier `> 0`.
   - Calcule `total_debits` et `total_credits`. Si `total_debits != total_credits`, retourne immédiatement `{:error, :unbalanced_transfer}` avant même d'ouvrir une transaction SQL.
2. **Exécution atomique et idempotente (`Kpay.Repo.transaction/1`) :**
   - Vérifie d'abord si un `Transfer` avec cet `idempotency_key` existe déjà en base. Si oui, retourne `{:ok, existing_transfer}` (idempotence).
   - Sinon, crée le `Transfer` et insère toutes les `Entry` correspondantes dans la même transaction. Si une contrainte d'unicité concurrente (`unique_violation`) survient sur `idempotency_key`, annule proprement et retourne le `Transfer` existant.

### 3. Calcul du solde (`Kpay.Ledger.balance/1`)
```elixir
@spec balance(ledger_account :: String.t()) :: integer()
```
- Exécute une requête Ecto agrégée directement dans PostgreSQL :
  ```elixir
  from(e in Kpay.Ledger.Entry,
    where: e.ledger_account == ^ledger_account,
    select: coalesce(sum(fragment("CASE WHEN ? = 'credit' THEN ? ELSE -? END", e.direction, e.amount, e.amount)), 0)
  )
  |> Kpay.Repo.one!()
  ```
- **Convention comptable :** Pour un compte client ou marchand (`account:<uuid>`), un crédit augmente le solde (`+`) et un débit le diminue (`-`).

## Hors périmètre
- Verrouillage pessimiste `lock_account!` (traité dans BE-15).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/ledger/post_transfer_test.exs`

Cas obligatoires :
- `posts_balanced_transfer_and_updates_balances` : approvisionnement de `10_000` (`float:abj-2026-10` débité de `10_000`, `account:<id>` crédité de `10_000`) → `balance("account:<id>") == 10_000` et `balance("float:abj-2026-10") == -10_000`.
- `rejects_unbalanced_legs_with_zero_writes` : débit `5_000` et crédit `4_999` → `{:error, :unbalanced_transfer}`, 0 ligne écrite en base.
- `idempotent_replay_returns_existing_transfer` : appeler deux fois `post_transfer` avec `"topup:123"` → un seul `Transfer` en base, solde crédité une seule fois (`10_000` et non `20_000`).
