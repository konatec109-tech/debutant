# BE-55 — Spécification du Protocole Binaire Canonique (`SPEC CORE-1` v2)

## Contexte & Objectif Système
Jusqu'ici, `Kpay.Crypto.Native` encodait les champs de certificat en JSON trié. Pour préparer la migration vers un moteur système bas niveau en **Rust** (et réduire la taille des paquets échangés par Bluetooth Low Energy sur des téléphones à faible mémoire), cette tâche définit un encodage binaire déterministe pur (sans JSON) à longueur fixe et préfixes de longueur (`TLV` / big-endian) directement manipulable en mémoire.

## Fichiers concernés
- `lib/kpay/crypto/wire_codec.ex` (créer — Encodeur/Décodeur binaire pur Elixir via pattern matching de binaires)
- `test/kpay/crypto/wire_codec_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### Format binaire exact d'un certificat (`<<...>>`)
Utilise le pattern matching binaire natif d'Elixir (`<<...>>`) :

| Champ | Taille | Encodage Binaire |
| :--- | :--- | :--- |
| `magic` | 4 octets | `"KPAY"` (`0x4B, 0x50, 0x41, 0x59`) |
| `version` | 1 octet | `<<2::8>>` |
| `device_id` | 16 octets | UUID brut (128 bits, décodé via `Ecto.UUID.dump!/1`) |
| `device_public_key` | 32 octets | Clé publique Ed25519 brute (256 bits) |
| `account_id` | 16 octets | UUID brut (128 bits) |
| `role` | 1 octet | `1` = `:client`, `2` = `:merchant` |
| `spendable` | 8 octets | Entier non signé 64 bits Big-Endian (`<<spendable::unsigned-big-64>>`) |
| `issued_at` | 8 octets | Timestamp Unix en secondes (`<<unix_issued::unsigned-big-64>>`) |
| `expires_at` | 8 octets | Timestamp Unix en secondes (`<<unix_expires::unsigned-big-64>>`) |
| `pilot_code_len` | 1 octet | Longueur en octets de `pilot_code` (`<<len::8>>`) |
| `pilot_code` | `N` octets | Chaîne UTF-8 brute |
| `display_name_len` | 1 octet | Longueur en octets de `display_name` (`<<len::8>>`) |
| `display_name` | `M` octets | Chaîne UTF-8 brute |

- **Taille totale :** Environ **110 à 140 octets** (contre > 350 octets en JSON), idéal pour une trame Bluetooth BLE !

## Hors périmètre
- Compression Gzip/Zstd.

## C'est fini quand (test)
Commande de validation :
`mix test test/kpay/crypto/wire_codec_test.exs`

Cas obligatoires :
- `roundtrip_encode_decode_preserves_all_fields` : `decode!(encode!(fields)) == fields`.
- `rejects_corrupted_magic_bytes_or_truncated_binary` : modifier le premier octet ou tronquer 1 octet à la fin → `{:error, :invalid_wire_format}`.
