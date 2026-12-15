# Runtime (Godot 4)

The game client lives in [`runtime/`](../../runtime), a Godot 4.3+ project (GL Compatibility renderer, so desktop, mobile and web export from one project).

**Why `runtime/` and not the repo root:** the repo also hosts the Studio web app and shared packs. Keeping Godot in its own folder keeps `.godot/` caches, import files and export presets away from Studio tooling, and lets CI run each side independently. Shared contracts live at the repo root under `packs/`.

## Run

```bash
godot --path runtime                                   # play (editor or standalone binary)
godot --headless --path runtime --import               # first run / after adding class_name scripts
godot --headless --path runtime -s res://tests/run_tests.gd   # unit tests (exit code = failures)
godot --headless --path runtime -- --smoke-test        # scripted boot + playthrough, prints SMOKE OK
godot --headless --path runtime -s res://tests/layout_check.gd   # top bar at 1600..360 px, 0-3 companions
godot --headless --path runtime -s res://tests/touch_check.gd    # every screen in touch mode, portrait + landscape
godot --path runtime -- --touch                        # desktop run with touch-sized controls
godot --path runtime -- --pack=/abs/path/to/pack       # force a specific pack
```

Controls: on `flow: hub` packs, tap a destination (or press 1–9) on the chapter hub to enter a scene. There is no character walking. `flow: adv` packs skip the hub and play a linear script with crossfading backgrounds. Companions are set to Follow / Attack / Defend from the HUD or the combat panel. The title screen lists campaigns (`manifest.campaign`); 新游戏 boots the `role: main` pack. Unlabeled `--campaign-smoke` still starts the first chained hub pack (银枝) so the six-chapter carry check stays intact.

Touch and screen size: touch mode (touchscreen, mobile or mobile-web builds, or `--touch`) makes every tappable control at least 48 px tall and lets a finger drag scroll lists and long text; a drag that scrolls does not also press the button it started on. Held upright, the base resolution switches from 1280×720 to 720×1280. Below 900 px of width, panels drop their side margins and stack their columns (combat ranks above the log, wiki list above the entry), the top bar collapses its actions into 更多, and the hub of destinations scales to fit the screen. Dialogue portraits sit in a rounded gold frame with a soft edge; combat is two facing ranks (party left, foes right) so distance is visible without a grid.

## Pack discovery

First match wins (`PackLoader.candidate_paths`):

1. `--pack=<dir|.json|.zip>`
2. `user://packs/<id>/` folders and `user://packs/*.zip`
3. `res://packs/<id>/` bundled in the build (except the placeholder)
4. dev runs only: repo `packs/<id>/` folders with a `manifest.json` (e.g. `packs/ch01_elven_border_tavern` once its manifest lands)
5. `res://packs/placeholder` — the bundled placeholder chapter (Lantern-Leaf Tavern)

A pack is a `manifest.json` plus content files, or one JSON file, or a zip. Format: [`packs/schema/README.md`](../../packs/schema/README.md).

## Journal (故事书 / 对话)

`Journal` / the 日志 panel. 故事书 reconstructs what the PC already knows: done beats, open clues, and protagonist-POV character intros.

Intros prefer `characters[].storybook` (`stage` `meet` | `party` | `climax` | `wrap`, `text`, compiled `requires`), then `_studio/storybook.json` if the compiled field is missing, then optional `journal.portraits`. Highest matching stage wins. Packs without authored intros get a derived memory from party status, visible bond titles, and dialogue already heard — never bios or unseen nodes. 对话 is the SceneRunner log (spoken lines, replies, non-filler choices), saved and carried across chapters.

## Layout

