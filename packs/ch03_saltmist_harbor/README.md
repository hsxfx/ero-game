# Chapter 3 — 盐雾港 (Saltmist Harbor)

Adult (18+) chapter pack that continues Chapter 2. The party reaches 盐雾港, a fogbound harbor at the mouth of the Silverbough River. The Black Cloth's harbor boss 「潮主」维萨 (new antagonist) invites the PC to dinner aboard her black ship 黑潮号 and offers a cut of the salt tax. Her bodyguard 「灰獠」卡兰 is the captain who sold Brom's mercenary company, twenty-seven men, to the elven rangers. The lighthouse keeper 赛琳 (new romanceable, hero path; the watch captain you fight on the villain path) counts every ship in the harbor. The chapter climaxes when 黑潮号 weighs anchor: a hero raid, or a villain defense with the option to seize the ship afterwards. It ends at the ebb tide with six endings in `chapter3_ending`: `hero_harbor_freed`, `hero_vessa_fled`, `hero_ship_lost`, `villain_tide_heir`, `villain_tide_usurper`, `villain_harbor_debt`.

## Brom's arc

Brom is morally grey, and this chapter is his. Players who left him behind in Chapter 1 find him in a fighting pit and can pay his debt or beat him for it. After the dinner, Karan offers Brom 200 gold to walk away.
- With enough affinity, the PC can go with him to the old pier. A moral die decides how it ends: Karan testifies against Vessa, Brom cripples him in a duel, or Brom kills him. The die leans good on the hero path and evil on the villain path, and Brom's own evil-leaning values pull it further toward evil.
- The PC can also stay out of it. Karan then flees to the ship and replaces the boss in the hero raid.
- On the villain path, the PC can shake Karan down for 400 gold.
- If Brom's affinity is low, he may take the money and leave unless the PC talks him round.

His rooftop scene follows, on either path.

## Rules

Same locked rules as Chapters 1 and 2:
- zh-CN player text.
- Moral-die pivots with good, grey and evil branches.
- Consensual adult content only. Every intimate node has `consent: true` and offers accept, refuse (with a consequence) and a non-sexual alternate. The player can always ask, through a check or the partner's answer.
- Only PC death ends the game. A lost fight means being fished out of the harbor, or jailed and bailed out by Vessa with more debt.

Vessa's scene is manipulative seduction and sex-for-leverage between consenting adults, with the safeword 「退潮」. The darkness lies in the scheming, not in the consent.

## Continuing from Chapter 2

The runtime has no save import, so `s01_recap` asks for:
- the Chapter 2 ending;
- Wren's status (bonded, stayed, or left; left dismisses her);
- the travelling companion (Lyria, Brom, or Ivette on the hero path);
- whether Aldina (hero) or Nyx (villain) is still along.

`ch02_imported` skips the recap. `studio/manifest.json#continues` chains from Chapter 2. Chains resolve recursively (`tools/pack-common/chain.mjs`), so the PC, Wren, Lyria, Brom, Aldina and Nyx come from Chapter 1's sources through Chapter 2, and Ivette comes from Chapter 2.

## Layout and commands

Same layout as Chapter 2. The Studio-grammar outline is `outline.md`. There is no `art/` yet. Inherited characters use the earlier chapters' art slots, and the new slots (Vessa, Karan, Selin, eight backgrounds, three CGs) are in `studio/art-requests.json`.

```bash
node tools/pack-lint/lint.mjs packs/ch03_saltmist_harbor/studio
node tools/pack-export/export.mjs packs/ch03_saltmist_harbor/studio
node tools/balancer/simulate.mjs packs/ch03_saltmist_harbor/studio --check --report packs/ch03_saltmist_harbor/studio/balance/REPORT.md
python3 packs/schema/validate_pack.py packs/ch03_saltmist_harbor
# from runtime/: godot --headless --path . -s res://tests/pack_walk.gd -- --pack=../packs/ch03_saltmist_harbor --ending-flag=chapter3_ending
```

## Heroine and economy

This chapter carries one beat of Aldina's slow-burn romance (`aldina_beat3`) and a hub shop plus a hard reward job. See the Chapter 1 README for the heroine choice, the beat table and the economy table.

## Balance

- **Hero raid:** one sailor, a second at round 2, and the anchor-hand at round 4, who surrenders at half HP. If Karan is aboard, he takes the anchor-hand's place. Wins 98.7–99.8%, including the scenario where Karan is aboard and Brom has left.
- **Villain defense:** two watchmen, plus Selin at round 3, who surrenders at half HP. One more watchman joins if the watch was alerted (Selin wasn't cowed, or the PC refused Vessa). Wins 93.3–99.0%.
- **Stress tests:** a lone PC on either path. These are reported but not gated, because the defeats are soft.

See `studio/balance/REPORT.md`. Godot random walks (1500) reach all six endings and visit 266 of 268 nodes.

## License

Story text and pack data: see the repository license. SRD material: CC-BY-4.0, see `ATTRIBUTION.md`.
