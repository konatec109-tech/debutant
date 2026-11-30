# BE-52 — Tests de Propriétés Stochastiques du Grand Livre (`StreamData`)

## Contexte & Objectif Système
Les tests unitaires classiques ne testent que les scénarios imaginés par le développeur. Les tests de propriétés (*Property-Based Testing*) génèrent des centaines de séquences aléatoires d'opérations financières (topups, transferts P2P avec frais variables, paiements hors ligne, expirations, payouts) et vérifient qu'après chaque séquence, les lois mathématiques du Grand Livre restent inviolées.

## Fichiers concernés
- `mix.exs` (ajouter `{:stream_data, "~> 1.1", only: :test}`)
- `test/kpay/ledger/ledger_properties_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Utilise `ExUnitProperties` (`property "..." do check all ... end`) pour générer aléatoirement une liste de 10 à 30 commandes financières parmi :
   - `{:topup, client_index, amount}` (`amount` entre `100` et `50_000`)
   - `{:p2p, payer_index, payee_index, amount}`
   - `{:payout, merchant_index, amount}`
2. Exécute chaque commande séquentiellement sur une base isolée.
3. **Vérifie les 3 invariants absolus à la fin de chaque exécution :**
   - **Invariant 1 (Conservation de la masse monétaire) :** `SUM(all credits) - SUM(all debits) == 0`.
   - **Invariant 2 (Non-négativité des comptes en ligne) :** Aucun compte client ou marchand n'a un solde `< 0`.
   - **Invariant 3 (Équation comptable globale du pilote) :** `balance("float:#{code}") + balance("fees:#{code}") + SUM(clients) + SUM(merchants) == 0`.

## Hors périmètre
- Génération de fautes réseau aléatoires (traitée dans BE-53).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/ledger/ledger_properties_test.exs`
- 50 séquences aléatoires complètes s'exécutent et valident les 3 invariants à 100 %.
