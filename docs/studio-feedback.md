# Studio feedback (Chapter 2 dogfood)

Pain points from authoring Chapter 2 (`packs/ch02_ashen_ford/`) with the Studio on main (9724f4a): the CLI (`npm run pack`, `npm run import`) and the web UI (Analyze, beat editor, Generate). The outline is `packs/ch02_ashen_ford/outline.md`. Most blocking first. Each entry says what happened, how to reproduce it, and what would fix it.

## Blocking: the output cannot ship

1. **No real prose without an LLM, and the stub writes English even with `language: zh-CN`.** No `LlmClient` is wired and there is no provider config, so every run uses the stub generators. Their framework text is English and ignores `constraints.language`:
   - hub prompt "What do you do at 灰烬渡口?", choice "Move on.", check results "… check succeeds/fails.";
   - outro "You gather yourself; there is more to do tonight.", end "For now, this part of the story rests.";
   - intimate choices "Not tonight — let 葳恩 down gently.", "Share a drink with … and just talk.", plus the refusal journal text;
   - creature names ("Toll Enforcer", "Road Brigand") and the PC's name ("Wanderer").

   The pack still validates as "pack valid". Needed: zh-CN stub pools (or language-keyed pools), a validator warning when text doesn't match `manifest.language`, and a documented way to plug in a provider.
2. **Generated text can't be edited and kept.** `_studio/model.json` is written but nothing reads it back: there is no `--model` input and no prose editor in the UI. Any hand fix to `nodes.json` is lost on the next Generate. Needed: a "compile from model.json" path (CLI and UI), or per-node text overrides stored in the beat sheet that survive regeneration.
3. **No chapter chaining.** Chapter 2 cannot start from Chapter 1's state:
   - There is no front matter to inherit a previous pack's PC, companions (stats, art, values), party, inventory or flags. `manifest.start` comes out as `party: []`, `flags: {}`, a level-2 fighter "Wanderer" with fresh stats.
   - Carry-over flags (`path`, `chapter1_ending`, `wren_oath`, `nyx_pact`, `aldina_sworn`, `lyria_romance` …) can only go in an `@note`. Nothing declares them, so no beat can test them.

   Needed: something like `continues: ch01_elven_border_tavern` plus `carry_flags: […]`, which imports the cast from the previous pack and seeds `start.flags` and `start.party`.
4. **Existing companions get recruited again.** To reference Wren (in the party since Chapter 1) I had to declare `@companion(葳恩:wren, …)`. The generator then adds a recruit scene with the line "Fine. Someone has to keep you alive." and treats her as new. Needed: `@companion(…, existing)` or the import from item 3.

## Grammar gaps

5. **Beats can only be gated by `@path(heroic|evil)`.** Chapter 2 continues from four endings (`hero_lantern_restored`, `hero_pyrrhic`, `villain_stone_sold`, `villain_caught`) and companion states. There is no `@requires(flag=value)` and no `@variant` keyed by flag; `@variant` only knows heroic and evil. Needed: flag conditions on beats, variants, checks and adult beats.
6. **`@branch` splits options on the full-width comma "，".** `heroic: 拒绝，并把他的提议告诉关税站` became two options, with the warning "needs a heroic:/evil:/neutral: prefix". Chinese prose uses "，" constantly. Needed: split only on `;`, or only on a following `heroic:`/`evil:`/`neutral:` key.
7. **`@nsfw(with=…)` wants the display name, not the id.** An unknown name produces an analyzer warning and then a hard schema error (`participants: must NOT have fewer than 1 items`, `intimate nodes need >= 2 participants`) instead of one clear analyzer error. Needed: accept ids, and fail early with one message.
8. **A beat's prose doesn't distinguish author notes from player text.** The intro beat's summary, including my author note listing ending ids, became the first node's player-facing text verbatim. Needed: keep `@note` and summary text out of node text, with explicit `> quote` lines (or similar) for prose that should be shown.
9. **Multi-option moral choices don't fit.** Wren's debt scene has three non-sexual options (pay the debt, go with her to face her brother, keep the IOU as leverage over her), each with a moral lean and relationship effects. `@branch` is a heroic/evil pair; `@check` with `good=`/`evil=` gives one roll. Needed: `@choice(text; lean=good|grey|evil; effects=…)` lists.
10. **No staged encounters.** The grammar and compiler have no waves (`arrives_round`), surrender thresholds or companion variants, which the runtime has supported since #5 and Chapter 1 relies on. Needed: `@fight(…, wave=2@r3, surrender=boss@50%)`.

