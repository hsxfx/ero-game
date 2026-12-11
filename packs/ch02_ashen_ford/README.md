# Chapter 2 — 灰烬渡口 (Ashen Ford)

Adult (18+) chapter pack that continues Chapter 1. The party follows the Silverbough River down to Ashen Ford, a toll town where the Black Cloth's district deacon 「灰执事」莫德雷 (new antagonist) runs the river trade. He knows what the PC did in Thornveil and holds the gambling IOU of Wren's brother Corin. The ferry captain 伊薇特 (new romanceable, hero path) and the toll-house fixer 娜塔莉亚 (morally dark, villain path) pull the PC two ways. The chapter climaxes in a midnight warehouse raid (hero) or an escorted smuggling run (villain) and ends at dawn with five endings in `chapter2_ending`: `hero_mordrey_jailed`, `hero_stones_secured`, `hero_stones_lost`, `villain_mordrey_promoted`, `villain_in_debt`.

Same rules as Chapter 1. Only PC death ends the game: a lost fight leads to a soft failure (rescued from the river, or jailed and bailed out by the Black Cloth with interest). Every intimate node has `consent: true` and offers accept, refuse (with a relationship, flag or reputation consequence) and a non-sexual alternate. The player can always ask, through a check or the NPC's reaction. Wren's loyalty arc can end with her renewing her bond, staying on as a free companion, or leaving the party if the PC uses Corin's IOU as leverage over her.

## Continuing from Chapter 1

The runtime has no cross-pack save import yet, so the pack starts standalone:

- `s01_recap` asks which Chapter 1 ending the player had. It sets `path`, `chapter1_ending` and the companion flags, then regroups the companions that ending allows (Lyria, Brom, Aldina, Nyx). Wren is in the party from the start.
- `manifest.start.carry` documents the contract for a future save import: `from_pack` plus the carried flags and characters. When the runtime imports a save and sets `ch01_imported`, the recap is skipped.
- `studio/manifest.json#continues` names the parent pack, the inherited characters and flags. `tools/pack-common/chain.mjs` resolves them for the exporter, lint and balancer. Inherited characters (旅人, 葳恩, 莉瑞娅, 布洛姆, 阿尔蒂娜, 妮克丝) are compiled into this pack from Chapter 1's sources, so edits there flow into Chapter 2 on the next export.

## Layout and commands

Same layout as Chapter 1 (`studio/` sources, generated runtime JSON next to them). `studio/rules/` and `codex.json` point at Chapter 1's files. There is no `art/` yet. Inherited characters resolve against Chapter 1's art slots, and the new slots are listed in `studio/art-requests.json`.

```bash
node tools/pack-lint/lint.mjs packs/ch02_ashen_ford/studio
node tools/pack-export/export.mjs packs/ch02_ashen_ford/studio
node tools/balancer/simulate.mjs packs/ch02_ashen_ford/studio --check --report packs/ch02_ashen_ford/studio/balance/REPORT.md
python3 packs/schema/validate_pack.py packs/ch02_ashen_ford
# from runtime/: godot --headless --path . -s res://ch01_walk.gd -- --pack=../packs/ch02_ashen_ford --ending-flag=chapter2_ending
```

CI runs all of these (`chapter01-pack.yml` and `runtime.yml`).

## Heroine and economy

This chapter carries one beat of Aldina's slow-burn romance (`aldina_beat2`) and a hub shop plus a hard reward job. See the Chapter 1 README for the heroine choice, the beat table and the economy table.

## Balance

The party is the PC, Wren and the companions the recap brings back, plus Ivette on the hero path. The hero raid is one bandit, a second at round 2 and 「铁钩」杜恩 at round 4, who surrenders at half HP. It wins 98.7–99.8%. The villain patrol is two guards plus the sergeant at round 3, with one more guard if the PC refused Natalia. It wins 92.5–99.1%. Two stress tests are reported but not gated, because both defeats are soft: a lone PC after Wren leaves (14% win) and Nyx alone (63%). See `studio/balance/REPORT.md`. Godot random walks (1000) reach all five endings with no stuck nodes.

## License

Story text and pack data: see the repository license. SRD material: CC-BY-4.0, see `ATTRIBUTION.md`.
