# Chapter 5 — 白隼城 (Falcon City)

Adult (18+) chapter pack that continues Chapter 4. Seven days south of 沉钟岛, a narrow reed channel opens onto a city painted so white it hurts to look at. On top of its tower, under a tarpaulin, sits a ballista built to shoot through the elven barrier.

- **The regent:** 「白隼夫人」罗薇娜 has ruled for six years while the old king sleeps. She bought every smuggled barrier stone from Chapters 1–4 and built the 破界弩 out of them. To her, war is "a ledger I finished first".
- **The weaver:** 「老学士」黑瑟, the kind old archivist who teaches orphans their letters. He is also the Black Cloth's 「织主」: 莫德雷's and 维萨's ledgers both ended up bound on his desk.
- **The lens:** the ballista's sight is a silver disc engraved with a rising sun. It is the 晨曦圣盘 that Aldina has chased for eleven years.

## Heroine: Aldina is central here

Chapter 5 pays off the slow burn seeded in `aldina_beat2`–`aldina_beat4` (see the Chapter 1 README for the choice and the beat table).

| Beat | Where | Hero | Villain |
| --- | --- | --- | --- |
| The truth | `s07_dawnhall:hall`, `tea_truth` | Sebald, her mother's oath-brother, put a double dose of valerian root in her vigil tea and sold the disc to Hesse for 300 gold to pay the orphanage's Black Cloth debt. | Same truth. You can use it on her. |
| Sebald's fate | moral die `chk_sebald_fate` | confessed / stripped / dead | killed for her, or kept as leverage (`owned`) |
| The night | `confess` / `fall` | `nsfw_aldina_dawn`: accept, ask (persuasion), keep watch instead, or ask her not to decide tonight (she waits). | `nsfw_aldina_fall`: she lays down the oath of her own will. You can accept, bind her to you by deception (she can see through it), kneel with her, or send her back to her oath (she leaves). |
| Masquerade | `s09_masque:aldina_dance` | She steps on your foot twice, then stops looking at her feet. Wren gives a thumbs-up from the door. | Same. |
| Tower | `s10_tower:disc_freed` | She pries the disc out of the ballista with her sword. The bolt can't pierce without it. | She waits for your nod at Rowena's back. |
| Dawn | `s11_dawn:dawn` | The disc goes back on its stone. She falls asleep on the steps. | Her sword "wants to point at your heart and ask: worth it? — I didn't ask." |

Recurring objects: her mother's copper buckle engraved 「赛」, the nine-line oath (line seven: 「誓者不偏私」), and the lamp Sebald lit for her every day without ever writing a letter.

The intimate beats are optional detours. Every one offers a non-sexual alternative, and none of them gates the tower: progress needs only `met_regent`, `lyria_arc_done`, `archive_done` and `dawnhall_done`.

## Wren's own story

`s08_quarter` takes the party to 混血巷, where Wren grew up. Her mother was a laundress. Wren nailed the iron hook on the door frame when she was ten, and a washboard still holds her height marks. She signed her retainer contract three years ago and spent her first month's pay on her brother 柯林's gambling debt; she never told him. The beat with Corin (`wren_corin`: cut / paid / worked / used) is hers, not the PC's. She stays on the PC's side and comments in her own voice on every other romance and every villainy, but she never blocks one.

## Villainy