## Output quality (structurally valid, reads badly)

11. **Intimate nodes are tag dumps.** Examples: "Tender with 葳恩. Tender (consensual; adults only).", accept text "Tender: tender", "Leverage: pleasure freely traded for secrets and favours". The roles and consent fields are right; the text is not usable.
12. **Every refusal gets the same generic consequence.** It is always relationship −1 plus one English journal line, whoever the partner and whatever the stakes. That satisfies the rule, but it's flat. Needed: per-beat refusal effects in the grammar (`refuse=rep:black_cloth-2`).
13. **Compile notes repeat on every run.** The same three notes (`stat_bonus`, `contest`, `switch nodes`) print every time, even when no beat uses those constructs. That buries real warnings.

## Import of hand-authored sources (`npm run import`)

14. **Import is lossy.** `import ../packs/ch01_elven_border_tavern/studio` keeps beats, checks and adult beats (24 beats, 13 adult). All scene prose, effects and node structure are dropped, and rebuilding from that sheet regenerates stub text. All five companions land on beat `b00_retainer`. As a round trip for existing chapters it's unusable; it only gives a starting skeleton.
15. **Import flags a hand-authored adult beat as ungated dark** (`ungated_dark nsfw_b12_nsfw_pre_fight_4`), although the source gates it by scene and path. The importer doesn't carry scene-level `requires` into the beat.

## UI

16. The chrome is English-only, and long CJK beat titles are cut short ("葳恩的…").
17. The Analyze → edit → Generate loop itself works: editing a summary marks the pack stale, and Generate shows the role table for every intimate node. The role table is the most useful view in the tool.

## Regression after #20 (6502bdf): item 1

I re-ran `npx tsx src/cli/build-pack.ts --outline ../packs/ch02_ashen_ford/outline.md` with `pc_name: 旅人` added to the outline. No LLM provider is configured in the agent environment, so this covers the zh-CN stub path and the language gate, not real generation. `npm run validate` reports `OK (0 warnings)`. The build has 7 characters, 72 nodes and 1 encounter.

**Fixed:**
- Hub, check, outro and intimate framework text is Simplified Chinese.
- Creature names are Chinese (收税打手, 拦路匪徒).
- The PC is 旅人, taken from `pc_name:`.

**Still open:**
- **English slips past the language gate.**
  - `language-gate.ts` measures the share of Latin characters in a string, so a mostly-Chinese string with English inside passes.
  - Example: the intro node keeps the ending ids `hero_lantern_restored / hero_pyrrhic …` from my author note (item 8).
  - Example: character bios start with the raw role id (`antagonist。…`, `fixer。…`).
  - `tools/pack-export` rejects any Latin word outside dice notation. Something similar here (ids, role words) would catch both.
- **Stub prose breaks the locked style rules** (no itinerary narration, every choice states a stance).
  - The exit choice 「暂且作罢，先去别处看看。」 appears 7 times, plus 3 bare 「继续」.
  - The hub prompt 「在灰烬渡口，你打算怎么做？」 and the outro 「你整理好心绪，今夜还有许多事要做。」 are the same in every scene.
  - Check results quote the choice back: 「看出码头上谁在为黑布会望风，奏效了：……「看出码头上谁在为黑布会望风」替你抢到了先机」.
  - Names are padded with ASCII spaces: 「在 渡口税馆 ，」.
  - Intimate choices are still partly tag text: 「亲近：气氛恰到好处」 (item 11).
  - `screenStyle` runs only on LLM candidates. Running it on the stub output too, as a warning, would surface these.
- **Not re-tested, out of #20's scope:** items 2–4 (model.json round-trip, chaining, existing companions) and 5–10 (grammar). These are the blockers for re-running ch02 end to end through the Studio.

## Chapter 3 outline on main 1a0ec89 (after #25)

