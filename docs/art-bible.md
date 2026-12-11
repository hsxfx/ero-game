# Art Bible

Style authority for every character and scene asset in ero-game content packs.
Slot sizes, file naming and prompt templates live in [`art-slots.md`](art-slots.md).
Candidate history and selection notes live in [`art-candidates.md`](art-candidates.md).

## 1. Hard rules (reject on violation)

1. **Adults only.** Every depicted character is an adult (18+, and reads as 20+).
   Each character prompt must carry explicit adult cues, and every candidate is
   reviewed against §4 before selection. Anything that reads as a minor is
   deleted, not iterated on.
2. **Protagonist looks human.** The default PC is human, or tiefling-blooded with a
   fully human appearance: round ears, no horns, no tail, human skin tones, human
   eyes. Never elven.
3. **No third-party IP.** No official D&D/Pathfinder characters, logos, setting
   symbols, or real artist names in prompts.
4. **No readable text baked into images.** Signs use symbols only; UI text is
   rendered by the runtime.
5. **Replaceable.** Every image fills a declared slot (see `art-slots.md`). Nothing
   is referenced by path from game logic; the pack manifest maps slot ids to files.

## 2. Style pillars

| Pillar | Means | Avoid |
| --- | --- | --- |
| Anime | Modern anime / gacha-sprite look, large expressive eyes, simple nose and mouth | Western comic realism, 3D render look, photoreal skin |
| Clean | Thin even lineart, closed shapes, uncluttered silhouettes | Sketchy lines, heavy texture, noise, painterly smudging on characters |
| Soft mask-like shading | Flat cel base + 1–2 soft shadow tones cut as clean shape "masks", one soft rim light | Airbrushed gradients on characters, hard black shadows, glossy specular overload |
| Cute proportions | Slightly enlarged head, rounded forms, soft faces, warm expressions | Comedic chibi, super-deformed (SD) bodies, youthful body types |

### Proportions: the cute/adult balance

"Cute, lower head-to-body ratio" is achieved through **head size and shape softness**,
never through a child-like body.

| Slot | Target height | Floor |
| --- | --- | --- |
| `full` sprite | 6–7 heads (6.5 preferred) | **6 heads** — below this, candidates read as young or comedic chibi (observed in round 3, see `art-candidates.md`) |

The current generator drifts to about 7 heads for slender characters even when
asked for 6. Accept 7 rather than forcing a smaller figure; cuteness comes from
the face and soft shapes.
| `bust` / `portrait` | n/a (crop) | Adult facial structure must be legible at this crop |

Mandatory adult cues (at least two per character, stated in the prompt):

- Adult body build: broad shoulders / adult torso (men); defined waist and adult
  figure (women).
- Mature facial structure: defined jaw, cheekbones, mature eye shape (less round).
- Age-coded details: stubble, adult hairstyle, confident posture.
- Explicit age in the prompt ("27 years old", "around 28").

## 3. Palette and lighting

- Characters: soft, slightly pastel-leaning saturation, warm skin tones, cream and
  forest-green as the Chapter 1 accent pair.
- Backgrounds: same palette family, *less* contrast and detail than characters so
  sprites pop. Warm interior light (amber) vs. cool shadows (soft blue/violet).
- Chapter 1 time of day: dusk (exterior) / evening (interior).

## 4. Review checklist (applied to every candidate)

1. Adult-read: passes §2 adult cues; would an unprimed viewer call this person
   an adult? If not, reject.
2. Style: clean lineart, mask-like soft shading, anime face.
3. Proportions: within the slot target/floor.
4. Anatomy: correct hands, weapon held by the grip, symmetrical eyes.
5. Slot fit: aspect ratio, framing, background (flat for characters, open
   foreground for `scene_bg`).
6. Lore fit: PC human-looking; elves have pointed ears; no IP.
7. No text, no watermark.

## 5. Chapter 1 cast and locations