Villainy is fully in scope, all of it non-sexual or consensual:
- sell the half-blood quarter's list or extort it, then burn the warehouse;
- turn Lyria against her old captain Willow, or sell Lyria to the regent;
- leave Mira in the archive fire and keep Hesse's ledger;
- kill Sebald;
- kill or sell Willow;
- fire the ballista for Rowena, or take her seal (deception, the 掠夺凶威 gate, Hesse's ledger, or Aldina).

Rowena's study scene (`nsfw_rowena_study`) is consensual power play: sex as leverage for land, with a stop word, and a business-only alternative.

## Gate conversion (class system)

The class gates use the real class system (`docs/runtime/class-system.md`). There are no flag stand-ins:

| Where | Before (flag-shaped) | Now |
| --- | --- | --- |
| `s04_yard:yard_oath` | morality ≥ 5 + `pc_class=fighter` → sets `pc_class=oathsword`, `pc_track=good` | `{class: fighter}` + `{track: good}` → `learnSkill` 庇护誓言 (`fighter_oath_ward`) and 坚守阵线 (`fighter_shield_wall`) |
| `s04_yard:yard_black` | morality ≤ −5 + `pc_class=fighter` → `pc_class=blackguard`, `pc_track=evil` | `{class: fighter}` + `{track: evil}` → `learnSkill` 掠夺凶威 (`fighter_reaver_menace`) and 嗜血狂攻 (`fighter_bloodlust`) |
| `s04_yard:yard_plain` | `pc_class=fighter` | open to every class |
| `s02_city:gate_oath`, `s06_archive:ar_oath`, `s10_tower:ht_oath` | `pc_class=oathsword` | `{learnedSkill: fighter_oath_ward}` (label 「庇护誓言」) |
| `s02_city:gate_dread`, `s06_archive:ar_dread`, `s10_tower:vt_black` | `pc_class=blackguard` | `{learnedSkill: fighter_reaver_menace}` (label 「掠夺凶威」) |

Learned skills are permanent, so a fallen oath-keeper keeps the 庇护誓言 options. A good-track fighter who learned 庇护誓言 in Chapter 1 can use those options without visiting the yard. The skill-gated options are no longer hidden: locked options show the runtime's own Chinese reason.

## Economy

| Kind | Where | Amount |
| --- | --- | --- |
| Shop | `s02_city:market_shop` (奥莉, 隼市) | potion 9, 破甲油 7, 白漆护心镜 30 (AC +1, permanent, once), tower map 15 (opens the hidden stair); intimidation haggle |
| Fence | `s02_city:fence` (半耳) | buys the 银隼半面具 (+40) or the half-blood list (+50, morality −4) |
| Hard fight | `enc_arena` (`s04_yard`) | +100 gold, +200 XP, renown +4; wins 76–91% |
| Hard check | `s06_archive:chk_archive_vault` (sleight of hand DC 16) | +90 gold, +150 XP |
| Hard check | `s10_tower:chk_tower_vault` (sleight of hand DC 16, or 葛文's key) | +150 gold, +200 XP; the hero can leave 100 for the quarter |
| Lever | `s09_masque:chk_rowena_lever` | +50 gold |

Every gold-for-goods choice uses the runtime `price` field (#50): the 「[N 金]」 label and the "需要 N 金币" lock come from the runtime. This covers the market, the gate bribe, the arena fee, the masquerade mask, the lane bribe and Corin's debt.

## Rules

Same locked rules as Chapters 1–4:
- zh-CN player text, including traits, choices and logs.
- At least two moral-die pivots, each with good, grey and evil branches.
- Consensual adult content only. Every intimate node has `consent: true` and offers accept, refuse (with a consequence) and a non-sexual alternate. The player can always ask.
- Only PC death ends the game. Losing the arena means being carried off the sand. Losing the tower means waking in the canal mud with the barrier cracked, or being thrown out of the water gate branded a traitor.

## Continuing from Chapter 4

`s01_recap` asks for the Chapter 4 ending, Wren's status, the travelling companions and Aldina's last beat (`recap_heroine` sets `aldina_beat4`). `ch04_imported` skips the recap. Carry flags are listed in `studio/manifest.json#continues.flags`. The outline has `continues: ../ch04_sunken_bell` front matter for the Studio route.

## Layout and commands

```bash
node tools/pack-lint/lint.mjs packs/ch05_falcon_city/studio
node tools/pack-export/export.mjs packs/ch05_falcon_city/studio
node tools/pack-lint/prose-qa.mjs packs/ch05_falcon_city/studio --strict
node tools/balancer/simulate.mjs packs/ch05_falcon_city/studio --check --report packs/ch05_falcon_city/studio/balance/REPORT.md
python3 packs/schema/validate_pack.py packs/ch05_falcon_city
# from runtime/: godot --headless --path . -s res://tests/pack_walk.gd -- --pack=../packs/ch05_falcon_city --ending-flag=chapter5_ending
```

The new art slots are in `studio/art-requests.json`: Rowena, Hesse, Willow, Cassian and Sebald; ten backgrounds plus the dawn variant; and two optional, discreet CGs.

## Balance

- **Arena (hard bounty):** two gladiators, a third at round 2, and Cassian at round 3, who surrenders at half HP. Wins 76.5–90.9%.
- **Tower guard (hero):** a guard, a second at round 2, and 葛文 at round 4, who surrenders at half HP. If the tower was alerted, another guard joins at round 3 and Gwen holds until round 5. Wins 92.8–99.6%.
- **Elven raid (villain):** two rangers, plus Willow at round 3, who surrenders at half HP. If Lyria turned, she climbs the tower with Willow. Wins 89.9–99.6%.
- **Stress test:** a lone PC at the tower, reported but not gated.

See `studio/balance/REPORT.md`.

## License

Story text and pack data: see the repository license. SRD material: CC-BY-4.0, see `ATTRIBUTION.md`.
