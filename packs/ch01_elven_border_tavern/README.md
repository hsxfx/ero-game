# Chapter 1 — 银枝酒馆 (The Silverbough Tavern)

Adult (18+) chapter pack. A human-looking PC (human, or human with a hidden tiefling bloodline) arrives at Thornveil, an elven border town, makes a debut in the Silverbough tavern, takes the stolen-lantern-stone hook with the loyal retainer Wren, recruits Lyria or the morally grey Brom, meets Aldina (hero route) or Nyx (villain route), and fights the cellar tutorial battle. Side quests: Oswin's ledger, the refugees, and Maelis. Only PC death ends the game: a lost fight or major check leads to a soft failure (capture, a chase, a lost reputation or a delayed goal) and the story goes on. The moral die is the pivot between the **hero** route and the **villain** route; both have their own intimate scenes, endings and reputation fallout. Every intimate scene is between consenting adults (`consent: true` on every intimate node), and every proposal offers accept, refuse and a non-sexual alternate. The player can always ask, too: each intimate beat lists its `options` (`ask` / `accept` / `refuse` / `alternate`) in `studio/beats.json`, and every ask resolves through a check or the NPC's reaction, so the answer can be no.

## Layout

| Path | What it is | Who edits it |
| --- | --- | --- |
| `manifest.json`, `characters.json`, `chapters.json`, `nodes.json`, `encounters.json`, `items.json`, `rules.json` | Runtime content pack (`packs/schema/content-pack.schema.json`, schema 0.1). **Generated — do not edit.** | `tools/pack-export/export.mjs` |
| `studio/` | Authoring sources: beats/key-point table, scenes, characters, encounters, codex, balance scenarios | writers |
| `studio/beats.json` | Editable beats / key-point table: paths, beats, cast, checks, flags, relationships, intimate beats, art slots | writers, art |
| `studio/art-requests.json` | Art slots the scenes reference that `art/art_slots.json` does not have yet | art |
| `art/` | Art slots and images | art worker |

## Commands

```bash
node tools/pack-lint/lint.mjs packs/ch01_elven_border_tavern/studio          # schema + cross-reference lint
node tools/pack-export/export.mjs packs/ch01_elven_border_tavern/studio      # regenerate the runtime pack
node tools/balancer/simulate.mjs packs/ch01_elven_border_tavern/studio --check   # tutorial-fight balance gates
python3 packs/schema/validate_pack.py packs/ch01_elven_border_tavern         # runtime schema (needs runtime PR #3)
# Runtime walk: from runtime/, godot --headless --path . -s res://tests/pack_walk.gd -- --pack=../packs/ch01_elven_border_tavern
```

CI (`.github/workflows/chapter01-pack.yml`) runs the lint, checks the export is up to date, runs the balancer gates, and validates against the runtime schema once it is on main.

## Studio → runtime mapping

- Node ids flatten to `<scene>__<node>`; multi-line nodes become chains of single-text nodes. Conditional lines are skipped with hidden "继续" choices, so a node's first and last lines must be unconditional (lint enforces it).
- Studio `morality` → alignment `good_evil`; `renown` → reputation `thornveil`; `infamy` → reputation `black_cloth` and half as much lost with `thornveil`.
- Moral die: lean = sign × weight. With a d20 check, success plays the rolled band (grey follows the lean) and failure slides heroic/evil to grey and grey to the opposite of the lean. Pure moral choices map bands directly. See `studio/rules/moral-die.json`.
- Intimate nodes: a studio `nsfw` node that offers 2+ choices is a proposal and exports as `type: intimate` (`consent: true`, participants `pc` + partners from the beats table). Each of its choices carries `role` `accept` / `refuse` / `alternate`, and all three are required. A refusal has no requirements, no roll and no stamina cost, and never leads into another proposal (lint follows forced single-path nodes). Single-path `nsfw` scenes export as dialogue. Studio `onEnter` effects apply on entry.
- Refusals on a proposal always carry a consequence (relationship, flag or reputation). Lint also requires every intimate beat's `options` to resolve and include a refusal, a gate on dark-tagged beats on path `any`, a choice between a lost fight and any ending, and no `end` other than `chapter_complete` or `death`.
- Characters with `startsInParty` (Wren) export to `manifest.start.party`. A check's `target` NPC exports as-is.
- Encounters: the full design (waves via `arrives_round`, surrender, companion variants) exports as `encounters[].staged`, which runtimes with staged support use. `monsters` keeps a smaller roster for runtimes without it.
- Every player-visible string (node text, choices, journal lines, names, bios, attacks, traits, items, rules entries, map labels, factions) must be Simplified Chinese; the exporter fails on any Latin word except dice notation such as `1d6`.
- Lust from the provisional schema is gone; stamina uses the runtime 10-point scale and charm the runtime +1 per 20.

