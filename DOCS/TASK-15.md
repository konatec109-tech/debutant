# BE-15 — Verrouillage Pessimiste (`lock_account!`) et Prévention des Deadlocks

## Contexte & Objectif Système
Si deux transactions concurrentes lisent un solde de `10_000` FCFA en même temps et autorisent chacune un débit de `8_000` FCFA, le compte tombe à `-6_000` FCFA (double dépense). Pour empêcher cela, toute opération qui vérifie et débite un solde doit verrouiller la ligne du compte dans PostgreSQL avec `SELECT ... FOR UPDATE` à l'intérieur d'une transaction.

## Fichiers concernés
- `lib/kpay/ledger.ex` (modifier — ajouter `lock_account!/1` et `lock_accounts!/1`)
- `test/kpay/ledger/locking_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrats des fonctions de verrouillage
```elixir
@spec lock_account!(account_id :: Ecto.UUID.t()) :: Kpay.Accounts.Account.t()
@spec lock_accounts!(account_ids :: [Ecto.UUID.t()]) :: [Kpay.Accounts.Account.t()]
```

### 2. Mécanisme SQL Anti-Deadlock (Comment faire)
- **Vérification de transaction active :** Vérifie `Kpay.Repo.in_transaction?()` ; si `false`, lève `RuntimeError, "lock_account! must be called inside a Repo.transaction"`. (Un verrou `FOR UPDATE` hors transaction est immédiatement relâché par PostgreSQL et n'offre aucune protection).
- **Prévention des interblocages (*Deadlocks*) :** Si la transaction A verrouille le compte X puis attend le compte Y, pendant que la transaction B verrouille Y puis attend X, PostgreSQL tue l'une des deux transactions avec une erreur de deadlock.
- **Règle d'ordonnancement canonique :** Dans `lock_accounts!(account_ids)`, déduplique (`Enum.uniq`) et trie toujours les UUID par ordre croissant (`Enum.sort`) avant d'exécuter la requête :
  ```elixir
  sorted_ids = account_ids |> Enum.uniq() |> Enum.sort()

  from(a in Kpay.Accounts.Account,
    where: a.id in ^sorted_ids,
    order_by: [asc: a.id],
    lock: "FOR UPDATE"
  )
  |> Kpay.Repo.all()
  ```

## Hors périmètre
- Verrous distribués Redis/Redlock (inutiles : PostgreSQL est la source de vérité ACID unique).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/ledger/locking_test.exs`

Cas obligatoires :
- `raises_when_called_outside_transaction` : appeler `Ledger.lock_account!(id)` hors `Repo.transaction` → lève `RuntimeError`.
- `serializes_concurrent_debits_without_deadlock` : lancer deux transactions croisées (`lock_accounts!([id_a, id_b])` et `lock_accounts!([id_b, id_a])`) en parallèle → aucune erreur de deadlock PostgreSQL.