I ran `build-pack` on `packs/ch03_saltmist_harbor/outline.md`, the Chapter 3 outline written in the Studio grammar. The build has 73 nodes, `npm run validate` reports 0 warnings, and the CLI printed no style warnings.

**Fixed:**
- No English anywhere in nodes or characters.
- Check labels read 「[察觉·难度10] …」.

**Still open:**
- **Existing companions get recruited again (item 4).** Brom, declared with `@companion` because he is already in the party, gets a `recruit_brom` scene.
- **Some generic choices remain.**
  - 「继续」 appears 3 times.
  - The exit choice 「把盐雾港的事先搁下，转身离开。」 is shared by 2 beats.
  - Intimate accept choices read 「与布洛姆共度良宵」 and 「与赛琳共度良宵」, the same template for every partner.

**New:**
- **Import ignores chained packs.** `import-sources ../packs/ch03_saltmist_harbor/studio` reports `companions=0`. Chapter 3's companions are all inherited through `manifest.continues` (from Chapter 2, which takes them from Chapter 1), and the importer reads only the pack's own `characters/` files. It should follow `continues` the same way `tools/pack-common/chain.mjs` does, recursively.

## Chapter 4 outline on main, before #31

`packs/ch04_sunken_bell/outline.md` builds, but `npm run pack` fails the schema checks. Its intimate beats name carried companions (with=葳恩, with=妮克丝) that the outline doesn't declare, so `nsfw_beats[].participants` comes out empty, and the runtime schema then rejects `sc_b05__nsfw_b05_0_play` because it has fewer than 2 participants. This is item 3, chaining. Both the Chapter 3 and Chapter 4 outlines now carry `continues: ../<previous pack>` front matter for #31. I'll rerun this check, plus the Chapter 2 and 3 regression, once #31 merges.

## Regression after #31 (2ad2d87): items 3 and 4, Chapters 2–4

All three outlines now have `continues:` front matter (ch02 → `../ch01_elven_border_tavern`, ch03 → `../ch02_ashen_ford`, ch04 → `../ch03_saltmist_harbor`). I ran `npm run pack` on each, then `npm run validate`.

| outline | characters | nodes | validate | English in nodes |
| --- | --- | --- | --- | --- |
| ch02 | 11 (PC + 5 carried companions + Ivette, Mordrey, Natalia + 2 creatures) | 71 | OK, 0 warnings | 0 |
| ch03 | 12 (PC + 6 carried + Vessa, Karan, Selin + 2) | 72 | OK, 0 warnings | 0 |
| ch04 | 12 (PC + 6 carried + Marta, Hedda, Ilsa + 2) | 76 | OK, 0 warnings | 0 |

**Fixed:**
- **Item 3, chaining.** Carried companions resolve. Intimate beats with carried partners now get both participants: ch04's Wren and Nyx beats, ch03's Brom beat, ch02's Wren beat. The ch04 schema failure from before #31 is gone.
- **Item 4, existing companions.** ch03 no longer generates `recruit_brom`. The only recruit scene left is ch02's `recruit_ivette`, which is correct because Ivette is new in Chapter 2.
- **Import.** `import-sources` follows `manifest.continues`. ch03 imports `continues=ch02_ashen_ford companions=6`, and ch04 imports `continues=ch03_saltmist_harbor companions=6` (both were 0 before).

**Still open (style, not blocking):**
- **The moral-die prompt is a fixed template.** 「你的心更偏向哪一边？」 appears 3–4 times per pack. Each pivot should get a prompt written for its own situation.
- **Check outcomes are drawn from a small shared pool.** Lines like 「你没收那笔多出来的钱，消息比你走得还快。」 and 「对方的防备松动了，你抢到了先机。」 repeat within one pack and across packs.
- **Intimate alternate and refuse choices are templated per partner.** When a partner has two beats, the choices repeat: ch04 has 「和妮克丝只谈生意」×2 and 「回绝妮克丝」×2, ch02 has 「只和伊薇特·罗安喝一杯，聊聊天」×2. A "just talk business" alternate also doesn't fit every beat; it suits a contract scene, not a temptation at the window.
- **ch02 analyzer note.** The analyzer strips the ending ids out of b01's summary, which is correct. The outline could put them in `@note` instead.

