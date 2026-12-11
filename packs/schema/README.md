# Content pack format v0.1 (provisional)

Shared contract between the Studio exporter and the Godot runtime. JSON Schema: [`content-pack.schema.json`](content-pack.schema.json) (game data) and [`art-slots.schema.json`](art-slots.schema.json) (art, see [`docs/art-slots.md`](../../docs/art-slots.md)). The runtime validator (`runtime/scripts/pack/pack_validator.gd`) adds cross-reference checks and the hard constraints below.

Validate structure: `python3 packs/schema/validate_pack.py packs runtime/packs`

## Layout

```
packs/<pack_id>/
  manifest.json          # schema_version, id, version, title, adult_only, entry, start, content[], factions, moral tables
  characters.json        # any file listed in manifest.content; each may hold any collection
  chapters.json
  nodes.json
  encounters.json
  items.json
  art/art_slots.json     # art slot manifest + images
```

Collections, merged in order (manifest inline first): `characters`, `chapters`, `nodes`, `encounters`, `items`, `rules_entries`, `factions`. A pack can also be a single JSON file or a zip with `manifest.json` at its root.

## Hard constraints (runtime rejects the pack)

- `adult_only: true`; every `pc` / `companion` / `npc` has `age >= 18`
- PC `ancestry` is `human` or `tiefling_bloodline`, with `appearance: "human"`
- intimate nodes: `consent: true`, at least 2 adult participants, `tags`, and at least one numeric effect
- every node, encounter, item, companion, faction, moral table and wiki reference resolves
- selected character art is `adult_verified: true`

## Nodes

`type`: `dialogue` | `check` | `moral` | `combat` | `intimate` | `rest` | `end`. Choices carry `requires`, `effects`, `next`, an optional `check` with `on_success` / `on_failure` outcomes, optional `moral` + `moral_branches`, `exclusive` (mutually exclusive group, needs `id`) and `stamina_cost`. Text may use `{pc}` and `{<character_id>}` placeholders.

Checks: `{skill | ability | save, dc, actor: pc|party_best|<id>, target: <npc for social bonuses>, advantage, group, passive, moral}`. A DC can be a number or an SRD name (`easy`, `medium`, `hard`...).

## Effects

`stat` (charm, stamina, stamina_max, hp, max_hp, temp_hp), `ability`, `modifier` (key: `check.all|check.<ab>|skill.<skill>|save.all|save.<ab>|attack|damage|ac|initiative|moral|moral.<axis>`; numeric `value` or `mode: adv|dis`; `duration`: permanent | long_rest | short_rest | encounter | scene; optional `uses`), `remove_modifier`, `condition`, `heal`, `damage`, `flag`, `relationship`, `item`, `gold`, `xp`, `recruit`, `dismiss`, `rest`, `journal`, `alignment`, `reputation`, `exclusive`, `if`.

Targets: `pc` (default), `party`, `companions`, or a character id.

## Requirements

`flag`, `not_flag`, `stat`, `relationship`, `item`, `gold`, `in_party`, `not_in_party`, `seen`, `any`, `not`, `alignment`, `reputation`, `exclusive_open`, `exclusive_is`. Comparisons use `op` (`>=` default).

## Art references

Characters may set `art: {portrait|bust|full: "<slot id>"}`. When it is omitted, the runtime uses `<character id>.<type>`. Chapter `map.background` and node `portrait` / `background` are slot ids too. Never use file paths.

## Versioning

`schema_version` is `0.1.x`. The runtime accepts any `0.1.*` and rejects other majors and minors. Additive fields bump the patch; breaking changes bump the minor until 1.0.
