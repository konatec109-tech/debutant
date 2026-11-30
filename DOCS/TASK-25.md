# BE-25 — Contrat Cryptographique (`Kpay.Crypto`) et Implémentation Native Ed25519 (`:crypto`)

## Contexte & Objectif Système
Pour permettre à deux téléphones de s'échanger de l'argent hors ligne en Bluetooth sans connexion Internet, le serveur doit signer des certificats numériques infalsifiables. Plaçons toute la cryptographie derrière un `@behaviour Kpay.Crypto` strictement isolé, implémenté directement au-dessus du module natif `:crypto` d'Erlang/OTP (OpenSSL C) afin de comprendre la génération de paires de clés Ed25519, la sérialisation canonique et les signatures brutes de 64 octets.

## Fichiers concernés
- `lib/kpay/crypto.ex` (créer — Façade et `@behaviour`)
- `lib/kpay/crypto/native.ex` (créer — Implémentation réelle Ed25519 via `:crypto`)
- `config/config.exs` (configurer `config :kpay, :crypto_impl, Kpay.Crypto.Native`)
- `test/kpay/crypto_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Contrat `@behaviour Kpay.Crypto` (`lib/kpay/crypto.ex`)
Définis les 4 callbacks suivants :
```elixir
@callback server_public_key() :: binary()
@callback sign_cert(fields_map :: map()) :: {:ok, %{payload: binary(), signature: binary()}} | {:error, term()}
@callback sign_crl(crl_fields :: map()) :: {:ok, %{signature: binary()}} | {:error, term()}
@callback verify(data :: binary(), signature :: binary(), public_key :: binary()) :: boolean()
```
- **Règle d'architecture :** Aucun appel direct à `:crypto` (pour Ed25519) ni aucun encodage d'octets (`Jason.encode!`) ne doit exister hors de `lib/kpay/crypto*`.

### 2. Implémentation Ed25519 via `:crypto` d'Erlang (`lib/kpay/crypto/native.ex`) — Comment faire
1. **Dérivation de la paire de clés Ed25519 à partir de la seed de 32 octets :**
   - Lis la graine binaire de 32 octets depuis `Application.fetch_env!(:kpay, :server_signing_seed)`.
   - Appelle la primitive native OpenSSL d'Erlang :
     `{pub_key, priv_key} = :crypto.generate_key(:eddsa, :ed25519, seed)`
   - `pub_key` fait exactement **32 octets**, `priv_key` fait 32 octets.
2. **Sérialisation canonique (déterministe) :**
   - Écris une fonction privée `canonical_encode!(map)` qui trie récursivement les clés par ordre lexicographique (`Enum.sort() |> Map.new()`) et encode en JSON compact (`Jason.encode!()`). Ainsi, deux maps identiques produisent toujours exactement la même suite d'octets UTF-8.
3. **Signature Ed25519 (`sign_cert/1` et `sign_crl/1`) :**
   - Encode `fields_map` en `payload = canonical_encode!(fields_map)`.
   - Signe les octets bruts avec `:crypto.sign(:eddsa, :none, payload, [priv_key, :ed25519])` (retourne une signature binaire de **64 octets**).
   - `sign_cert/1` retourne `{:ok, %{payload: payload, signature: signature}}`.
   - `sign_crl/1` retourne `{:ok, %{signature: signature}}`.
4. **Vérification (`verify/3`) :**
   - Garde : `when is_binary(data) and byte_size(signature) == 64 and byte_size(public_key) == 32`.
   - Appelle `:crypto.verify(:eddsa, :none, data, signature, [public_key, :ed25519])` (retourne `true` ou `false`, jamais d'exception).
   - Ajoute une clause de repli `def verify(_, _, _), do: false` pour rejeter proprement les clés ou signatures mal taillées.

## Hors périmètre
- Pont NIF Rust externe (sera branché plus tard en remplaçant simplement `:crypto_impl`).

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/crypto_test.exs && mix precommit`

Cas obligatoires :
- `server_public_key_is_32_bytes_and_deterministic` : deux appels retournent exactement les mêmes 32 octets dérivés de `:server_signing_seed`.
- `sign_cert_and_verify_ed25519_ok` : `sign_cert(%{a: 1, b: 2})` et `sign_cert(%{b: 2, a: 1})` produisent exactement le même `payload` et la même `signature` de 64 octets ; `verify(payload, signature, pub)` retourne `true`.
- `rejects_corrupted_payload_signature_or_wrong_key` : modifier 1 seul bit du `payload`, 1 octet de la `signature`, ou passer une autre clé publique de 32 octets → `verify` retourne `false`.