**Style items addressed afterwards (Studio style variety + balance gate):**
- **Moral-die prompts** are now written per pivot from the scene's place, NPC, decision and path, for example 「为了「钟税」，你已经付过一回价。剩下的，打算怎么收？」. Within a pack no prompt repeats, and 「你的心更偏向哪一边？」 is only the compiler fallback.
- **Check outcomes and moral-die rows** come from larger pools (`studio/src/i18n/zh-variety.ts`). The pick is the least-used line across the whole pack, with per-pack offsets, so within a pack no adult, moral or check line repeats on ch02–ch04.
- **Intimate refuse/alternate exits** follow the kind of beat (contract, temptation, tender, play, care, control). Business talk is offered only on contract beats. Nyx's temptation beat now reads 「替妮克丝把杯子斟满，自己却一口不碰」.
- **Blocking QA for zh exports** (`studio/src/export/intimate-qa.ts`):
  - AI-speak such as 「嘴角勾起一抹」 and 「度过了美好的夜晚」;
  - 流水账 narration (然后…接着…, or 「你…了，你…了，你…了」);
  - tag or stat text such as 「亲近：」 or 「好感度+2」;
  - an adult or moral line repeated on two records;
  - refuse/alternate exits that are templates, or business talk on a non-contract beat.
- **Balance gate.** `studio/src/export/balance.ts` simulates every encounter against the party it was budgeted for, following the rules in `runtime/scripts/core/combat.gd`. Export fails when the win rate falls outside the declared difficulty's band:
  - tutorial ≥95%;
  - easy ≥93%;
  - medium ≥80%;
  - hard 60–97%;
  - deadly 30–85%.

  Before export, generated encounters are rebalanced: enemy counts are adjusted, and difficulty is re-declared only when no mix fits. ch02–ch04 medium fights simulate at 89–90% wins.

## What I did instead

For Chapter 2 I ran the Studio CLI and UI for the outline and analysis steps and logged everything above. The decision on how to author the shippable prose is with the coordinator.

## Playtime scale: 30-minute dogfood (`packs/ch_studio_dogfood_30m/`)

