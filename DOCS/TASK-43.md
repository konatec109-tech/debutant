# BE-43 — Journal d'Audit Immuable (`Kpay.Audit.Event`, table `audit_events`)

## Contexte & Objectif Système
Dans un système financier réglementé, toute action sensible effectuée par un opérateur humain ou par un processus automatique (gel de compte, révocation d'appareil, modification des règles d'un pilote, préparation/paiement d'un reversement, confirmation d'un topup) doit laisser une trace horodatée infalsifiable. La table `audit_events` est strictement **append-only** (aucune mise à jour ni suppression possible).

## Fichiers concernés
- `lib/kpay/audit.ex` (créer — Domaine Ash)
- `lib/kpay/audit/event.ex` (créer — Ressource Ash)
- `config/config.exs` (ajouter `Kpay.Audit` dans `ash_domains`)
- `priv/repo/migrations/*_create_audit_events.exs` (générer via `mix ash.codegen`)
- `test/kpay/audit/event_test.exs` (créer)

## Ce que tu dois faire & Comment le faire

### 1. Schéma de la table `audit_events`

| Attribut / Relation | Type Ash | Contraintes & Règles |
| :--- | :--- | :--- |
| `id` | `uuid_primary_key` | clé primaire |
| `pilot_id` | `:uuid` | nullable (nul uniquement pour les événements globaux comme la création d'un pilote par superadmin) |
| `actor_id` | `:uuid` | nullable (nul si déclenché par un worker système Oban) |
| `actor_role` | `:string` | requis (ex: `"admin:finance"`, `"system:oban"`, `"client"`) |
| `action` | `:string` | requis (ex: `"device.revoked"`, `"payout.marked_paid"`, `"account.frozen"`) |
| `target_type` | `:string` | requis (ex: `"device"`, `"payout"`, `"account"`, `"pilot"`) |
| `target_id` | `:uuid` | requis, indexé |
| `payload` | `:map` | `default: %{}` (diff avant/après, motif, référence Wave) |
| `inserted_at` | `utc_datetime_usec` | `create_timestamp :inserted_at` |

### 2. Immutabilité au niveau PostgreSQL (Comment faire)
- Déclare uniquement `defaults [:read]` et `create :record` dans `actions` d'Ash.
- Ajoute un trigger SQL dans la migration PostgreSQL interdisant `UPDATE` et `DELETE` sur `audit_events` même en SQL brut :
  ```elixir
  execute """
  CREATE OR REPLACE FUNCTION forbid_audit_mutation() RETURNS trigger AS \[ BEGIN RAISE EXCEPTION 'audit_events table is strictly append-only'; END; \] LANGUAGE plpgsql;
  """,
  "DROP FUNCTION IF EXISTS forbid_audit_mutation()"

  execute """
  CREATE TRIGGER audit_events_immutable
  BEFORE UPDATE OR DELETE ON audit_events
  FOR EACH ROW EXECUTE FUNCTION forbid_audit_mutation();
  """,
  "DROP TRIGGER IF EXISTS audit_events_immutable ON audit_events"
  ```

## Hors périmètre
- Signature chaînée par arbre de Merkle des logs d'audit.

## C'est fini quand (test)
Commande de validation :
`mix ash.codegen create_audit_events && MIX_ENV=test mix ecto.migrate && mix test test/kpay/audit/event_test.exs`

Cas obligatoires :
- `records_audit_event_ok` : enregistrement d'un événement avec `actor_id`, `action`, `target_id` et `payload`.
- `forbids_update_or_delete_even_in_raw_sql` : tenter `Repo.delete_all(Event)` ou `UPDATE audit_events ...` lève une exception PostgreSQL (`audit_events table is strictly append-only`).