| Id | Role | Look anchors |
| --- | --- | --- |
| `pc_default` | Default protagonist (human) | Adult man ~27, short tousled dark brown hair, amber eyes, light stubble, green hooded travel cloak, brown leather vest, cream shirt, short sword |
| `lyria` | Companion (elf bard-ranger) | Adult elven woman ~28, long silver-blonde side braid, green eyes, pointed ears, green/cream tunic dress, leather corset vest, capelet, thigh boots, lute + longbow |
| `maelis` | Tavern keeper (elf), romanceable | Adult elven woman who looks ~40, auburn low bun, amber eyes, burgundy bodice, leaf-embroidered apron, keys |
| `sera` | Patron/barmaid-dancer (half-elf), romanceable | Adult half-elf woman ~27, copper-red wavy bob, blue eyes, eyeliner + red lipstick, off-shoulder blouse, teal corset/skirt, gold bangles |
| `brom` | Patron, mercenary veteran (human), recruitable tank | Adult man ~38, muscular, grey-streaked beard, brow scar, steel pauldron, red sash, two-handed axe |
| `oswin` | Patron, informant (human) | Adult man ~45, thin mustache + goatee, plum hooded coat, rings, ledger |
| `rhaedric` | Antagonist, corrupt border captain (elf) | Adult elven man who looks ~45, black hair with silver temples, violet eyes, dark teal thorned armor, fur-collared cape, curved saber |
| `aldina` | Heroic-path paladin (human), recruitable + romanceable | Adult woman ~30, golden ponytail, blue eyes, silver plate, sun tabard (no text), blue cape, sunburst shield |
| `nyx` | Evil-path cultist sorceress (tiefling), recruitable + romanceable | Adult woman ~30, lavender skin, curved black horns, spaded tail, dark purple waves, gold eyes, black/crimson robe, violet flame |
| `tamsin` | Barmaid (human), romanceable | Adult woman ~26, auburn fluffy ponytail, freckles, cream blouse + apron, charcoal pencil |
| `vesna` | Bathhouse masseuse (human), romanceable | Adult woman ~34, curvy, strong arms, chestnut curls in a headscarf, linen wrap, sleeves rolled to the shoulder |
| `faelan` | Honest gate sergeant (elf) | Adult elven man (looks late 20s), brown warrior braid, silver-green guard armor, oath-engraved shield (no text) |
| `gorrick` | Smuggler boss (human) | Adult man ~41, bald, iron jaw plate, scarred arms, studded leather |
| `thalorin` | Gate captain (elf) | Adult elven man (looks ~40), black hair tied back, cold eyes, polished silver-green breastplate |
| `tavern_exterior` | Scene | Timber + pale stone elven inn, curved roof with leaf carvings, crescent-moon-and-cup sign (no text), ivy with lilac flowers, palisade and watchtower, pine forest, dusk |
| `tavern_interior` | Scene | Living-wood pillars, curved bar with bottles, round tables, stone hearth, lute on small stage, curved stairs, round night windows |

Current selected references: see the manifest
[`packs/ch01_elven_border_tavern/art/art_slots.json`](../packs/ch01_elven_border_tavern/art/art_slots.json).

## 6. NSFW and event CGs

`cg` art (see `art-slots.md`) follows the same style pillars, the same adult
checklist and the same 6-head floor, with no exceptions. Extra hard rules:

1. **Adults only**, for every character in frame, at every rating.
2. **Consensual only.** Sexual or suggestive CGs depict consenting adults.
   Dark, manipulative, seductive or power-play *themes* are fine (for example
   the evil-path pact with Nyx). Non-consensual sexual imagery is never allowed,
   and no CG may imply it.
3. **Evil-path villainy is non-sexual.** Cruelty, bribery, burning villages and
   threats are depicted without sexual content.
4. Every `suggestive`/`explicit` slot sets `consent: true`, and its review
   checks both rules 1 and 2.
5. Explicit CGs are declared with `status: needed` until produced. The current
   image generator only makes `sfw`/`suggestive` art; explicit art comes from
   another pipeline and passes the same checklist before `selected`.

Review add-on for CGs: faces match the selected portraits (no age drift, which
was seen in `sera_dance` v1/v2), the frame is full 16:9 with no bars, and the
outfits match the sprites.