I gave the Studio a deliberately short outline: 4 beats (a broker's request, a dive into a wreck with one fight, a twist with one intimate beat with Wren, and a resolution), continuing from Chapter 3. I built it with `build-pack --playtime 30` (the outline also sets `时长: 30分钟`).

**Requested vs estimated:**
- **Requested:** 30 minutes.
- **Outline as written:** 21.5 minutes.
- **After scaling:** 40.5 minutes. The scaler added a check to 「账簿上的名字」 and two optional side beats, 「「秤砣」哈尔的私事」 and 「白鸥号残骸夜里的动静」; the second one has a fight. The exported pack has 54 nodes: 6 scenes, 7 checks, 2 fights, 1 intimate beat and 1 branch.
- **Granularity:** side beats are the smallest unit the scaler adds, and a side beat with a fight is worth about 12 minutes. A short outline therefore lands up to roughly 10 minutes above its target.

**Checks:**
- `validate_pack.py`: OK, 0 warnings.
- Godot smoke test: `SMOKE OK`.
- `pack_walk.gd` with 200 walks: `RESULT OK`, 54/54 nodes visited, 199 walks reach `chapter_end` and 1 ends in `game_over`.
- zh-CN visible text and font coverage: clean.
- Balance: #52's export gate simulates both medium fights at 96% wins after its rebalance pass. In the 200 walks, the party won 144 of 146 and 144 of 150 encounters. (Before #52 the random walker won only about a third.)

**Heuristics** (`studio/src/core/playtime.ts`, also documented in `studio/README.md`):

| Unit | Minutes |
|---|---|
| Scene (intro, hub, outro) | 1.5 |
| NPC greeting | 0.5 |
| Check | 2 |
| Fight, plus each enemy beyond the second (capped at +2) | 5 + 1 |
| Intimate beat | 4 |
| Branch choice | 1 |
| Moral roll | 0.5 |

Content that only some players see (path-gated, `requires`, or on a side path) counts at half weight. The export fails with `playtime: 预计约 X 分钟，低于目标 Y 分钟` when the pack estimate is below the target, and the UI shows 预计约 N 分钟 / 目标 M 分钟.

**Found while dogfooding:**
- **The sheet estimate overshot the pack estimate.** The first version assumed every fight would be filled to 4 or more enemies, but this pack's fight kept 2. The plan said 31.5 minutes while the pack measured 29.5, and the export gate failed the build. The fix: the sheet estimate now counts the outline's own enemy counts. The encounter builder only ever raises those, so the pack can't come in below the plan.
- **Branch alignment tags are easy to put in the wrong place.** I wrote `heroic: 答应交给港务署 / lawful`; the grammar wants `heroic/lawful: 答应交给港务署`. The analyzer kept 「/ lawful」 in the choice text, and the language gate caught it. The analyzer could warn when a choice text ends in `/ <alignment>`.
- **Live LLM generation was not run.** The key the user filled in is not visible to this VM or to the Studio app: there are no `STUDIO_LLM_*` environment variables here, and `list-available-secrets` shows no app secrets for `studio`. The pack is stub output; CI keeps using the recorded `llm-zh-mini` fixture. Once the key reaches the app or this VM, rerun the same command with `--llm env --record`.

**Style variety** is not in this PR: #52 covers it (`studio/src/i18n/zh-variety.ts`).

## Intimate-prose QA additions and the ch04 side-quest dogfood (`packs/ch_studio_dogfood_ch04_side/`)

These rules sit on top of #52's blocking zh QA in `studio/src/export/intimate-qa.ts`; the README lists them under "Intimate-prose QA additions". The writer applies the same screen to model candidates.

**What it caught on existing output:**
- **The recorded model reply in `llm-zh-mini` fails it.** The "good" Grok-style candidate 「绯樱笑着靠近，主动吻上你的唇。烛火摇曳，你们心照不宣地关上了后台的门。」 (34 characters) is rejected as `thin`. The fixture now records a full scene for that reply.
- **#52's single-line success pool alone is caption-level.** The stub now wraps that line in a setting, the partner's ask and an aftermath.
- **The hand-authored nights in ch01–ch04 all pass the with-CG floor.**

**Dogfood:** a 5-beat ch04 side-quest outline (the lighthouse keeper 欧丝, a Nyx deal behind `nyx_pact` on the evil path, and a play beat with Wren), built with `--playtime 30 --fresh`.
- **Playtime:** 24.8 minutes as written; scaled to an estimated 36.8 against a 30-minute target.
- **Intimate QA:** 0 errors across 3 beats.
- **Checks:** `validate_pack.py` and `npm run validate` OK, `SMOKE OK`, and 200 walks `RESULT OK` (49 of 50 nodes visited; all 50 statically reachable). zh visible text and font coverage are clean.
- **Grok was not used.** `STUDIO_LLM_API_KEY` reaches only the published Studio app, not this VM, and publishing is still blocked. This pack is stub output.

The 30-minute dogfood (`packs/ch_studio_dogfood_30m/`) was rebuilt with the same stub: outline 21.5 minutes, estimated 40.5 against the 30-minute target; validate, `SMOKE OK`, and walks 54/54.

**Found while dogfooding (fixed in this PR):**
- **A comma inside a branch option split it in two.** 「evil/chaotic: 把钱揣进自己口袋，让内鬼欠你一笔」 arrived as two options. `parseBranch` now re-joins an unprefixed piece onto the option before it.
- **`with=欧丝` did not find 「守灯人」欧丝.** The analyzer now also matches a titled name by its bare name.
- **Location names hid repeated frame lines.** The same setting in 后院 and 大堂 counted as two lines, so two beats could share half their prose. Frame picks now mask character and location names.

**Still open:**
- **Setting sentences ignore the location type.** Candles and beeswax in a reef-cave warehouse read fine, but moonlight through a window would not. The setting pools could be keyed by interior, exterior and dungeon.
- **#52's core line can contradict the setting.** 「后半夜下起了雨」 can follow a setting where it is already raining. This is in the `zh-variety.ts` pool, which the other Studio worker owns.
