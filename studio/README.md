# Studio

TypeScript tool that turns a chapter outline into a content pack the Godot runtime loads. The output targets the one shared contract in [`packs/schema/`](../packs/schema/README.md); Studio has no schema of its own on disk.

```
outline.md ──analyze──▶ beat sheet ──plan + generators──▶ Studio model (IR) ──compile──▶ packs/<pack_id>/
                         (editable)    (seeded, injectable)    (_studio/model.json)        runtime JSON + art_slots
```

## Quick start

```bash
cd studio
npm ci
npm run example          # regenerates packs/ch01_elven_border_tavern from the golden fixture
npm run validate -- ../packs/ch01_elven_border_tavern
npm test && npm run typecheck && npm run eval
```

Web UI: `npm run dev`, then open the printed URL. `npm run build` writes a static build to `dist/`.

1. **Source.** Paste or open an outline (`.md`), a beat sheet (`.json`), a pack exported by Studio (`.zip` or folder; Studio reopens it from `_studio/beat_sheet.json`, keeps its `art/art_slots.json`, and keeps the hand edits in its `_studio/model.json`), or a hand-authored `packs/<id>/studio/` tree. Then press **Analyze**.
2. **Beats.** Edit, reorder or delete beats. Each beat has editors for its kind, path, summary, checks, adult beats and fights, plus a raw-JSON editor. Any edit marks the pack stale.
3. **Pack.** **Generate** runs the seeded pipeline and validation. The panel lists errors, warnings and compile notes, a "full player choice" table for every intimate node, and a preview of each file. The **正文** editor edits scene lines, choices and check results in place: the pack recompiles at once, the record is marked hand-edited, and every later **Generate** keeps it (see [Hand edits](#hand-edits)). **Export zip** downloads the pack; **Save beat sheet** downloads the edited sheet, which `npm run pack -- --sheet` also accepts.

CLI:

- `npm run pack -- --outline <file> [--config <json>] [--seed <s>] [--out <dir>] [--zip <file>] [--sheet <beat-sheet.json>]` builds a pack. `--sheet` starts from an edited beat sheet instead of an outline. The command prints compile notes and validation results, and exits 1 on any error. Add `--llm env|<recording.json>` (and `--analyzer llm`) to have a model write it; see [Real AI generation](#real-ai-llm-generation).
- `npm run pack -- ... --out <dir>` keeps the hand edits in `<dir>/_studio/model.json` and regenerates everything else. `--keep <pack dir>` takes them from another pack; `--fresh` discards them.
- `npm run pack -- --model <pack dir> [--out <dir>]` recompiles a pack from its edited `_studio/model.json` without regenerating anything.
- `npm run validate -- <pack dir>` runs the `packs/schema` JSON Schemas, a port of `runtime/scripts/pack/pack_validator.gd`, and the IR validator when `_studio/model.json` exists.
- `npm run import -- <packs/<id>/studio> [--out sheet.json]` reads a hand-authored `ero-pack` source tree into a beat sheet (see below).
- `npm run eval` checks the fixtures in `evals/fixtures/` against invariants and snapshots. After an intended output change, run `npm run eval:update`.

- `--playtime <30|45m|1h|off>` sets the target playtime (see [Playtime scale](#playtime-scale)). Without it, the outline's `playtime:` / `时长:` front matter applies, else 30 minutes.

**界面语言。** 网页和 CLI 默认输出简体中文：按钮、提示、分析警告、校验/质检/平衡/文风报告和报错信息都会翻译。要用英文，CLI 加 `--lang en` 或设 `STUDIO_LANG=en`，网页在地址后加 `?lang=en`。内容包 id、节点路径、问题代码等标识符保持原样。报告内部仍是英文模板（测试和录制文件依赖它们）；`src/i18n/messages.ts` 在显示时把它们换成中文，`test/ui-i18n.test.ts` 会在新增的消息没有中文时失败。新增界面文字请写成 `L("中文", "English")`，新增报告消息请在 `messages.ts` 里补一条模板。

Builds are deterministic: the same outline, config and seed always give byte-identical files. `manifest.build` records the tool version, seed, generator ids and the outline's SHA-256.

## Playtime scale

Studio builds to a target playtime, not just to the outline's length. Set it with front matter `playtime: 45m` / `时长: 1小时`, `npm run pack -- --playtime 45`, or the web UI's **目标时长** field. The CLI and the UI default to the locked 30-minute floor; `off` / 0 disables it.

`core/playtime.ts` estimates one playthrough from what the content contains. Content that only one path sees, or that sits behind a flag gate, counts at half weight:

| Content | Minutes |
| --- | --- |
| scene (intro, hub, outro) | 1.5, +0.5 when an NPC greets the player |
| skill check | 2 |
| fight | 5, +1 per enemy beyond the second (at most +2) |
| intimate beat | 4 |
| branch decision | 1 |
| moral roll | 0.5 |

The numbers are heuristics: they come from walking the hand-authored chapters, not from timing players. When the outline's estimate is below the target, Studio expands it without removing or reordering the author's beats:

1. every non-final beat without a check gets one (+2 minutes each);
2. optional side quests (支线) are added after main beats, set at the outline's own locations and given to its own NPCs. Each has two checks (the second with a moral die), and every second one ends in a fight against enemies the outline already uses.

Intimate beats are never invented, because they need a partner the author chose. The beat sheet saved with the pack is the author's own; the expansion is re-applied on every generate, so it stays deterministic. The export reports the estimate (`playtime estimate=… target=…` in the CLI, 「预计约 N 分钟 / 目标 M 分钟」 in the UI). If the pack is still below its target, the export fails with a `playtime:` error.

## Outline grammar

A Markdown file with front matter lines (`pack_id`, `version`, `chapter`, `level`, `party_size`, `tone`, `themes`, `language`), then one `## [kind] Title` heading per beat. Beat kinds: `intro`, `hook`, `recruit`, `side`, `climax`, `outro` and the others in `BEAT_KINDS`. Inside a beat, inline tags take `@tag(a, b, key=value; key2: value2)`:

| Tag | Meaning |
| --- | --- |
| `@loc(Name:id, interior, in=parent)` | location |
| `@npc(Name:id, ancestry, role, age=N)` / `@companion(Name:id, class=…, leaning=heroic, age=N)` | characters; every character must be 18 or older. Add `existing` (`@companion(布洛姆:brom, existing)`) for someone met in an earlier chapter: no recruit scene or recruit choice |
| `@faction(Name:id, favours=heroic\|evil)` | reputation faction |
| `@check(skill DC12 \| easy/medium/hard, label=…, good=…, evil=…)` | Story skill check (runtime adds +10 so teen DCs rarely fail), optionally with moral-die weights |
| `@fight(…)` / `@encounter(…)` | combat |
| `@branch(title=…; heroic: …; evil/chaotic: …)` | exclusive heroic/evil choice (alignment tags after `/`) |
| `@path(heroic\|evil)` | beat that only opens on that path |
| `@variant(heroic: …; evil: …)` | path-specific summary |
| `@moral(d6, good=2, grey=2, evil=2)` | moral modifier die beside the beat's checks |
| `@nsfw(tags; with=Name; mechanic=choice\|check\|contest; intensity=1-5; framing=warm\|dark)` | consensual adult beat |
| `@requires(flag, !flag, flag=value, flag!=value, party:id)` / `@if(…)` | flag gate on the whole beat: its map hotspot opens only when every term holds, and the beat leaves the main chain so an unmet gate never blocks the chapter |
| `requires=…` on `@check`, `@fight`, `@nsfw` | flag gate on one piece of a beat (terms joined by spaces or `&`). A gated check is hidden until it holds. A gated fight is skipped by everyone else. A gated adult beat stays visible but locked, like path locks |
| `@variant(lyria_lover: …; chapter2_ending=hero: …; heroic&wren_left: …)` | flag variants of the beat's opening; they win over plain path variants |
| `@flag(id)`, `@optional`, `@tone(…)`, `@note(…)`, `@wrap` | misc; `@wrap` marks the chapter wrap-up beat (injected on generate if missing) |

A plain prose outline or a JSON beat sheet also works; the analyzer fills in gaps and reports warnings.

A gate on a flag that nothing in the pack sets, and that isn't carried from a previous chapter, raises a `flag_never_set` warning: that gate never opens. This usually means a typo, or a missing `carry_flags:` entry.

### Chapter chaining

Front matter `continues: ../ch01_elven_border_tavern` (a runtime pack folder, relative to the outline) makes the chapter a sequel. Optional `carry_characters:`, `carry_flags:` and `carry_party:` list ids to carry; by default the PC, every companion, every flag in the previous `start.flags` and its starting party are carried.

- **Characters.** Carried characters join the beat sheet as `existing`. Beats can name them (`@companion(葳恩)`, `@nsfw(…; with=布洛姆·霍尔特)`) without declaring them, and they never get a recruit scene. Their previous runtime records are compiled in verbatim, so the pack stays standalone.
- **Flags and party.** Carried flags keep the previous pack's defaults (`scope: "campaign"`). The runtime manifest gets `start.party` and `start.carry {from_pack, flags, characters}`, the same shape `tools/pack-common/chain.mjs` writes.
- **Studio-built parents.** Studio packs list every flag in `start.flags`, defaults included, so a later Studio chapter can carry them.
- **Where the parent comes from.** `npm run pack` resolves `continues:` from disk. In the web UI, drop the previous chapter's runtime folder first (it loads as 上一章), then analyze the outline. Without the parent, the analyzer warns and nothing is carried.
- **Variety across chapters.** A chained chapter reads every earlier chapter (following `start.carry.from_pack` back to the first). Its pooled lines, approach labels, reactions and intimate titles skip wording those chapters already used, and a hub with several kinds of play gets an order no earlier beat had. For chapters built back to back without `continues:`, pass `--after <pack dir>` (repeatable). The style report then flags lines, scene openers (names masked) and runs of three or more beat shapes that repeat an earlier chapter. What remains is usually the outline's own text.

### Adult content rules

- Everything is consensual: intimate nodes carry `consent: true`. The analyzer drops non-consent tags such as `captive` or `forced`, along with any `consent=` value other than consensual, and warns.
- Evil paths use non-sexual villainy plus dark-but-consensual framing (`manipulation`, `corruption`, `power_play`, `leverage`, `bargain`, `temptation`). Dark beats are gated to the evil path and must carry alignment and reputation consequences.
- Every intimate beat keeps full player choice. The player can always propose (`role: "accept"`), and a check plus the NPC's reaction decides the result. The player can also refuse, which has consequences (`role: "refuse"`), or take a non-sexual alternate path (`role: "alternate"`). Locked proposals stay visible (`show_locked`). Both the schema and the validators enforce this.

### Intimate-prose QA additions

`export/intimate-qa.ts` (the zh export gate from #52) also runs the intimate-prose screen in `core/intimate-screen.ts#screenIntimate` on every adult beat, whoever wrote it. The writer applies the same screen to model candidates, so a hollow Grok reply falls back to the next candidate or the stub. Errors block zh exports and are warnings for other languages; warnings go to the style notes.

| Rule | Blocks | What it catches |
|---|---|---|
| `thin` | yes | Success prose no finer than a CG caption. Text-only beats (no selected CG) need ≥ 90 characters, ≥ 3 sentences and ≥ 3 senses (touch, light, sound, smell, taste). Beats with a CG need ≥ 50 characters, 2 sentences and 2 senses, must run 20+ characters past the CG caption, and must add a sense it lacks. |
| `cliche` | yes | Stock romance metaphors on top of #52's AI-speak list: 如潮水, 触电, 融化, 欲火, 情不自禁, 小鹿乱撞… (`CLICHES_ZH`) |
| `exposition` | yes | Telling instead of showing: 你感到很幸福, 气氛变得暧昧, 共度良宵, 一切尽在不言中 |
| `success_template` | half the prose shared, or one sentence in 4+ beats | One success template reused across partners (character and location names masked). A sentence shared by 2–3 beats only warns. |
| `veiled` | yes | Fade-out euphemism: 后来的事, 想不起顺序, 尽了兴, 一夜过去 |
| `crude` | yes | Slang that is not the literary register: 鸡巴, 肉棒, 小穴, 浪叫… |
| `unclear` | yes | Success prose that never names the act (need ≥2 literary body/act tokens: 乳房, 腿间, 进入, 抽送, 高潮…) |
| `male_partner` | yes | Intimate participant whose pronouns are male (he/him/他). Romance is female-only. |
| `consent_cue`, `name_repeat` | no | Text-only prose that never shows the partner asking or waiting; a name repeated 4+ times in one scene |

The stub builds success prose from a setting, the partner's ask (`i18n/intimate-prose.ts`, one pool per scene kind), #52's core line, and an aftermath. Each part is picked least-used with names masked, and the aftermath is the first that clears the text-only floor.

## Pack output

`compile.ts` maps the IR onto runtime collections:

- **Flow.** The first scene is `chapter.entry_node`. Every later scene is a map hotspot, unlocked by the previous main beat's flag and gated by path. Scenes end with `next: ""`, which returns the player to the map. The final main scene ends on an `end` node.
- **Morality.** The `good_evil` and `law_chaos` alignment axes and `rep_<faction>` all run on ±100. Branch choices compile to `exclusive` groups. Moral-die weights compile to named band tables `w{good}_{grey}_{evil}_{die}` in `manifest.moral_tables`, fitted to the runtime's signed die. The runtime adds `trunc(alignment / 25)` to the roll.
- **Studio state.** `_studio/model.json` holds the editable IR and `_studio/beat_sheet.json` the analyzed outline. `_studio/arcs.json` is the character-arc board (crossings and overlaps) for the arc-board UI; `_studio/storybook.json` is protagonist-POV stage intros for the storybook log. The runtime and `validate_pack.py` ignore `_studio/`. Generated packs also set `chapters[].wrap_node` to the wrap beat's end node.
- **Character arcs.** Generation is arranged on named character arcs. A beat with two named characters is a crossing; the board lists pairwise overlaps. Writer prompts receive the arc recap for the current beat.
- **Chapter wrap.** Every generated pack has a wrap beat (`wrap: true` on a resolution). If the outline omits one, the pipeline injects it after the last beat (playtime scaling treats it as last). The wrap scene recaps arcs from the PC's POV, then ends.
- **Storybook intros.** Each NPC and companion gets `characters[].storybook` stages `meet` / `party` / `climax` / `wrap`, second person (你), gated on beat-done / recruited flags so later stages do not spoil.

Romance and erotic partners are adult women only. Intimate success prose must name the act (literary, not a fade-out, not crude slang).

### Hand edits

Edit text in `_studio/model.json` (or in the web UI's **正文** editor), not in `nodes.json`: the runtime files are rebuilt from the model on every export. Every generated record carries `provenance.hash`, a hash of its content. A record whose content no longer matches it, or that has `provenance.edited: true`, counts as hand-edited. The next generate keeps it whole under the same id (scene, check, character, adult beat, location...), marks it `edited: true` for good, and regenerates everything around it. The model is not called again for a kept record. If an outline change means nothing generates that id any more, the CLI warns that the edit was dropped. To recompile right after editing, without touching anything else, use `npm run pack -- --model <pack dir>`.
- **Art.** `art/art_slots.json` (`ero-game.art_slots/1`) is merged append-only, so artist edits survive regeneration. Slot ids are `<subject>.<type>[.<variant>]`.
- **Attribution.** `ATTRIBUTION.md` is a copy of the repo-root SRD 5.1 notice. The root file is canonical.

Some IR constructs have no exact runtime equivalent. The compiler emits the closest match and lists a note: switch nodes, contest checks, conditional advantage, crits, `stat_bonus`, moral-die shifts, numeric flag comparisons and flag `add`.

## Hand-authored chapters (`packs/<id>/studio/`)

Chapters written by hand (format `ero-pack`, compiled by `tools/pack-export`) can be opened in Studio. `src/import/studio-sources.ts` maps the tree onto the beat sheet:

- beats keep their order, path (`hero`/`villain` become `heroic`/`evil`) and required flag;
- checks go to the beat whose moral die names them, otherwise to the first beat of their scene;
- adult beats go to the beat on the same path in their scene;
- tutorial encounters become fights, and the chapter's hero/villain split becomes an exclusive branch on its hook beat;
- factions come from `manifest.chapter.factions` (role `town` favours heroic, `underworld` evil) and from characters' `faction`;
- `manifest.continues` is followed: the previous chapter's runtime pack (`continues.studio` + `/..`) supplies the carried companions and flags, marked `existing`. A recruit beat with nobody new to recruit becomes a side beat. `npm run import` reads the parent from disk. In the web UI, drop the whole `packs/` folder; the latest chapter (the one no other tree continues) is imported.

The same consent screen as outlines applies, so non-consent tags are dropped. Tags that need an author's review (`predatory`, `deception`, `overwhelm`, ...) raise a warning.

Only beat-level intent is imported. Authored scene prose stays in `scenes/*.json`, and `tools/pack-export` remains its compiler, so regenerating from the sheet produces Studio's stub prose rather than the authored scenes.

## Generators

`src/generators/contracts.ts` defines one slot per content kind (world, characters, scene, mechanics, moral tables, prompts). The deterministic stubs in `generators/stub/` are the default. Studio generates several candidates per slot, rejects any that fail the IR schemas or the content screens, and keeps the best by `scoring/scorers.ts` (rules, coherence, playability, repetition, adult-beat variety, pack language, cast fit). If every candidate fails, the stub fills the slot.

## Real AI (LLM) generation

Studio reads exactly three environment variables, and no Cursor or cloud-agent credentials:

| 变量 | 作用 | 默认值 |
| --- | --- | --- |
| `STUDIO_LLM_API_KEY` | 模型服务的密钥（唯一的机密，只从环境变量或 App Secrets 读取，绝不写进代码） | 无 |
| `STUDIO_LLM_BASE_URL` | OpenAI 兼容的 `/v1` 接口地址 | `https://api.x.ai/v1`（xAI Grok） |
| `STUDIO_LLM_MODEL` | 模型名 | `grok-4-1-fast-non-reasoning` |

只设 `STUDIO_LLM_API_KEY` 即可使用 Grok；设了另外两个变量就会覆盖默认值。任何 OpenAI 兼容的 `/chat/completions` 服务都能用（OpenAI、DeepSeek、通义千问/DashScope、OpenRouter、本地 Ollama 或 vLLM；本地服务可以不设密钥）。

**网页版（已发布的 Studio）。** 浏览器从不接触密钥：页面调用应用自己的 `api/llm` 接口，接口先核验 Cursor 登录身份，再用服务器上的 `STUDIO_LLM_*` 转发给模型，并限制每人每小时的调用次数。在 Cursor 控制台 **Apps → App Secrets**（<https://cursor.com/dashboard/apps/security/secrets>）为本应用添加 `STUDIO_LLM_API_KEY`，无需重新发布。之后顶栏「生成方式」里的「AI 模型」就会亮起。没有密钥时只能用「离线模板」。

**命令行 / 云端 worker。** 在运行 CLI 的环境里设置同名变量（云端 agent 在 Cursor 控制台的环境 Secrets 里添加 `STUDIO_LLM_API_KEY`）：

```sh
export STUDIO_LLM_API_KEY=...                           # required
# export STUDIO_LLM_BASE_URL=https://api.example.com/v1 # optional override
# export STUDIO_LLM_MODEL=your-model                    # optional override
npm run pack -- --outline my-outline.md --llm env --analyzer llm --out out/my_pack --record out/my_pack.llm.json
npm run pack -- --outline my-outline.md --llm out/my_pack.llm.json --analyzer llm --out out/my_pack   # offline replay
```

What the model does, and what stays rules-only:

- **Outline analyzer** (`analyzer/llm.ts`): a prose outline in any language becomes a beat sheet with key points, cast (with grey or evil companion leanings), checks, moral-die weights, adult beats and extra art requests. The reply is sanitized: ids become slugs, dangling references are dropped, ages are clamped to adult, and adult-beat tags go through the same consent screen as hand-written outlines. Structured `@tag` outlines keep the deterministic parser.
- **Writer** (`generators/writer.ts`) for locations, branches, checks, adult beats and scenes. The stub builds structure: ids, choices and their `role`, refuse consequences, stat deltas, checks and routing. The model then writes every prose field (in zh-CN when the pack language is Chinese), using the story so far, cast facts, the beat's key points and the locked rules. Because structure never comes from the model, consent, full accept/refuse/alternate choice, refuse effects and stat deltas hold by construction. Text is screened for minors, coercion inside adult beats, an elf protagonist, missing fields and wrong language; a hit rejects only that candidate. The written text replaces the draft as a plain string.
- **Negative guidance and auto-rewrite** (`llm/prose-guide.ts`). Every writer prompt lists the banned phrasing the screens reject, grouped as stock metaphors, web-novel clichés, abstract big words, feelings in place of actions, and summaries. The list combines `llm/screen.ts`'s AI-speak, the intimate clichés and exposition rules, and `tools/prose-qa/intimate.mjs`'s list. It comes with three bad → good Chinese exemplars. When a reply fails a prose screen, the writer sends only the failing paths back with each violation and a fix hint (「删掉套话，换成具体动作、声音或物件」), for at most 2 rounds (`write:<slot>#c0/fix1`, `/fix2` in recordings). Safety hits (minors, coercion, an elf protagonist) are never rewritten; they reject the candidate. Fixed violations and candidates still failing after the last round are listed as `writer:` lines in the style report (CLI and web UI).
- **Draft novelty.** The stub draft is a skeleton, and the prompt says so. The `novelty` scorer (`scoring/scorers.ts`) measures the share of a candidate's narration and outcome text, by characters, that is a near-copy of its draft (CJK bigram Jaccard ≥ 0.8). A candidate that copied half or more scores 0, so a rewritten candidate beats one that handed the draft back. Outcome lines are asked for 2–3 sentences with a detail anchored in the scene. `test/live-replay.test.ts` replays the live Grok run in `evals/live/grok-30m-run1/` and checks that the rewritten candidates win.
- **Character generator** (`generators/character.ts`) for NPCs and companions: ability spread (standard array or 27-point buy), skills, background, alignment (companions may be grey or evil unless the outline fixes a leaning), voice, bio, banter, and an English `appearance` that feeds art prompts. HP, AC and attack bonuses are recomputed from the chosen scores.
- Encounters, creatures and art slots stay on the 5e rules engine.

Every prompt carries the locked writing rules (`llm/rules.ts#STYLE_RULES_ZH`): Simplified Chinese; imagery and a speaking voice; no 「你来到……然后……」 itinerary narration; every choice states a stance; check success and failure describe concrete consequences, never 「检定成功」 or "check succeeds". `llm/screen.ts#screenStyle` rejects candidates that break the checkable parts. The stub follows the same rules: check results name what changed (relationships, reputation, a status) without quoting the choice back, check choices default to a stanced action (「好言相劝，说动对方」), and hub prompts, exits, outros, moral-die lines and intimate outcomes rotate per beat. A beat's moral roll gets its own prompt, leaning with the beat's stance and naming its NPC or place, instead of a fixed 「你的心更偏向哪一边？」. Check consequences are written per kind of action (talk, read people, sneak, force, know, notice). Moral-die rows and intimate outcomes take the wording the pack has used least, compared with character and place names masked out, so 「X 点了点头」 and 「Y 点了点头」 count as one wording. Intimate refuse and alternate choices fit what the scene is about (a deal, a temptation, play, tenderness, touch): 「把契约推回去」 and 「只谈生意」 for a bargain, 「把递来的杯子轻轻推开」 and 「陪对方在窗边说说话」 for a temptation. A partner's second beat never repeats the first one's wording. Rotating lines (exits, hub prompts, outros, greetings, check consequences) skip wording an earlier scene already uses, so no two beats share an exit. Exits name the beat's NPC when there is one. Intimate titles are tag-specific and never reuse another partner's template (「陪布洛姆把旧伤说出口」 next to 「在灯塔顶上陪赛琳守夜」, not 「与X共度良宵」 twice). The accept choice is the PC's move, not the title again. Path switches show a line per route (the PC recalls the path they took; a path-locked fight offers 「握紧兵刃…」 or a way around it) instead of 「继续」. Every export also runs the rules over the whole model, whoever wrote it (`export/style-report.ts`): itinerary narration, generic results, stance-less choices and any line repeated 3+ times are listed as `style:` warnings in the CLI and the web UI. They never block the export; the eval fixtures require zero.

**Language.** Studio defaults to zh-CN: generator output, placeholder text and UI labels are Simplified Chinese. Set `language: en` in the outline front matter for an English pack, and `pc_name:` to name the protagonist. For zh packs, export fails on any Latin word in a player-visible string (`export/language-gate.ts`, the same rule as `tools/pack-export`); dice notation such as `2d4+2` is the only exception, and check tags read 「[说服·难度12]」. Author notes in beat summaries are cleaned before they become narration, with an analyzer warning for each removal: id lists like 「（hero_lantern_restored / hero_pyrrhic）」 are dropped, `DC14` becomes 「难度14」, and other Latin words are removed. ASCII spaces around Chinese text (「在 @loc(渡口税馆) ，」) are removed too.

Recordings (`llm/recorded.ts`) store one reply per call key (`write:scene:<id>#c1`) with the prompt's SHA-256, so CI replays builds offline and reports prompt drift. `npm run llm -- record|rehash|requests --fixture evals/fixtures/<name>` re-records a fixture against a live model, refreshes hashes after a deliberate prompt change, or dumps every prompt for review.

`evals/fixtures/llm-zh-mini` is a zh-CN prose outline with a hand-written recording. It includes deliberately bad candidates (coercive wording in an adult beat, an English line, an elf protagonist) that the eval requires to be rejected, and a scene where cast-fit scoring has to pick the second candidate.

## Layout

```
src/analyzer/    outline → beat sheet
src/pipeline/    plan + run (seeded RNG, candidate scoring)
src/generators/  slot contracts, stubs, LLM writer / character / record adapters
src/llm/         providers (OpenAI-compatible, recorded), locked rules, text screens
src/ir/          Studio model types, IR schemas, IR validator
src/runtime/     runtime pack types, compiler, validator port
src/export/      file layout, art merge, zip
src/eval/        fixture harness
evals/           fixtures (outline + config with fixed seeds) and expected snapshots
```
