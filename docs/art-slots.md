# Art Slot Contract

How packs declare, name and reference art. Style rules: [`art-bible.md`](art-bible.md).

## 中文摘要

本文规定内容包如何声明、命名和引用美术，以英文正文为准。§4 的提示词模板保持英文，供出图使用。玩家看到的名字一律用中文别名，即槽位的 `label` 字段。

**槽位类型**

| 类型 | 用途 | 规格 |
| --- | --- | --- |
| `portrait` 头像 | 对话框头像、队伍栏、存档 | 1:1，1024×1024 |
| `bust` 半身 | 对话立绘 | 3:4，1296×1728，头到腰 |
| `full` 全身 | 全身立绘、角色面板 | 3:4，1296×1728，头到脚 |
| `scene_bg` 背景 | 场景背景，画面中不出现人物 | 16:9，2560×1440 |
| `cg` 事件图 | 关键剧情、恋爱／成人剧情 | 16:9，2560×1440 |
| `ui` 界面 | 标题画面、对话框、状态图标、头像框 | 透明 PNG，图标 256×256 |
| `token` 战斗头像 | 队友与敌人的圆形战斗头像 | 256×256 透明 PNG，由头像自动生成 |
| `icon` 图标 | 物品图标、地图热点标记 | 256×256 透明 PNG |

**槽位 id 与文件名**

- 槽位 id：`<主体>.<类型>[.<变体>]`，例如 `lyria.portrait.smile`。不带变体的 id 表示该主体的默认图。
- 文件名：`<主体>__<类型>[__<变体>]__v<N>.<扩展名>`。
- 游戏数据只引用槽位 id，不写文件路径。
- 变体分三类：表情（平静、微笑、害羞、不满、难过、惊讶）、服装、时段（如 `night`）。

**缺图回退**：精确变体 → 默认变体 → 头像（仅 `token`）→ 全身图裁切 → 色块占位。运行时不会因缺图崩溃。

**CG 规则**：`suggestive`／`explicit` 必须标 `consent: true`，只画双方自愿的成年人。露骨版本是 `<剧情>.cg.explicit`。在露骨图通过审核前，它标为 `selected`，借用非露骨版的图片文件（`fallback_of` 指向非露骨版，`rating` 写实际显示的分级）。这样运行时不会出现空图。

**中文别名（`label`）**

- 角色、怪物、物品、地点的名字来自章节数据，写手改名后会自动跟进。
- CG 标题、界面元素等其余名字维护在 `art/labels.json`。
- 变体带后缀，例如 `莉瑞娅（微笑）`、`后台（完整版）`。

**流程工具**（§5）：`tools/art-pipeline/art.mjs`

| 命令 | 作用 |
| --- | --- |
| `status` | 查看待办 |
| `prompt` | 用本文模板渲染英文提示词 |
| `candidate` | 记录候选图 |
| `pick` | 入库：命名、写入清单、移除需求、写入中文名 |
| `token` | 生成战斗头像 |
| `labels` | 更新中文名 |
| `fallback` | 让未完成的露骨 CG 先借用非露骨版图片 |
| `check` | 校验，CI 运行 |

`key_sheet.py` 负责去掉绿幕并切分图标。

## 1. Slot types

