# Art Slot Contract

How packs declare, name and reference art. Style rules: [`art-bible.md`](art-bible.md).

## 1. Slot types

| Type | Purpose | Aspect | Master size (px) | Framing | Background |
| --- | --- | --- | --- | --- | --- |
| `portrait` | Dialogue box face, party HUD, save slots | 1:1 | 1024×1024 (min 512) | Head + top of shoulders, face centered, eyes ~40% from top | Flat neutral or transparent |
| `bust` | Dialogue / VN standing-in-scene | 3:4 | 864×1152 (min 768×1024) | Head to waist, slight three-quarter view | Flat neutral or transparent |
| `full` | Full-body sprite, character sheet, party screen | 3:4 | 864×1152 (min 768×1024) | Head to toe, centered, ~5% margin | Flat neutral or transparent |
| `scene_bg` | Location background behind sprites | 16:9 | 1920×1080 target (candidates 1280×720 accepted) | Eye-level, open floor in the center/foreground for sprites | Full scene, **no characters** |
| `cg` | Event CG for key story beats, including romance/NSFW beats | 16:9 | 1920×1080 (candidates 1280×720 upscaled) | Full illustration, characters in scene, fills the frame (no letterbox/pillarbox) | Full scene |
| `ui` | Title screen, dialogue frame, icons | any | Title 1920×1080 jpg; frames/icons transparent PNG (icons 256×256) | Frames carry `nine_slice` = [left, top, right, bottom] px | Transparent (generated on #00FF00, keyed) |

Reserved: `icon` (1:1 item/skill; current icons use `ui`).

### CG variants

A romance beat's bare id (`sera_backroom.cg`) is the selected **non-explicit**
cut (`rating: suggestive`). The explicit cut is `<beat>.cg.explicit` with
`status: needed`, and the runtime falls back to the bare id until it exists.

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
  char/<subject_id>/...     # portrait / bust / full
  bg/...                    # scene_bg
  cg/...                    # cg
  ui/...                    # ui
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

The Studio's `art_slots[]` key-point table exports into this manifest; the
Runtime only reads this manifest.

## 4. Prompt templates

Fill `{…}` fields from the character/location sheet. Keep the style block and
adult block verbatim; they encode the art bible.

**Style block (characters)** — `STYLE_CHAR`:

> Modern anime gacha-game character art. Very clean thin lineart, flat cel
> shading with two soft shadow tones like clean masks, minimal texture, soft
> pastel-leaning palette, subtle soft rim light. Cute stylized proportions about
> 6 heads tall with a slightly larger head, soft rounded shapes.

**Adult block** — `ADULT`:

> Clearly grown adult {gender} around {age} years old: {adult_cues}. Mature
> adult face.

**Style block (backgrounds)** — `STYLE_BG`:

> Anime visual novel background, clean and simplified. Clean flat-shaded anime
> background style with simple soft gradients and clean shape blocks, reduced
> fine texture and clutter, soft pastel palette.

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
Same location, same building, same composition and same clean flat-shaded
anime background style as the reference image, but at {time_of_day}:
{lighting}. Open foreground for character sprites. No people, no text.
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
3. Review against the art bible checklist; record verdicts in
   `art-candidates.md`.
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
| `sync <pack>` | Drops requests whose slot is already `selected` |
| `check <pack>` | Files exist, naming, recorded sizes match the files, `adult_verified` on character art, `consent: true` on non-`sfw` CGs, stale requests (CI runs it) |

`<pack>` is `packs/<pack_id>`. Example round:

```bash
node tools/art-pipeline/art.mjs prompt packs/ch01_elven_border_tavern tavern_cellar.scene_bg
node tools/art-pipeline/art.mjs pick packs/ch01_elven_border_tavern tavern_cellar.scene_bg \
  <media>/candidates/bg_tavern_cellar_v1.jpg --resize 1920x1080
node tools/art-pipeline/art.mjs pick packs/ch01_elven_border_tavern tamsin.portrait.sad \
  <media>/candidates/tamsin_portrait_sad_v1.jpg --adult-verified
```

Prompts are rendered from this document: the tool parses the `STYLE_CHAR`,
`ADULT` and `STYLE_BG` blocks and every `### \`template\`` code block in §4,
so editing a template here changes the next render. Template choice: a
custom `prompt_template` on the slot wins; otherwise a variant whose bare slot
is selected uses `expression_variant` / `scene_bg_time_variant` (with the bare
slot's file as reference), and anything else uses `character_<type>` or
`scene_bg`. `--resize` uses the same Lanczos + light unsharp upscale as the
existing 1080p backgrounds (needs `ffmpeg`).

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
