# Art Candidates Log

Verdicts against [`art-bible.md`](art-bible.md) §4. Selected files live in
`packs/ch01_elven_border_tavern/art/` (see `art_slots.json`). Every candidate,
including rejects, is archived in the Project media store under
`media/ero-game/candidates/` (selected copies in `media/ero-game/selected/`).

## Round 1 (2026-12-11)

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `pc_default_full_v1` | Rejected | On-style, but ~7 heads and a youthful face; adult cues too weak |
| `companion_lyria_full_v1` | Rejected | Adult, good outfit; painterly textures, ~7 heads |
| `bg_tavern_exterior_v1` | Rejected | Strong mood but busy texture, no open foreground for sprites |
| `bg_tavern_interior_v1` | Rejected | Cluttered floor, heavy detail competes with sprites |

## Round 2 — flatter style, explicit adult cues

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `pc_default_full_v2` | Selected, later superseded by v5 (round 6) | Clearly adult (stubble, build), human ears, clean cel shading |
| `companion_lyria_full_v2` | **Selected** → `lyria__full__v2.jpg` | Adult figure and face, clean mask-like shading |
| `bg_tavern_exterior_v2` | **Selected** → `tavern_exterior__scene_bg__v2.jpg` | Clean shapes, open cobblestone foreground |
| `bg_tavern_interior_v2` | **Selected** → `tavern_interior__scene_bg__v2.jpg` | Open floor center, readable bar/hearth/stage/stairs |

## Round 3 — 5.5-head proportion test

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `pc_default_full_v3` | Rejected | Comedic chibi; holds the sword by the blade |
| `companion_lyria_full_v3` | Rejected | **Reads too youthful.** Led to the 6-head floor in the bible |

Takeaway: pushing the full-body ratio below 6 heads pulls this model toward
young-looking results. Cuteness comes from face/shape softness at 6–6.5 heads.

## Round 4 — bust and portrait (selected `full` used as reference)

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `pc_default_bust_v1` | **Selected** | Consistent face/outfit, adult |
| `pc_default_portrait_v1` | **Selected** | Adult face, stubble; slightly more rendered skin than target |
| `lyria_bust_v1` | **Selected** (provisional) | Consistent; circular vignette crop, re-roll on flat background |
| `lyria_portrait_v1` | **Selected** (provisional) | Same vignette issue |

## Round 5 — refinements and variants

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `pc_default_full_v4` | Rejected | Near-identical to v2; the reference image overrides the proportion request |
| `lyria_full_v4` | Rejected | Same; v2 kept |
| `lyria_bust_v2` | Rejected | Vignette inherited from the v1 bust reference |
| `lyria_bust_v3` | **Selected** → `lyria__bust__v3.jpg` | Generated from the `full` reference; flat background, consistent |
| `lyria_portrait_v2` | **Selected** → `lyria__portrait__smile__v2.jpg` | Vignette fixed |
| `lyria_portrait_blush_v1` | **Selected** → `lyria__portrait__blush__v1.jpg` | Expression-only edit of the portrait; adult face kept |
| `pc_default_portrait_smile_v1` | **Selected** → `pc_default__portrait__smile__v1.jpg` | Expression-only edit |
| `tavern_exterior_night_v1` | **Selected** → `tavern_exterior__scene_bg__night__v1.jpg` | Same composition as the dusk background, night lighting |

Lessons: generate `bust` from the `full` reference, not from an earlier bust,
so framing artifacts don't carry over. Expression variants work best as edits
of the selected portrait ("only the expression changes").

## Round 6 — fresh 6.5-head full body (no reference)

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `pc_default_full_v5` | **Selected** → `pc_default__full__v5.jpg` (replaces v2) | ~6.5 heads, adult, hand on the grip; face/outfit match bust and portrait |
| `lyria_full_v5` | Rejected | Elongated (~7.5 heads), malformed bow tip; v2 kept |

## Round 7 — expressions, Lyria proportion retry, 1080p

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `lyria_full_v6` | Rejected | Asked for 6 heads, got ~7 again; no gain over v2 |
| `lyria_portrait_neutral_v1` | **Selected** → `lyria__portrait__v1.jpg` (default portrait) | Calm closed-mouth face |
| `lyria_portrait_annoyed_v1` | **Selected** → `lyria__portrait__annoyed__v1.jpg` | Clear expression, adult face |
| `pc_default_portrait_surprised_v1` | **Selected** → `pc_default__portrait__surprised__v1.jpg` | Clear expression, adult face |
| All three `scene_bg` | **Selected** as 1920×1080 (`…__v3`, night `…__v2`) | Lanczos upscale plus light unsharp of the selected candidates |

Decision: after three tries (v4 with a reference, v5 and v6 without),
Lyria stays at ~7 heads, and the bible's `full` target is now 6–7. Going lower
risks a youthful read (round 3), which the adults-only rule forbids.

Manifest change: `pc_default.portrait.neutral` → `pc_default.portrait`, to
follow the default-variant id rule in `art-slots.md`.

## Open items

- `sad` and `seductive` expressions; bust expression variants.
- Native (non-upscaled) 1080p backgrounds if the generator gains a larger size.
- Chapter 1 NPC slots (tavern keeper, guard) once the chapter key-point table lands.