| Type | Purpose | Aspect | Master size (px) | Framing | Background |
| --- | --- | --- | --- | --- | --- |
| `portrait` | Dialogue box face, party HUD, save slots | 1:1 | 1024×1024 (min 512) | Head + top of shoulders, face centered, eyes ~40% from top | Flat neutral or transparent |
| `bust` | Dialogue / VN standing-in-scene | 3:4 | 1296×1728 (min 768×1024; older picks 864×1152) | Head to waist, slight three-quarter view | Flat neutral or transparent |
| `full` | Full-body sprite, character sheet, party screen | 3:4 | 1296×1728 (min 768×1024; older picks 864×1152) | Head to toe, centered, ~5% margin | Flat neutral or transparent |
| `scene_bg` | Location background behind sprites | 16:9 | 2560×1440 target (older picks 1920×1080) | Eye-level, open floor in the center/foreground for sprites | Full scene, **no characters** |
| `cg` | Event CG for key story beats, including romance/NSFW beats | 16:9 | 2560×1440 (older picks 1920×1080) | Full illustration, characters in scene, fills the frame (no letterbox/pillarbox) | Full scene |
| `ui` | Title screen, dialogue frame, icons | any | Title 1920×1080 jpg; frames/icons transparent PNG (icons 256×256) | Frames carry `nine_slice` = [left, top, right, bottom] px, wide enough that every corner flourish sits in an unstretched corner piece; optional `content_inset` (same order) = text-safe padding clear of all ornaments (default: `nine_slice` + 12) and `name_plate` = [x, y, w, h] plate interior | Transparent (generated on #00FF00, keyed) |
| `token` | Round combat token for party members and enemies | 1:1 | 256×256 transparent PNG | Face disc inside a ring frame (`token_ring_party.ui` / `token_ring_enemy.ui`); built from the portrait | Transparent |
| `icon` | Inventory items and map hotspot markers | 1:1 | 256×256 transparent PNG | Object centered, ~10% margin | Transparent (generated on #00FF00, keyed) |

Dialogue `portrait` files stay square with a flat field (no baked circle or vignette). The runtime draws a rounded gold frame and fades the grey corners at display time.

Ids: `<item_id>.icon` for items (the `items.json` id), `hotspot_<kind>.icon`
for map hotspot markers (`npc`, `object`, `door`, plus `hostile`),
`<subject>.token` for combat tokens. HUD and stat icons stay `icon_<name>.ui`.

### CG variants

A romance beat's bare id (`sera_backroom.cg`) is the selected **non-explicit**
cut (`rating: suggestive`). The explicit cut is `<beat>.cg.explicit`. Until
explicit art passes the art-bible checklist, that slot is a **selected
fallback**: `art.mjs fallback <pack>` points it at the bare cut's file, copies
the bare cut's `rating`, and sets `fallback_of: "<beat>.cg"`. `check` requires a
fallback slot to share the named slot's file and skips its file-name rule. To
ship real explicit art, pick a new file into the slot and drop `fallback_of`.

### `ui` generation

Generate UI pieces on a solid `#00FF00` background, then key out only near-pure
green with a soft ramp and despill the edges. Icons may contain green (leaves,
potions), so never key all greens. Split icon sheets per cell into 256×256
transparent PNGs with a small margin. Ids: `icon_<name>.ui`,
`dialogue_frame.ui`, `title_screen.ui`.

### `cg` extra fields

| Field | Values | Rule |
| --- | --- | --- |
| `path` | `neutral` \| `heroic` \| `evil` | Which story path unlocks the CG |
| `rating` | `sfw` \| `suggestive` \| `explicit` | `suggestive` = clothed, flirtatious; `explicit` = sexual content |
| `cast` | list of subject ids | Every member must have an `adult_verified` sprite in the pack |
| `consent` | `true` | **Required** on every `suggestive`/`explicit` CG. See art-bible §6 |
| `fallback_of` | slot id | Selected stand-in that reuses the named slot's file; `rating` is the shown art's rating |

CG subject ids are beat ids (`heroic_oath`), so slot ids read `heroic_oath.cg`.
Files go under `art/cg/`. The Studio's beat table should reference CGs by this id.

Variants within a slot are **expressions** (`portrait`, `bust`), **outfits**
(`full`, `bust`) or **time of day** (`scene_bg`). Default expression: `neutral`.
Default outfit: `default`.

The slot id without a variant suffix (`lyria.full`, `tavern_exterior.scene_bg`)
is the subject's default for that slot. Its `variant` field only labels what the
default depicts (`dusk`, `default`). Other variants get suffixed ids
(`tavern_exterior.scene_bg.night`).

## 2. Naming

Files:

```
<subject_id>__<slot>[__<variant>]__v<N>.<ext>
```

- `subject_id`: snake_case character or location id, unique within the pack
  (`pc_default`, `lyria`, `tavern_interior`).
- `slot`: one of the slot types above.
- `variant`: optional expression/outfit (`smile`, `blush`, `default`).
- `v<N>`: candidate generation round; increases monotonically, never reused.
- `ext`: `png` for sprites with transparency, `jpg` for opaque art.

Examples: `lyria__portrait__smile__v1.png`, `tavern_exterior__scene_bg__v2.jpg`.

Pack layout:

```
packs/<pack_id>/art/
  art_slots.json            # slot manifest (below)
  prompt_fields.json        # template fields per subject (§5)
  candidates.json           # candidate log written by tools/art-pipeline
  labels.json               # zh-CN player-visible names not in the chapter data
  char/<subject_id>/...     # portrait / bust / full
  bg/...                    # scene_bg
  cg/...                    # cg
  ui/...                    # ui
  icon/...                  # icon
```

Slot ids referenced by game data: `<subject_id>.<slot>[.<variant>]`, e.g.
`lyria.portrait.smile`. Runtime resolves an id through `art_slots.json`; game
data never contains file paths.

Fallback order when a slot id is missing: exact variant → slot default
variant → `full` of the same subject cropped (for `bust`/`portrait`) →
procedural color-block placeholder. The runtime must never crash on missing art.

## 3. Manifest: `art_slots.json`

```json
{
  "schema": "ero-game.art_slots/1",
  "pack_id": "ch01_elven_border_tavern",
  "slots": [
    {
      "id": "lyria.full",
      "subject": "lyria",
      "type": "full",
      "variant": "default",
      "status": "selected",
      "file": "char/lyria/lyria__full__v2.jpg",
      "size": [768, 1024],
      "prompt_template": "character_full",
      "adult_verified": true,
      "notes": "..."
    }
  ]
}
```

Fields:

- `status`: `needed` (no file yet, placeholder used) | `candidate` | `selected`.
- `file`: relative to `art/`; omitted while `needed`.
- `adult_verified`: required `true` on every character slot before `selected`.
- `prompt_template`: key into §4 so candidates can be regenerated.
- `label`: player-visible name in the pack language (zh-CN), e.g. `莉瑞娅（微笑）`,
  `营火之夜`. Characters, monsters, items and locations take the name from the
  chapter data (`studio/characters/*.json`, `studio/monsters/*.json`,
  `studio/items.json`, `beats.json` locations); everything else comes from
  `art/labels.json` (`subjects` plus `variants` suffixes). `art.mjs pick` and
  `art.mjs labels` write it; `check` warns when a slot has none. UI shows the
  `label`, never the id.

The Studio's `art_slots[]` key-point table exports into this manifest; the
Runtime only reads this manifest.

## 4. Prompt templates

Fill `{…}` fields from the character/location sheet. Keep the style block and
adult block verbatim; they encode the art bible.

**Style block (characters)** — `STYLE_CHAR`:

> Polished high-end anime gacha-game character art, finished splash-art
> quality. Clean thin lineart with fine detail, cel shading with two soft
> shadow tones cut like clean masks plus gentle highlights, layered outfit with
> visible fabric, leather and metal materials, trims, stitching, buckles and
> small accessories, richly rendered eyes with catchlights, soft warm key light
> on the face and a subtle colored rim light. Soft pastel-leaning palette.
> Stylized proportions about 6.5 heads tall with a slightly larger head, soft
> rounded shapes.

**Adult block** — `ADULT`:

> Clearly grown adult {gender} around {age} years old: {adult_cues}. Mature
> adult face.

**Style block (backgrounds)** — `STYLE_BG`:

> Polished anime visual novel background, finished key-art quality. Clean
> painted anime background style with soft gradients and clean shape blocks,
> rich environmental storytelling props, layered depth (foreground framing,
> midground set, distant background), atmospheric light: volumetric light
> shafts, glowing lanterns, haze or mist where it fits, soft bloom. Soft
> pastel-leaning palette, less contrast than the characters.

### `character_full`

```
{STYLE_CHAR} Full body standing sprite. {ADULT}
{species_traits}. {hair}, {eyes}, {expression}.
Outfit: {outfit}. {props}.
Front three-quarter view, full body head to toe, centered,
plain flat pale grey background, no text, no watermark.
```

### `character_bust`

```
{STYLE_CHAR} Bust shot from head to waist, slight three-quarter view. {ADULT}
{species_traits}. {hair}, {eyes}, expression: {expression}.
Outfit: {outfit}. Plain flat pale grey background, no text, no watermark.
```

### `character_portrait`

```
{STYLE_CHAR} Square face portrait, head and top of shoulders, face centered.
{ADULT} {species_traits}. {hair}, {eyes}, expression: {expression}.
Collar of outfit: {outfit_collar}. Plain flat pale grey background, no text.
```

### `scene_bg`

```
{STYLE_BG} Wide {interior|exterior} shot, no characters.
{location_description}. Time: {time_of_day}. Lighting: {lighting}.
Open floor space in the center foreground for character sprites.
Empty scene, no people, no text, no watermark.
```

Consistency: when generating `bust`/`portrait`, pass the selected `full` image
as a reference image so face, hair and outfit match. Don't chain from an
earlier bust/portrait, because framing artifacts (vignettes, crops) carry over.

### `expression_variant`

Use the selected portrait (or bust) as the reference image:

```
Same character, same framing, same outfit and same art style as the
reference image; only the expression changes. Expression: {expression}.
{ADULT} Plain flat uniform pale grey background filling the whole frame,
no circle, no vignette. Very clean thin lineart, flat cel shading with soft
mask-like shadow tones. No text.
```

### `scene_bg_time_variant`

Use the selected `scene_bg` as the reference image:

```
Same location, same building, same composition and same polished painted
anime background style as the reference image, but at {time_of_day}:
{lighting}. Keep every prop; add atmosphere for that time (light shafts,
lantern glow, haze or mist). Open foreground for character sprites. No people,
no text.
```

### `cg`

Pass each cast member's selected `full` sprite and portrait, plus the location's
`scene_bg`, as reference images (the portrait keeps faces from drifting younger):

```
Anime visual novel event CG filling the entire 16:9 frame edge to edge,
no black bars. {rating_clause} {location} from the references.
{cast_action}: {who} from reference {n} ({look_anchors}) {doing_what}.
Every character is clearly a grown adult: {adult_cues_per_character},
mature faces matching the portrait references.
{mood_and_lighting}. Clean anime CG style, clean lineart, soft cel shading
with mask-like soft shadows. No text, no watermark.
```

`rating_clause`: `sfw` → "" · `suggestive` → "Suggestive but non-explicit,
fully clothed, mutual and consensual." · `explicit` → produced outside this
generator, with the same adult and consent rules (art-bible §6).

### `icon`

Item and map-hotspot icons, generated as a sheet on green and split per cell
(same keying as `ui`):

```
Game UI icon sheet, {grid} grid of separate icons on a solid pure #00FF00
green background, each icon centered in its cell with a wide margin and no
overlap. Clean anime game icon style: clean dark outline, flat cel shading
with two soft shadow tones, small soft highlight, warm fantasy palette, no
green in the outline. Icons, left to right, top to bottom: {icons}. No text,
no letters, no numbers, no border around cells.
```

### `ui`

```
Fantasy game UI element on a solid pure #00FF00 green background: {element}.
Clean anime game UI style: clean outline, flat two-tone shading, gold and
dark wood palette matching the dialogue frame. No text, no letters.
```

### Combat tokens (`token_from_portrait`)

Tokens are not generated: `art.mjs token <pack> <subject> --ring party|enemy`
builds `<subject>.token` from the selected `<subject>.portrait` (square crop
from the top, 72% of the width, as a disc of radius 111 px) under the
`token_ring_<ring>.ui` frame, as a 256×256 transparent PNG. Re-run it after a
portrait changes. The runtime falls back to the portrait when a token is
missing. If the pack has no selected ring frame, the command uses the nearest
ring up the chain of packs it continues (`studio/manifest.json` `continues.pack`).

A named character fought under a separate stat block (chapter 3's `karan_boss`
for `karan`) sets `"character": "karan"` on the studio monster; the exporter
then points the monster's `art.portrait`/`art.token` at that character's slots.
Monsters whose id equals a character id get the same mapping automatically.

### Continued packs (art inheritance)

A chapter that continues an earlier one (`start.carry.from_pack` in the runtime
manifest) only declares new cast, locations and CGs. The runtime resolver
checks the pack's own slots first, then each pack up the chain, nearest first
(chapter 3 → chapter 2 → chapter 1). In chapter 2,
`ivette.portrait` comes from `packs/ch02_ashen_ford/art/` and `wren.portrait.smile`
from `packs/ch01_elven_border_tavern/art/`. Slots declared by the parent do not
count as "not declared" art warnings. Re-declare a slot in the child pack only
to override it for that chapter.

### Species traits (Chapter 1)

| Species | `species_traits` |
| --- | --- |
| Human (PC default) | Round human ears, no horns, no tail, no pointed ears |
| Tiefling-blooded, human look (PC option) | Same as human; bloodline is lore only and never shown |
| Elf | Long pointed elf ears |

## 5. Pipeline

1. Studio/key-point table declares slots with `status: needed`; chapter scenes
   list what they reference but `art/art_slots.json` lacks in
   `studio/art-requests.json`.
2. Generate ≥2 candidates per slot from the template (`v<N>` per round).
3. Review against the art bible checklist; record verdicts with the
   candidates in the Project media archive.
4. Copy the winner into `packs/<pack_id>/art/...`, set `status: selected`.
5. Rejected candidates stay outside the repo (Project media archive).

Steps 1–4 are scripted by `tools/art-pipeline/art.mjs` (Node 20+, no
dependencies):

| Command | Does |
| --- | --- |
| `status <pack>` | Open work: requests plus manifest slots not yet `selected`, with candidate counts |
| `prompt <pack> <id>\|--all [--json]` | Renders the §4 template for a slot: template choice, prompt, aspect, reference images, unfilled fields |
| `candidate <pack> <id> <image> [--note]` | Logs a candidate (path, sha256, size, prompt, refs) in `art/candidates.json` |
| `pick <pack> <id> <image> [--adult-verified] [--consent] [--resize WxH] [--version N]` | Copies the image to `art/<dir>/<stem>__v<N>.<ext>` (next free `N`), writes the `selected` slot into `art_slots.json`, drops the request, marks the candidate `picked` |
| `token <pack> <subject> --ring party\|enemy` | Builds `<subject>.token` from the selected portrait under `token_ring_<ring>.ui` (needs `ffmpeg`) |
| `labels <pack>` | Writes each slot's zh-CN `label` from the chapter data and `art/labels.json` |
| `sync <pack>` | Drops requests whose slot is already `selected` |
| `check <pack>` | Files exist, naming, recorded sizes match the files, JPEG chroma sampling Godot can decode, `adult_verified` on character art, `consent: true` on non-`sfw` CGs, stale requests (CI runs it) |

`tools/art-pipeline/key_sheet.py` (Pillow) keys a `#00FF00` sheet and splits it
into 256×256 transparent icons before `pick`:
`python3 tools/art-pipeline/key_sheet.py sheet.jpg --grid 2x2 --out /tmp/icons --names a,b,c,d`.

`<pack>` is `packs/<pack_id>`. Example round:

```bash
node tools/art-pipeline/art.mjs prompt packs/ch01_elven_border_tavern tavern_cellar.scene_bg
node tools/art-pipeline/art.mjs pick packs/ch01_elven_border_tavern tavern_cellar.scene_bg \
  <media>/candidates/bg_tavern_cellar_v1.jpg --resize 2560x1440
node tools/art-pipeline/art.mjs pick packs/ch01_elven_border_tavern tamsin.portrait.sad \
  <media>/candidates/tamsin_portrait_sad_v1.jpg --adult-verified
```

Prompts are rendered from this document: the tool parses the `STYLE_CHAR`,
`ADULT` and `STYLE_BG` blocks and every `### \`template\`` code block in §4,
so editing a template here changes the next render. Template choice: a
custom `prompt_template` on the slot wins; otherwise a variant whose bare slot
is selected uses `expression_variant` / `scene_bg_time_variant` (with the bare
slot's file as reference), and anything else uses `character_<type>` or
`scene_bg`. `--resize` needs `ffmpeg`. With `ART_ESRGAN` set to a
[realesrgan-ncnn-vulkan](https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.2.5.0)
binary (its `models/` next to it; a CPU Vulkan driver such as lavapipe works,
about 35 s per 1280×720 image), upscales go through Real-ESRGAN
(`realesr-animevideov3` ×2, `realesrgan-x4plus-anime` above ×2), then Lanczos to
the exact size. Without it, Lanczos + light unsharp. Use the ESRGAN path for
the 2560×1440 and 1296×1728 targets; the generator outputs 1280×720 and
864×1152.

JPEGs must use 4:2:0 (or 4:4:4 with `1×1` factors on every component).
Godot's decoder fails with error 16 on ffmpeg's default `yuvj444p` output from
RGB input (all components `1×2`), although other viewers open those files.
`pick --resize` passes `-pix_fmt yuvj420p`. To fix an existing file, run
`ffmpeg -i f.jpg -pix_fmt yuvj420p -q:v 2 out.jpg`. CI decodes every selected
file with Godot itself (`runtime/tests/art_load.gd` in `runtime.yml`).

Template fields come from `art/prompt_fields.json`:

```json
{
  "defaults": { "species_traits": "Round human ears, ..." },
  "expressions": { "sad": "sad, eyebrows drawn up ..." },
  "times": { "night": { "time_of_day": "night", "lighting": "..." } },
  "subjects": {
    "tamsin": { "gender": "woman", "age": 26, "adult_cues": "...", "hair": "...", "eyes": "...", "outfit": "...", "outfit_collar": "..." },
    "tavern_cellar": { "setting": "interior" }
  }
}
```

A slot may override any field with `prompt_fields`; `description` from the
request is appended as `Brief:` unless the template already uses it as
`location_description`, or the subject already has look anchors (`hair`) on
file (a request brief can predate a cast remap; the drawn character wins). Unfilled fields stay as `{field}` and are listed, so
missing look anchors show up before generation. `pick` refuses character art
without `--adult-verified` and suggestive/explicit CGs without consent.

Studio (`studio/`) merges its own declared slots into `art_slots.json`
append-only, so picks made here are never overwritten; it can import
`tools/art-pipeline/lib.mjs` (`renderPrompt`, `applyPick`, `checkPack`) for the
same logic in its UI.
