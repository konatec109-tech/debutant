# BE-40 — Endpoint Public de Liste de Révocation (`GET /api/v1/crl`) et Cache HTTP

## Contexte & Objectif Système
Les applications mobiles téléchargent la liste noire globale (`CRL`) avant d'accepter des paiements hors ligne. Cet endpoint est **public (sans authentification)**, identique pour tous les pilotes, et inclut l'en-tête HTTP `Cache-Control: public, max-age=300` pour permettre la mise en cache par les CDN et clients HTTP.

## Fichiers concernés
- `lib/kpay_web/controllers/crl_controller.ex` (créer)
- `lib/kpay_web/controllers/crl_json.ex` (créer)
- `lib/kpay_web/router.ex` (modifier)
- `test/kpay_web/controllers/crl_controller_test.exs` (créer)

## Ce que tu dois faire & Comment le faire
1. Déclare `get "/crl", CrlController, :show` dans le scope `:api_public` (sans plug `Authenticate`).
2. Dans `CrlController.show/2` :
   - Appelle `crl = Kpay.Payments.Crl.current()`.
   - Ajoute l'en-tête HTTP : `put_resp_header(conn, "cache-control", "public, max-age=300")`.
   - Renvoie `200 OK` avec `%{version: crl.version, issued_at: crl.issued_at, revoked_public_keys: crl.revoked_public_keys, signature_b64: crl.signature_b64}`.

## Hors périmètre
- Pagination de la CRL (la liste contient des clés hex de 64 octets ; jusqu'à 10 000 clés, le payload reste < 700 Ko et se transfère en une seule requête).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay_web/controllers/crl_controller_test.exs`

Cas obligatoires :
- `crl_public_no_auth_and_cache_header` : appel sans `Authorization` → `200`, header `cache-control == "public, max-age=300"`.
- `revoked_device_appears_in_get_crl_with_valid_signature` : révoquer un appareil → `GET /crl` contient sa clé, `version` incrémentée de 1, et `Kpay.Crypto.verify/3` valide la `signature_b64`.
- `crl_is_global_across_all_pilots` : révoquer un appareil dans le pilote A et un dans le pilote B → un seul `GET /crl` contient les 2 clés triées lexicographiquement.
