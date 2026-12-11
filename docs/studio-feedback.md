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

## What I did instead

For Chapter 2 I ran the Studio CLI and UI for the outline and analysis steps and logged everything above. The decision on how to author the shippable prose is with the coordinator.
