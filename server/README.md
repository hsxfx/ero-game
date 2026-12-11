# ero-game sync server

Single-user save sync for the Godot runtime, plus static hosting for the web build. Node 22,
no dependencies. API contract: [`docs/runtime/save-sync-api.md`](../docs/runtime/save-sync-api.md).

- `GET /` and other paths: the exported web build (`WEB_ROOT`), so the browser game and its
  saves share one origin. The game's sync panel defaults to that origin.
- `/v1/saves...`: save sync behind `Authorization: Bearer <SYNC_TOKEN>`.
- `GET /healthz`: liveness, no token.

Plain HTTP only for now. Anyone who can see the traffic can read the token, so run it on a
network you trust (home LAN, Tailscale, WireGuard) until it sits behind an HTTPS reverse proxy.

## Run with Docker Compose

```bash
cd server
echo "SYNC_TOKEN=$(openssl rand -hex 24)" > .env      # keep this; enter it in the game's 云同步 panel
# Put a web export in ../build/web (the `web/` folder of CI artifact "ero-game-builds", or export locally; see docs/runtime/README.md)
docker compose up -d --build
```

Open `http://<host>:8787/` for the browser build. Desktop and Android builds: open 云同步 on the
title screen or in the top bar, enter `http://<host>:8787` and the token, then 保存并连接.

Saves live in the `saves` volume, one JSON file per slot. `WEB_BUILD=/path/to/web` overrides the
web build mount and `SYNC_PORT` the host port.

## Run without Docker

```bash
cd server
SYNC_TOKEN=... WEB_ROOT=../build/web DATA_DIR=./data node src/main.mjs
```

| Variable | Default | |
| --- | --- | --- |
| `SYNC_TOKEN` / `SYNC_TOKEN_FILE` | (required, 16+ chars) | bearer token |
| `PORT`, `HOST` | `8787`, `0.0.0.0` | listen address |
| `DATA_DIR` | `./data` | save files |
| `WEB_ROOT` | (off) | web export to serve |
| `CORS_ORIGIN` | (off) | only needed if the web build is hosted on another origin |
| `MAX_BODY_BYTES` | 16 MiB | largest accepted save |

## Tests

```bash
cd server && npm test          # checksum parity with Godot fixtures, HTTP API, static hosting
```

`test/fixtures/godot.json` comes from real Godot saves and float formatting, regenerated with
`godot --headless --path runtime -s res://tests/sync_fixtures.gd`. CI also runs
`runtime/tests/sync_e2e.gd` against a live server for every pack.

## Checksum

The server verifies each pushed envelope's `checksum` exactly as `SaveManager.checksum` computes
it in Godot. Godot normalizes `data` through its own JSON round trip: numbers go through
Godot's `strtod` (18 significant digits at most, leading zeros included) and back out through
`printf("%.Nf")` with Godot's digit rule. `src/canon.mjs` ports both. The stored envelope is the
exact request body, so a pull returns the same bytes the pushing device produced.
