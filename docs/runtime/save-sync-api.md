# Save sync API (sketch v1)

Client: `runtime/scripts/save/sync_client.gd`. Plain HTTP is accepted for now; HTTPS and a domain come later. JSON everywhere.

## Auth and headers

- `Authorization: Bearer <token>` (issued out of band for now; personal use)
- `X-Device-Id: <stable device id>`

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
| GET | `/v1/saves` | — | 200 `{"saves": [header, ...]}` |
| GET | `/v1/saves/{slot}` | — | 200 envelope · 404 |
| PUT | `/v1/saves/{slot}` | envelope + `"base_revision": N` | 200 `{"header": stored_header}` · 409 `{"header": server_header}` on conflict · 422 checksum mismatch |
| DELETE | `/v1/saves/{slot}` | — | 204 |

## Conflict rule (optimistic concurrency)

The server accepts a PUT only when `base_revision` equals its stored revision (or no save exists yet), then stores the envelope's `revision`. Otherwise it returns 409. The client decides with `SyncClient.reconcile(local_header, server_header, last_synced_revision)`:

- only the local save moved: `push`
- only the server save moved: `pull`
- both moved: `conflict`, so ask the player which one to keep
- neither moved: `noop`

The server must verify `checksum` against `data` with the same normalization (JSON round-trip, sorted keys) and should treat `data` as opaque otherwise.
