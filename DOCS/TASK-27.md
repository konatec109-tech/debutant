# BE-27 — Renouvellement de Certificat et Isolation des Instantanés Financiers

## Contexte & Objectif Système
Un certificat signé est un instantané figé du solde au moment `T`. Si un client reçoit un rechargement de `5_000` FCFA après avoir généré un certificat à `12_500` FCFA, l'ancien certificat déjà émis reste valide à `12_500` FCFA jusqu'à son expiration, tandis que le renouvellement suivant émet un certificat neuf à `17_500` FCFA et embarque tout changement de `display_name`.

## Fichiers concernés
- `test/kpay/payments/certificate_renewal_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
Écris une suite de tests d'intégration couvrant le cycle de vie complet du renouvellement de certificat :
1. **Immutabilité de l'instantané précédent :** Émet un certificat A à `12_500` FCFA. Crédite ensuite un topup de `5_000` FCFA sur le compte. Vérifie que le payload décodé du certificat A indique toujours `spendable == 12_500` et reste mathématiquement valide (`verify == true`), tandis qu'un nouvel appel à `Certificates.issue(device)` produit un certificat B avec `spendable == 17_500` et `issued_at_B >= issued_at_A`.
2. **Propagation de `update_profile` :** Modifie le `display_name` du marchand via `Account.update_profile` (`"Chez Fatou"` → `"Supermarché Fatou"`). Vérifie qu'aucune révocation n'a eu lieu et que le certificat renouvelé porte bien `"Supermarché Fatou"`.
3. **Persistance des dates sur `Device` :** Vérifie après renouvellement que `Repo.get!(Device, device.id)` a bien `last_cert_issued_at == cert_B.issued_at` et `last_cert_expires_at == cert_B.expires_at`.

## Hors périmètre
- Endpoint HTTP `POST /devices/:id/certificate` (traité dans le Bloc 8).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/payments/certificate_renewal_test.exs`
- Les 3 scénarios d'intégration passent au vert.
