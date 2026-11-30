# BE-53 — Suite de Tests Adversariaux & Simulation de Fraude Hors Ligne

## Contexte & Objectif Système
Un ingénieur système valide son architecture en essayant activement de la pirater. Cette suite regroupe des scénarios d'attaque réalistes contre le protocole hors ligne Bluetooth et l'API d'administration pour prouver qu'aucune faille logique n'existe.

## Fichiers concernés
- `test/kpay/security/adversarial_suite_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
Implémente et fais passer ces **6 scénarios d'attaque** :
1. **Attaque par rejeu inter-pilotes :** Prendre un paquet de transaction hors ligne valide signé dans le pilote A et tenter de le soumettre via un appareil du pilote B → rejeté.
2. **Attaque par falsification de montant dans le certificat :** Modifier `spendable` dans le JSON Base64 du certificat de `1_000` à `1_000_000` sans posséder la clé privée serveur → rejeté (`:invalid_cert_signature`).
3. **Attaque par élévation de privilèges :** Un client envoie un `PATCH /api/v1/profile` avec `{"role": "admin", "admin_role": "superadmin", "status": "active"}` → champs ignorés, le rôle reste `:client`.
4. **Attaque par collusion Admin (4 yeux) :** Un admin Finance crée un second compte ou tente de valider son propre payout préparé en manipulant les paramètres HTTP → `403 forbidden`.
5. **Attaque par dépassement d'entier (*Integer Overflow*) :** Tenter un topup ou un transfert avec `amount: 9_999_999_999_999_999` → rejeté proprement par validation (`max_balance` ou `amount_out_of_range`) sans crash SQL `bigint out of range`.
6. **Attaque par injection de séparateur dans `display_name` :** Tenter d'enregistrer un nom contenant des octets nuls `\0`, des retours chariot `\r\n` ou `|` → rejeté (`validation_failed`).

## Hors périmètre
- Tests d'intrusion réseau (scans de ports, TLS).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/security/adversarial_suite_test.exs`
- Les 6 scénarios d'attaque sont bloqués proprement sans erreur `500`.
