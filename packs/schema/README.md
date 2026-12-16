# Content pack format v0.1 (provisional)

Shared contract between the Studio exporter and the Godot runtime. JSON Schema: [`content-pack.schema.json`](content-pack.schema.json) (game data), [`art-slots.schema.json`](art-slots.schema.json) (art, see [`docs/art-slots.md`](../../docs/art-slots.md)) and [`audio-slots.schema.json`](audio-slots.schema.json) (audio, see [`docs/audio-slots.md`](../../docs/audio-slots.md)). The runtime validator (`runtime/scripts/pack/pack_validator.gd`) adds cross-reference checks and the hard constraints below.

Validate structure: `python3 packs/schema/validate_pack.py packs runtime/packs`

## Layout

```
packs/<pack_id>/
  manifest.json          # schema_version, id, version, title, adult_only, entry, start, content[], factions, moral tables; optional flow (adv|hub) and campaign {id, title, role}
  characters.json        # any file listed in manifest.content; each may hold any collection
  chapters.json
  nodes.json
  encounters.json
  items.json
  art/art_slots.json     # art slot manifest + images
  audio/audio_slots.json # audio slots + scene hooks (docs/audio-slots.md), audio/CREDITS.md, bgm/ ambience/ sfx/
  ATTRIBUTION.md         # copy of the repo-root SRD 5.1 notice (the root file is canonical)
  _studio/               # Studio working state. The validator ignores it. Runtime journal reads `_studio/storybook.json`.
```

`manifest.build` (optional) records provenance for generated packs: `{tool, tool_version, seed, generators, source_sha256}`.

Collections, merged in order (manifest inline first): `characters`, `chapters`, `nodes`, `encounters`, `items`, `rules_entries`, `factions`, `classes`, `shops`. A pack can also be a single JSON file or a zip with `manifest.json` at its root.

## Hard constraints (runtime rejects the pack)

- `adult_only: true`; every `pc` / `companion` / `npc` has `age >= 18`
- PC `ancestry` is `human` or `tiefling_bloodline`, with `appearance: "human"`
- intimate nodes: `consent: true`, at least 2 adult participants, `tags`, and at least one numeric effect; at least 2 choices, each with `role` `accept` / `refuse` / `alternate` (accept, refuse and alternate all required; refuse has no `requires` or roll and never routes into an intimate node, even through forced single-path or `switch` nodes)
- every node, encounter, item, companion, faction, moral table and wiki reference resolves
- selected character art is `adult_verified: true`

## Intimate beats keep full player choice