| Path | What |
| --- | --- |
| `scripts/core/` | Rules engine, UI-free: `srd.gd`, `dice.gd`, `creature.gd`, `checks.gd`, `combat.gd`, `companion_ai.gd`, `effects.gd`, `morality.gd`, `moral_die.gd`, `class_system.gd`, `character_builder.gd`, `game_state.gd`, `journal.gd`, `rules_wiki.gd` |
| `scripts/pack/` | `pack_loader.gd`, `pack_validator.gd`, `content_pack.gd`, `art_resolver.gd`, `audio_resolver.gd` |
| `scripts/audio/audio_synth.gd`, `scripts/autoload/audio_bus.gd`, `audio/sfx/` | Procedural placeholder music; Kenney CC0 UI/combat SFX catalog; the `AudioBus` autoload mixer (Music / Ambience / SFX buses, cross-fades, settings) |
| `scripts/scene/scene_runner.gd` | Walks the node graph: dialogue, checks, moral die, intimate scenes, combat hand-off, rests, 幕间 rest gates |
| `scripts/scene/intermission.gd`, `scripts/ui/intermission_panel.gd` | 幕间 catalog + CG screen (rest/prep/shop/talk/erotic/skits). Feature-flagged; 银枝 hub unused |
| `scripts/save/` | `save_manager.gd` (local, checksummed, revisioned), `sync_client.gd` (HTTP sync with [`server/`](../../server), settings in `user://sync.cfg`) |
| `scripts/ui/`, `scripts/world/`, `scripts/main.gd` | Code-built UI and the exploration map |
| `data/classes.json` | Default class catalog (classes, good/evil skill tracks, creation starting kits); see [`class-system.md`](class-system.md) |
| `data/creation.json`, `scripts/core/character_builder.gd`, `scripts/ui/creation_panel.gd` | New-game character creation (origin, class, SRD point buy, name, portrait); see [`character-creation.md`](character-creation.md) |
| `data/srd/rules_wiki.json` | In-game rules reference (SRD 5.1 paraphrase, CC-BY-4.0) + house rules |
| `packs/placeholder/` | Bundled placeholder chapter |
| `tests/` | Headless unit tests, plus `layout_check.gd` / `touch_check.gd` UI checks |

## Rules coverage (SRD 5.1)

Ability checks and skills with proficiency/expertise, advantage/disadvantage stacking, saving throws, contests, group checks, passive scores, typical DCs.

Combat: initiative; action, bonus action and one reaction per round; attack rolls (natural 1/20); critical hits (doubled dice; auto-crit on paralyzed/unconscious targets in melee); Multiattack and Extra Attack; damage resistance, vulnerability and immunity; Dodge, Disengage, Help, Shove, Withdraw; the Protection reaction; potions; dropping to 0 HP, massive damage, death saving throws; XP and levelling.

Pack `combat: "lite"` (暗红王座) keeps d20+mod vs AC, HP, one action per turn (攻击 / 技能 / 物品 / 防御), initiative, the round log, companions auto-acting from `combat_role`, yield/injury and PC-death = game over. It drops engagement / opportunity attacks / Disengage, bonus and reaction economy, legendary / lair / boss phases, terrain tiles, and player-issued companion orders. 银枝 packs stay `"full"` (the default). Prep (who fights, potions, buffs) is `GameState.set_fight_party` / `apply_prep_buff` for 幕间 战备; lite does not invent roaming fights.

Conditions follow the SRD (blinded, frightened, grappled, incapacitated, invisible, paralyzed, petrified, poisoned, prone, restrained, stunned, unconscious): they change attack advantage, saving throws (auto-fail STR/DEX, disadvantage on DEX while restrained), whether a creature can act, and movement (prone creatures stand at the start of their turn for half movement; grappled/restrained creatures can't withdraw). Conditions can repeat a save at the end of each turn or last a number of rounds. Attacks can inflict conditions on hit (e.g. the wolf's knock-prone bite). Condition immunities are honoured.

Spells: SRD spells live in `data/srd/spells.json` (Sacred Flame, Fire Bolt, Ray of Frost, Magic Missile, Guiding Bolt, Burning Hands, Cure Wounds, Healing Word, Bless, Shield of Faith, Hold Person). A character lists `spells` and `spellcasting_ability`; each spell becomes a feature. Leveled spells spend the lowest free slot or a chosen higher slot (upcasting adds dice, darts or targets); cantrips scale at levels 5/11/17. Concentration ends on a new concentration spell, when the caster drops, or on a failed CON save (DC 10 or half the damage).

