# Runtime (Godot 4)

The game client lives in [`runtime/`](../../runtime), a Godot 4.3+ project (GL Compatibility renderer, so desktop, mobile and web export from one project).

**Why `runtime/` and not the repo root:** the repo also hosts the Studio web app and shared packs. Keeping Godot in its own folder keeps `.godot/` caches, import files and export presets away from Studio tooling, and lets CI run each side independently. Shared contracts live at the repo root under `packs/`.

## Run

```bash
godot --path runtime                                   # play (editor or standalone binary)
godot --headless --path runtime --import               # first run / after adding class_name scripts
godot --headless --path runtime -s res://tests/run_tests.gd   # unit tests (exit code = failures)
godot --headless --path runtime -- --smoke-test        # scripted boot + playthrough, prints SMOKE OK
godot --path runtime -- --pack=/abs/path/to/pack       # force a specific pack
```

Controls: WASD/arrows or tap to move, E/Space or tap again to interact. You control only the PC; companions are set to Follow / Attack / Defend from the HUD or the combat panel.

## Pack discovery

First match wins (`PackLoader.candidate_paths`):

1. `--pack=<dir|.json|.zip>`
2. `user://packs/<id>/` folders and `user://packs/*.zip`
3. `res://packs/<id>/` bundled in the build (except the placeholder)
4. dev runs only: repo `packs/<id>/` folders with a `manifest.json` (e.g. `packs/ch01_elven_border_tavern` once its manifest lands)
5. `res://packs/placeholder` — the bundled placeholder chapter (Lantern-Leaf Tavern)

A pack is a `manifest.json` plus content files, or one JSON file, or a zip. Format: [`packs/schema/README.md`](../../packs/schema/README.md).

## Layout

| Path | What |
| --- | --- |
| `scripts/core/` | Rules engine, UI-free: `srd.gd`, `dice.gd`, `creature.gd`, `checks.gd`, `combat.gd`, `companion_ai.gd`, `effects.gd`, `morality.gd`, `moral_die.gd`, `game_state.gd`, `rules_wiki.gd` |
| `scripts/pack/` | `pack_loader.gd`, `pack_validator.gd`, `content_pack.gd`, `art_resolver.gd` |
| `scripts/scene/scene_runner.gd` | Walks the node graph: dialogue, checks, moral die, intimate scenes, combat hand-off, rests |
| `scripts/save/` | `save_manager.gd` (local, checksummed, revisioned), `sync_client.gd` (HTTP sketch) |
| `scripts/ui/`, `scripts/world/`, `scripts/main.gd` | Code-built UI and the exploration map |
| `data/srd/rules_wiki.json` | In-game rules reference (SRD 5.1 paraphrase, CC-BY-4.0) + house rules |
| `packs/placeholder/` | Bundled placeholder chapter |
| `tests/` | Headless unit tests |

## Rules coverage (SRD 5.1)

Ability checks and skills with proficiency/expertise, advantage/disadvantage stacking, saving throws (including auto-fail while unconscious), contests, group checks, passive scores, typical DCs. Combat: initiative, action + bonus action economy, attack rolls (natural 1/20), critical hits (doubled dice, auto-crit on helpless targets in melee), Dodge, the Protection reaction, spell save DCs, healing, potions, dropping to 0 HP, instant death from massive damage, death saving throws. XP and levelling.

House rules (charm, stamina, intimate scenes, morality, reputation, moral die, companion modes, defeat handling) are documented in [`rules-house.md`](rules-house.md) and labelled as house rules in the in-game wiki.

## Saves and sync

Local saves are in `user://saves/<slot>.json` with a SHA-256 checksum and a revision counter. The HTTP sync contract for the future server: [`save-sync-api.md`](save-sync-api.md).

## Art

Game data references art slot ids (`lyria.portrait.smile`), resolved through `art/art_slots.json` per [`docs/art-slots.md`](../art-slots.md). A bare id means the default variant; missing art falls back to the default variant, then a crop of the subject's `full` image, then a color-block placeholder.
