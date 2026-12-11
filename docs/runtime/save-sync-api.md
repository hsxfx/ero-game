# Save sync API (v1)

Client: `runtime/scripts/save/sync_client.gd` (UI: `runtime/scripts/ui/sync_panel.gd`, 云同步). Server: [`server/`](../../server) (single user, also serves the web build). Plain HTTP is accepted for now; HTTPS and a domain come later. JSON everywhere.

## Auth and headers

- `Authorization: Bearer <token>`: the server's `SYNC_TOKEN` (personal use, one token). Missing or wrong: 401.
- `X-Device-Id: <stable device id>`: random per install, kept in `user://sync.cfg`; the server lists it per slot.
- Slot names match `[A-Za-z0-9_-]{1,64}`, otherwise 400. `GET /healthz` needs no token.

## Envelope

Exactly what `SaveManager` writes locally:

```json
{
  "envelope_format": 1,
  "header": {"slot": "slot1", "revision": 7, "saved_at": 1765440000, "pack_id": "placeholder-chapter",
             "pack_version": "0.1.0", "pc_name": "Rowan Vale", "pc_level": 2, "chapter": "Lantern-Leaf Tavern", "playtime_s": 1834},
  "data": { "...": "GameState.to_save()" },
  "checksum": "sha256 hex of the normalized data JSON"
}
```

## Endpoints

| Method | Path | Body | Responses |
| --- | --- | --- | --- |
| GET | `/v1/saves` | — | 200 `{"saves": [header + "device_id", ...]}`, newest first |
| GET | `/v1/saves/{slot}` | — | 200 envelope, byte-for-byte the body of the accepted PUT (so it still carries `base_revision`; clients drop it) · 404 |
| PUT | `/v1/saves/{slot}` | envelope + `"base_revision": N` | 200 `{"header": stored_header}` · 409 `{"error": "conflict", "header": server_header}` · 422 `{"error": ...}` · 413 over the size limit |
| DELETE | `/v1/saves/{slot}` | — | 204 |

Errors are `{"error": "<code>"}`. 422 codes: `checksum_mismatch`, `slot_mismatch` (header slot differs from the path), `invalid_revision`, `invalid_base_revision`, `unsupported_envelope_format`, `revision_regressed` (envelope revision below the stored one).

## Conflict rule (optimistic concurrency)

The server accepts a PUT only when `base_revision` equals its stored revision (or no save exists yet), then stores the envelope's `revision`. Otherwise it returns 409. Concurrent PUTs to one slot are serialized, so exactly one of several pushes from the same base wins. The client decides with `SyncClient.reconcile(local_header, server_header, last_synced_revision)`:

- only the local save moved: `push`
- only the server save moved: `pull`
- both moved: `conflict`, so ask the player which one to keep. Keeping the local save rebases it: its revision becomes `server revision + 1` and it is pushed with `base_revision` = server revision (`Game.force_push`). Keeping the cloud save is a pull.
- neither moved: `noop`

The server must verify `checksum` against `data` with the same normalization (JSON round-trip, sorted keys) and should treat `data` as opaque otherwise. "Same" means Godot 4.3's exact round trip, including its lossy number parser and float printing; `server/src/canon.mjs` ports both and is tested against fixtures produced by Godot (`runtime/tests/sync_fixtures.gd`).