Positioning is gridless. A melee attack *engages* attacker and target; moving away (Withdraw, or switching to a melee target you aren't engaged with) provokes opportunity attacks from everyone you leave unless you took Disengage; ranged attacks while engaged have disadvantage.

Companions play a combat role (tank / damage / control / support / healer) inside their mode: healers keep slots for healing, damage and control companions spend slots once they have two or more, and everyone uses healing potions on downed allies, respects concentration, takes opportunity attacks and prefers surrender or yielding over a suicidal last stand. See [`rules-house.md`](rules-house.md#combat-roles).

Encounters can declare boss fights (phases with zh-CN barks, legendary and lair actions) and terrain (fire, deep water, cover); hostile casters heal, buff and aim control spells by threat and save odds. See [`rules-house.md`](rules-house.md#boss-fights-and-terrain).

House rules (charm, stamina, intimate scenes, morality, reputation, moral die, companion modes, defeat handling) are documented in [`rules-house.md`](rules-house.md) and labelled as house rules in the in-game wiki.

## Exports

`runtime/export_presets.cfg` has **Web** (no threads, so it runs on plain static hosting), **Linux**, **Windows** (single-file binaries with embedded pck) and **Android** (arm64 APK, no Gradle build). Exports include `*.json` so packs and SRD data ship inside the pck.

```bash
runtime/tools/sync_packs.sh            # copy packs/<id>/ (with manifest.json) into runtime/packs/ for bundling
godot --headless --path runtime --import
(cd runtime && tools/export_web.sh ../build/web)   # web: base pck + per-chapter respacks/
godot --headless --path runtime --export-release "Linux" ../build/linux/ero-game.x86_64
godot --headless --path runtime --export-release "Windows" ../build/windows/ero-game.exe
godot --headless --path runtime --export-debug "Android" ../build/android/ero-game-debug.apk
```

You need Godot 4.3 export templates. Android also needs the Android SDK path and a JDK 17+ in editor settings, plus a keystore via `GODOT_ANDROID_KEYSTORE_DEBUG_PATH/USER/PASSWORD` (CI generates a throwaway debug keystore). The CI `export` job builds all four after the tests pass and checks each one: the Linux binary and the web build (headless Chrome, `tools/runtime-check/web_smoke.mjs`) run the `--smoke-test` playthrough, the Windows exe must be a PE64 with the pck embedded, and the APK must be signed, arm64 and `com.hsxfx.erogame`. Builds are uploaded per platform: `ero-game-web`, `ero-game-linux-x86_64`, `ero-game-windows-x86_64`, `ero-game-android-debug-apk`. The Linux binary also plays the full campaign (`--campaign-smoke`) from the bundled packs. Release signing for Android is not set up yet.

**Releases.** After each green `runtime` run on main, `.github/workflows/release.yml` republishes the rolling **`main-latest`** pre-release (Releases page) with `ero-game-web.zip`, `ero-game-linux-x86_64.zip`, `ero-game-windows-x86_64.zip`, `ero-game-android-debug.apk` and `SHA256SUMS.txt`, and keeps the same files as the 90-day artifact `ero-game-release-<commit>`. Run it by hand from the Actions tab (`workflow_dispatch`) to republish the latest green main build.

## Campaign (chained chapters)

`manifest.flow` is `adv` (linear ADV runner) or `hub` (destination list; default). ADV packs must chain `next` until a wrap node; empty next is a dead end, not a return to the hub. `rest_gate: true` injects optional 进入幕间; leave uses `SceneRunner.leave_intermission()` into the 幕间 catalog UI.

A pack continues another through `start.carry` in its manifest: `from_pack`, the `flags` to keep and the `characters` whose progress moves on. When a chapter ends and a continuing pack is installed (next to the current pack, in `user://packs` or bundled), 本章完成 offers 进入：<next chapter> (several if side stories also continue it; the main line sorts first). The new chapter starts from the previous end state (`GameState.carry_from`): listed flags, party, levels, HP, classes and learned class skills of carried characters, gold, XP, inventory, relationships, alignment, reputation, journal, dialogue log, deeds and playtime, and it sets `<previous chapter>_imported` so the recap is skipped. A continued pack inherits the item definitions of the packs it continues, so carried items keep their names and effects. Loading a save from another installed chapter switches to that pack.

`godot --headless --path runtime -- --campaign-smoke --pack=../packs/ch01_elven_border_tavern` plays every chained chapter from there with the smoke-test policy. At each boundary it checks that a save/load round trip restores the state exactly and that the next chapter starts with the carried values, then prints `CAMPAIGN OK` or one `CARRY PROBLEM` line per mismatch. CI runs it from every first chapter.

## Saves and sync

Local saves are in `user://saves/<slot>.json` with a SHA-256 checksum and a revision counter. Players get six manual slots (`slot1`–`slot6`) through 存档 / 读档 in the top bar; overwriting or deleting a slot takes a second tap to confirm. Two automatic slots sit beside them: `autosave` is written after each scene, and `autosave_risk` (危险前自动存档) holds the state from the start of the current scene and is written as soon as the player reaches a risky beat: a skill check, a moral choice, a fight, or a choice that carries a check (`SceneRunner.is_risky`). On the game-over screen, 重试这一幕 loads it. On the title screen, 继续 loads the most recent player-visible save and 读取存档 lists them all.

云同步 (title screen, or 同步 in the top bar) uploads and downloads slots through the single-user server in [`server/`](../../server), which also hosts the web build; contract: [`save-sync-api.md`](save-sync-api.md). Server address and token stay in `user://sync.cfg` on the device. The web build defaults to the page's own origin.

## Fonts

Every build embeds `runtime/fonts/ui_font.tres`: a Noto Sans SC subset (GB2312 plus every character the runtime and packs use) with Noto Sans Symbols fallbacks. Web exports cannot fall back to system fonts, so without it zh-CN text renders as boxes. CI runs `tools/runtime-check/font_coverage.py`; when it reports a missing character, rebuild with `tools/fonts/build_cjk_subset.py`.

## Art

Game data references art slot ids (`lyria.portrait.smile`), resolved through `art/art_slots.json` per [`docs/art-slots.md`](../art-slots.md). A bare id means the default variant; missing art falls back to the default variant, then a crop of the subject's `full` image, then a color-block placeholder.

## Audio

Packs declare `audio/audio_slots.json` (`scene_bgm`, `combat_bgm`, `ui_sfx`, `intimate_ambience` slots plus hooks for title, chapter map, node, background, combat, intimate and UI events), per [`docs/audio-slots.md`](../audio-slots.md) (zh-CN). Slots without a file play a deterministic procedural placeholder, so every hook is audible before final music exists. Chained packs inherit audio like art. UI and combat cues (click, dialogue advance, 幕间, shop, hit/miss, scene transition, victory/defeat) play from `runtime/audio/sfx/` (Kenney CC0; `runtime/audio/LICENSE.md`) unless a pack selected a file for that event. The `AudioBus` autoload cross-fades music, ducks it under intimate ambience and plays SFX; headless runs record cues without mixing. The 音频 section of 设置 (title screen or top bar) sets 音乐 / 音效 volume and 静音, saved in `user://audio_settings.cfg`. Preview placeholders as WAV with `godot --headless --path runtime -s res://tools/render_audio.gd -- --pack=../packs/<id> --out=/tmp/audio`.

## Loading and build size

- Bundled pack art is imported as lossy WebP capped at 2048 px: quality 0.75 for pack photos (`tools/sync_packs.sh` writes their import settings), 0.8 elsewhere (`[importer_defaults]` in `project.godot`). PNG UI art (frames, icons, rings) stays lossless.
- **Web chapter packs.** `tools/export_web.sh <out>` builds the web export with each content pack's art and audio moved out of `index.pck` into `respacks/<pack>.<hash>.pck` (`tools/respack.py` trims Godot's `--export-pack` output to that pack's media; the hash changes only when the media does). The base `index.pck` keeps the engine data, scripts, fonts and every pack's JSON, plus the index `res://respacks.json`. At run time the `ResPacks` autoload (`scripts/pack/res_packs.gd`) downloads a pack's media, and its parents', when that pack boots: the title waits behind a progress overlay on the first visit. It then fetches the chapters that continue it in the background and mounts each with `ProjectSettings.load_resource_pack`. Desktop and Android presets still bundle everything; without the index every pack counts as ready. CI fails the web export when the base `index.pck` exceeds 20 MiB or any chapter pack exceeds 24 MiB. A plain `--export-release "Web"` still works, but bundles all media.
- Resolvers check for media with `ArtResolver.media_exists` (`FileAccess` or `ResourceLoader`). Exports carry only the imported copy of an image, and a plain `FileAccess.file_exists` misses it there.
- The sync server sends the web build brotli- or gzip-compressed (wasm ~34 MB → ~6.5 MB) with ETag revalidation, so a phone's first load is ~26 MB and later loads are mostly `304`s.
- `ArtResolver.texture` keeps the 24 most recently used textures; crop fallbacks are `AtlasTexture` regions instead of copied images. `prefetch()` starts loading upcoming scene backgrounds and speaker portraits (from the title screen, on entering a chapter, and on every dialogue node) on worker threads, or one per frame on the no-thread web build.
- Boot prints `startup: title after N ms`.