Each intimate beat offers at least an `role: "accept"` choice (the proposal; its check and the NPC's reaction decide the outcome), an `role: "refuse"` choice with consequence `effects`, and an `role: "alternate"` non-sexual path. Never hide the proposal because a check might fail; show it locked instead. Refuse is always available (no `requires`, check or moral roll) and never routes into an intimate node. Aftermath nodes that only continue the scene are `dialogue`, not `intimate`. `content-pack.schema.json` enforces it: intimate nodes need at least 3 choices containing an accept, a refuse with non-empty `effects`, and an alternate.

## Journal storybook

The in-game 故事书 reads protagonist-POV intros, second person (`你`), changing by story stage. Highest matching stage wins (`meet` → `party` → `climax` → `wrap`). Unmet stages stay hidden.

1. `characters[].storybook` — compiled `{stage, text, requires}` (`requires` is the runtime requirement array).
2. `_studio/storybook.json` (`ero-studio.storybook/1`) when a character has no compiled `storybook`. Sidecar intros may still use IR `{flag, eq}` conditions; the runtime maps those to flag requirements.
3. Optional `chapters[].journal.portraits` / `characters[].story_stages` (`{id?, flag?, kind?, pov, requires?}`) for hand-authored extras.

Packs may omit all of the above: the runtime then derives a memory from party status, visible bond titles, and dialogue the player already heard — never from `bio` or unseen nodes.

## Nodes

`manifest.combat`: `"lite"` | `"full"` (default **full**). 银枝 demo packs omit the field and keep full SRD combat. 暗红王座 packs set `"lite"`. An encounter may override with its own `combat` field.

`manifest.flow`: `adv` | `hub` (default `hub`). `adv` plays a linear script with portraits and backgrounds and never opens the destination hub. `hub` is the 银枝 demo. `manifest.campaign`: `{id, title, role: main|demo}` lists the pack on the title campaign switch (`main` is 新游戏).

`type`: `dialogue` | `check` | `moral` | `combat` | `intimate` | `rest` | `end` | `switch` | `shop`. A `switch` node shows no UI: the first of its `cases: [{requires, next}]` whose requirements pass picks the next node, otherwise its own `next`. Choices carry `requires`, `effects`, `next`, an optional `check` with `on_success` / `on_failure` (and optional `on_crit_success` / `on_crit_failure`) outcomes, optional `moral` + `moral_branches`, `exclusive` (mutually exclusive group, needs `id`), `stamina_cost`, `price` + `discounts` (see Shops) and `role` (`accept` | `refuse` | `alternate`, required on intimate nodes). `next: ""` returns to the chapter hub of destinations on `flow: hub` packs (scene/hub flow; there is no walkable overworld). ADV packs must chain `next` until a `type: end` wrap; empty next is a dead end. Text may use `{pc}` and `{<character_id>}` placeholders.

`rest_gate: true` on a dialogue/rest pause injects an extra `进入幕间` choice when the chapter has `intermission` or the pack is `flow: adv`. Leaving 幕间 resumes `next`. Skipping 幕间 never writes plot flags.

## 幕间 (`chapters[].intermission`)

Separate screen from the ADV dialogue box. Background is `cg` if present, else `scene_bg`. Slots: 休憩, 战备, 养成, 商店, 密谈 (female companions), 情事 (all erotic + 侍奉), 小剧场. Catalog rows point at pack nodes (`talks` / `erotic` / `skits`). Erotic rows take `kinds` from the intimate-module set plus `service` (侍奉). Each (partner, kinds, setting) combo may appear once per chapter. Catalog nodes may only set `_im*` flags plus charm/stamina/relationship; they must not recruit, fight, end the chapter, or write Drive plot flags. 银枝 packs omit this block and stay hub-only.

`type: end` must include `wrap`: `{ recap, closed[{id,status,summary}], continuing[{id,summary}], handoff }`. Recap what this ending settled, close open beats (`resolved` | `failed` | `abandoned`) or list them as `continuing`, then `handoff` to the next chapter's opening. `chapters[].wrap_node` names that end node (Studio emits it from the wrap beat). Pack-lint and `pack_validator.gd` reject a chapter_complete / type=end node without wrap.

Combat nodes take `on_victory`, `on_defeat` (add `injury: false` to skip the default Injured penalty) and optional `on_yield`. Only PC death is game over; see `docs/runtime/rules-house.md`.

Checks: `{skill | ability | save, dc, actor: pc|party_best|<id>, target: <npc for social bonuses>, advantage, group, passive, moral}`. A DC can be a number or an SRD name (`easy`, `medium`, `hard`...). Optional extras:

- `contest: {opponent, skill | ability}`: a story contest against a pack character. The actor gets the +10 story floor; the opponent does not. The actor must beat the opponent's total, a tie goes to the opponent, and `dc` is ignored. A story natural 20 always wins; a story natural 1 always loses. Can't be combined with `save`, `group` or `passive`.
- `advantage_if` / `disadvantage_if`: requirement lists; when all pass, the roll gets (dis)advantage, shown with `advantage_label` / `disadvantage_label`.
- `stat_bonus: [stat, ...]`: ability ids add their modifier, `charm` adds the charm bonus (it is already part of every CHA check, so it isn't added twice there), other stats add stat/20 capped at ±3.
- Story checks (house rule): scene skill checks, saves, group and passive checks add 剧情加值 +10, then compare to `dc`. Natural 1 always fails; natural 20 always succeeds. Combat attacks and in-fight saves stay SRD (no floor).
- Crits (house rule): a natural 20 uses `on_crit_success` and a natural 1 uses `on_crit_failure`, when present; otherwise the normal outcome applies.

Moral die config also takes `alignment_bias: false` (skip alignment/25) and `shifts: [{requires, shift, label}]` (added to the moral total when requires pass).

Requirement `{kind: "flag", flag, op, value}` compares a flag numerically (unset/false = 0, true = 1; string flags never match). Effect `{kind: "flag", flag, add: n}` uses the flag as a counter.


## Shops and rewards

A `shop` node names a pack shop: `{"type": "shop", "shop": "<shop id>", "speaker", "text", "next"}`. It offers 交易 (opens the shop screen; the runner stays on the node) followed by the node's own `choices`, or 离开 → `next` when it has none.

```json
"shops": [{
  "id": "faelwen_counter", "name": "菲尔温的柜台", "keeper": "faelwen",
  "faction": "lantern_leaf", "prefers": "good", "markup": 1.0, "sell_rate": 0.5, "buys": true,
  "stock": [
    {"item": "potion_healing", "count": 4},
    {"item": "silk_rope"},
    {"item": "leafweave_cloak", "count": 1, "price": 150,
     "requires": [{"kind": "reputation", "faction": "lantern_leaf", "value": 20}], "locked_text": "需要常客的信任（声望 ≥ 20）"}
  ]
}]
```

- Buy price = (`price` or the item's `value`) × `markup` × price factor, at least 1. Sell price = `value` × `sell_rate` ÷ price factor, rounded down.
- Price factor: reputation with `faction` moves it ±20% at ±60. `prefers: good|evil`: a PC on the same side (good_evil ≥ 25 / ≤ −25) gets −10%, the other side pays +25%. Clamped to 0.5–2.0. The shop screen lists every part in zh-CN.
- Stock `count` omitted = unlimited. Remaining stock is saved with the run (`flags._shop_stock`); items the player sells go on the shelf and can be bought back.
- Gates: stock entries and items take `requires` (any requirement kind, including class gates) and `locked_text`; locked goods stay listed with the reason unless `hidden_if_locked`. Items with `sellable: false` (or value 0) are never offered for sale.

Big payouts use the `reward` effect (anywhere effects go: node `effects`, choice outcomes, `on_victory`, encounter `rewards`): `{"kind": "reward", "tier": "major", "label": "荆棘咒术师的悬赏", "gold": 120, "xp": 300, "items": {"hexer_charm": 1}}`. It logs one line headed 【重赏】 (`tier: major`) or 【奖励】, plus a line per party member who levels up. **Every chapter needs at least one `tier: major` reward behind a hard check or fight**; the runtime validator warns when a pack has none.

XP from `xp` effects, rewards and encounter `xp` levels the party on SRD thresholds; level-ups are announced in the log and the top bar shows level and progress.

Studio packs (`packs/<id>/studio`) author the same things in camelCase and the exporter converts them: `shops` sits next to `items` in the Studio `items.json` (`sellRate`, stock `lockedText`, stock `hidden` → `hidden_if_locked`; `faction: "town" | "underworld"` maps to the chapter's faction ids); items take `sellable`, `requires` (Studio conditions) and `lockedText`; a node gets `"shop": "<shop id>"`; rewards are `{"op": "reward", "tier": "major", "label", "gold", "xp", "items"}`. `pack-lint` warns when a chapter has no major reward.

## Effects

`stat` (charm, stamina, stamina_max, hp, max_hp, temp_hp), `ability`, `reward` (see above), `modifier` (key: `check.all|check.<ab>|skill.<skill>|save.all|save.<ab>|attack|damage|ac|initiative|moral|moral.<axis>`; numeric `value` or `mode: adv|dis`; `duration`: permanent | long_rest | short_rest | encounter | scene; optional `uses`), `remove_modifier`, `condition`, `heal`, `damage`, `flag` (`value`, or `add` as a counter; `add` with a `label` is a visible counter that prints 「label ±n（现为 total）」), `relationship`, `item`, `gold`, `xp` (both take optional `bonuses`, see Rewards), `recruit`, `dismiss`, `rest`, `journal`, `alignment`, `reputation`, `exclusive`, `if`, `learn_skill` (`{skill, target}`: learn a class skill permanently, ignoring class and tendency), `injury` (`{target, value: 1, label, duration: long_rest}`: −value to checks and attacks).

Targets: `pc` (default), `party`, `companions`, or a character id.

## Requirements

`flag`, `not_flag`, `stat`, `relationship`, `item`, `gold`, `in_party`, `not_in_party`, `seen`, `any`, `not`, `alignment`, `reputation`, `exclusive_open`, `exclusive_is`, `class` (`{class, level?, current?}`), `track` (`{track: good|neutral|evil}`, the character's current tendency), `learned_skill` (`{skill}`). Comparisons use `op` (`>=` default). Unmet class / track / skill requirements show the choice locked with a generated reason.

## Classes

Simplified class building: [`docs/runtime/class-system.md`](../../docs/runtime/class-system.md). Characters take `class` + `level` and optionally `class_levels`, `current_class`, `learned_skills` and `alignment_track` (`auto` | `pc` | `good` | `neutral` | `evil`). The default class catalog is `runtime/data/classes.json`; a pack's top-level `classes` collection adds or overrides classes by id. Learned skills are permanent. A class's optional `start` block (hit die, proficiencies, armor, weapons, role, suggested 27-point spread) offers it on the new-game creation screen; see [`docs/runtime/character-creation.md`](../../docs/runtime/character-creation.md).

## Rewards and shops

- Gold / XP gains (`gold` with positive `delta`, `xp`) take optional `bonuses: [{requires, delta, label}]`: each bonus whose requirements pass adds a flat amount. PC modifiers `reward.gold` / `reward.xp` then add a percent of the base (class skills grant them). Losses are never scaled. The journal line names every bonus, e.g. 「金币 +30（掠夺凶威 +5）」.
- A choice with `price: n` is a purchase: it is locked while gold < price (「需要 n 金币」), the label shows 「[n 金]」, and taking it spends the gold before its effects run. `discounts: [{requires, delta, label}]` lowers the price when their requirements pass (never below 0; the label shows the original price). Gate goods by class / tendency / skill with the choice's normal `requires` (plus `hidden_if_locked` to keep them off the shelf).
- Items with `use` (`heal`, `modifiers`, `action`) are usable in combat.

## Art references

Characters may set `art: {portrait|bust|full: "<slot id>"}`. When it is omitted, the runtime uses `<character id>.<type>`. Chapter `map.background` and node `portrait` / `background` are slot ids too. Never use file paths.

## Versioning

`schema_version` is `0.1.x`. The runtime accepts any `0.1.*` and rejects other majors and minors. Additive fields bump the patch; breaking changes bump the minor until 1.0.

## Audio references

Game data never names audio. `audio/audio_slots.json` maps moments to slot ids through `hooks` (`title`, `map`, `node`, `background`, `combat`, `intimate`, `ui`); a node with no matching hook keeps the current music. Files need a redistributable `license` (CC0-1.0, CC-BY-4.0, CC-BY-3.0, OGA-BY-3.0 or original). See [`docs/audio-slots.md`](../../docs/audio-slots.md).