## Heroine: Aldina

Aldina (阿尔蒂娜) is the main love interest across chapters. She was picked over Maelis and Lyria because she is already romanceable and travels with the PC, and because her oath gives a good-route payoff and an evil-route fall that both stay consensual. Chapter 5's 白隼城 is also the city she set out from. Wren is a different person: the PC's bonded retainer, always on the PC's side, with her own story. Wren's bond never caps other romances or villainy; she reacts in her own voice and never blocks.

The arc is slow burn, one beat per chapter. Each later beat is an optional hub choice that sets a string flag carried down the chain.

| Chapter | Beat | Flag | Hero (Aldina in party) | Everyone else (she crosses your path) |
| --- | --- | --- | --- | --- |
| 1 | Meeting | `aldina_sworn`, `aldina_lover` | side quest, oath, night vigil | not met |
| 2 | Tension | `aldina_beat2` | the stolen 晨曦圣盘 and the question "oath or you" | she is searching a Black Cloth barge; villains can lie, own up or flirt |
| 3 | Misunderstanding | `aldina_beat3` | a forged receipt makes her think you took Vessa's money | she believes you are a captive; villains can let her believe it |
| 4 | Half a confession | `aldina_beat4` | she stalls on the oath line 「誓者不偏私」 | she offers to take you away; villains can tempt or crush her |
| 5 | Payoff | (Chapter 5) | confession and the recovered disc | corruption: she breaks her oath for you, by choice |

## Economy

Each chapter's hub has a shop and one hard reward job. The shop sells a combat healing item, a one-fight weapon oil (item `use` effects run in combat), a one-time permanent AC +1 piece of gear, and a piece of intel that gives an initiative bonus until a long rest. The job is two checks in a row at DC 15–16. Passing both pays big gold and XP; every failure is a soft cost (stamina, renown, a smaller payout), never a dead end. Both choices sit last in the hub, so story progress always comes first.

Chapter 1 uses Maelis's track-gated counter (`s04_evening:shop`, priced choices with a good-track discount). It also stocks the permanent 银叶护腕 and the tunnel-mouth tip.

| Chapter | Shop | Job | Full payout |
| --- | --- | --- | --- |
| 1 | Maelis's counter | Thalorin's bounty on 「灰狐」 | 60 gold, 200 XP |
| 2 | Pip's upturned skiff | river pirates below the rapids | 80 gold, 250 XP |
| 3 | 老锚头船具铺 | the 灰鸥号 wreck's tax chest | 100 gold, 300 XP |
| 4 | Hedda's net shed | the cult's offering chests in the tide cave | 120 gold, 300 XP |

## Balance

`studio/balance/REPORT.md` is generated by the balancer. The party is the PC, Wren (starting retainer, rogue) and the recruited companion; each fight has one more enemy wave than the two-member version. Brom is a fighter (Second Wind, AC 16), since neither runtime implements rage. The staged design gates are at least 92% wins and at most 15% PC-down. The hero ambush wins 95.9% on the Brom path and 98.2% on the Lyria path; the villain patrol wins 94.0% (Brom) and 98.3% (Lyria). The fallback rosters win 89–97% under the balancer's runtime rules. Godot random walks (300) on main's runtime win 88–100% per fight, and on the staged-encounter runtime 95–100%. Lost fights route into soft failures, not game overs.

## License

Story text and pack data: see the repository license. SRD material: CC-BY-4.0, see `ATTRIBUTION.md`.
