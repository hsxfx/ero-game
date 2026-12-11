# Chapter 4 — 沉钟岛 (Sunken Bell Isle)

Adult (18+) chapter pack that continues Chapter 3. Three days out of 盐雾港, the party lands on a black island shaped like an upturned bell. The island has no bell tower, yet the wind carries a bell's toll.
- **The cult:** 「钟母」玛尔塔, high priestess of the Old God cult, keeps a drowned temple below the cliff. Its bell is cast with seven names. Thirty years ago she bought seven tiefling children and cast their true names into it, and Nyx is the seventh. Every spring tide she takes one villager as the "bell tithe".
- **The village:** this year's tithe is 伊尔莎, a net-mender who is deaf in her left ear. The village headwoman 「老网」赫达 has picked the tithe for twenty years, and in the first year the name she gave was her own husband's.

The chapter ends at the next high tide with six endings in `chapter4_ending`: `hero_bell_silenced`, `hero_marta_fled`, `hero_isle_lost`, `villain_bell_queen`, `villain_marta_hand`, `villain_isle_debt`.

## Nyx's arc

The chapter centres on Nyx.

**Villain path, Nyx in the party.** She confesses her true name is in the bell, and the PC can:
- help her steal it;
- pretend to agree and sell her to Marta (deception check);
- let her go alone. In that case Marta catches her, and at the climax the PC can still cut her chains and switch sides.

Freeing her name means putting another name in the bell. A moral die leaning evil, or the player's direct pick, decides between:
- breaking the bell, which frees all seven names but shrinks Nyx's fire;
- Marta's own name;
- Ilsa's name.

At the bell, the PC can still betray Nyx and seize her name (deception DC 15). Failing hands Nyx the bell and casts the PC out.

**Hero path, Nyx not in the party.** She makes an offer on the pier, and this is the hero's real chance to go dark:
- **Sign:** the PC switches to the villain path, recruits her, and Aldina and Lyria leave.
- **Help without a contract:** a moral die leaning good. The bad outcome is that the PC signs anyway.
- **Refuse:** she tips Marta off, which adds an ambusher at the bell.

A hero who refused gets one more offer at the window that night: one night now, the contract in the morning.

## Wren's devotion beat

At night Wren sleepwalks into the surf. In her dream the bell asked whom she serves. She wants to re-swear her retainer oath her own way, with 「钱袋」 as the stop word for either of them. The PC can:
- accept;
- ask, if her affinity is low;
- swap oaths without sex (give her the cloak);
- release her from the oath. She stays, but on her own terms, and the PC manages the purse from then on;
- refuse.

Players whose Wren left in an earlier chapter find her mending nets in the village and can win her back.

## Villainy

The evil routes are about cruelty, not sex:
- rob the village's tithe chest, including Ilsa's ticket money;
- blackmail Hedda with her husband's name;
- burn every fishing boat so nobody can flee;
- drag Ilsa to the bell yourself;
- drown a surrendered enemy, or seize Marta's handbell.

These choices carry reputation fallout. Companions react to each one, and burning the boats or a failed blackmail enrages the village, adding a militiaman to the villain fight.

## Rules

Same locked rules as Chapters 1–3:
- zh-CN player text.
- Moral-die pivots with good, grey and evil branches.
- Consensual adult content only. Every intimate node has `consent: true` and offers accept, refuse (with a consequence) and a non-sexual alternate. The player can always ask.
- Only PC death ends the game. A lost fight means washing up on the reef, or being tied to a post in the drying yard and pelted with fish guts.

## Continuing from Chapter 3

`s01_recap` asks for:
- the Chapter 3 ending;
- Wren's status;
- the travelling companion;
- whether Aldina (hero) or Nyx (villain) is still along.

`ch03_imported` skips the recap. When it is set, Brom returns only if he didn't take Karan's money, and Aldina only if she didn't leave in Chapter 3. Chains resolve recursively (`studio/manifest.json#continues` → Chapter 3 → 2 → 1). For the Studio route, `outline.md` has `continues: ../ch03_saltmist_harbor` front matter.

## Layout and commands

Same layout as Chapter 3. The new art slots (Marta, Hedda, Ilsa, eight backgrounds, two CGs) are in `studio/art-requests.json`.

```bash
node tools/pack-lint/lint.mjs packs/ch04_sunken_bell/studio
node tools/pack-export/export.mjs packs/ch04_sunken_bell/studio
node tools/balancer/simulate.mjs packs/ch04_sunken_bell/studio --check --report packs/ch04_sunken_bell/studio/balance/REPORT.md
python3 packs/schema/validate_pack.py packs/ch04_sunken_bell
# from runtime/: godot --headless --path . -s res://tests/pack_walk.gd -- --pack=../packs/ch04_sunken_bell --ending-flag=chapter4_ending
```

## Heroine and economy

This chapter carries one beat of Aldina's slow-burn romance (`aldina_beat4`) and a hub shop plus a hard reward job. See the Chapter 1 README for the heroine choice, the beat table and the economy table.

## Balance

- **Bell temple (hero, or villain coup with Nyx):** one cultist, a second at round 2, and the bell warden 欧伦 at round 4, who surrenders at half HP. If Marta was warned, an ambusher joins at round 2 and Orrin holds at the bell until round 5. Wins 93.5–99.7%.
- **Village militia (villain defending the tithe):** two militiamen, plus Barto at round 3, who surrenders at half HP. One more joins if the village is enraged. Wins 93.9–98.9%.
- **Stress tests:** a lone PC on either fight. These are reported but not gated, because the defeats are soft.

See `studio/balance/REPORT.md`. Godot random walks (2000) reach all six endings and visit every runtime node.

## License

Story text and pack data: see the repository license. SRD material: CC-BY-4.0, see `ATTRIBUTION.md`.
