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

## Round 8 — Chapter 1 cast, expressions, event CGs

The cast is proposed by the art lane (no chapter beat table on `main` yet); ids
are in the bible §5 and can be renamed when the chapter pack lands.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `maelis_full_v1`, `brom_full_v1`, `oswin_full_v1`, `aldina_full_v1`, `nyx_full_v1` | **Selected** | All clearly adult; Oswin ~8 heads (minor NPC, accepted) |
| `rhaedric_full_v1` | **Selected (provisional)** | ~8 heads and denser detail; re-roll pending |
| `sera_full_v1` | Rejected (superseded) | Face too soft/young; it caused CG age drift |
| `sera_full_v2` | **Selected** | Re-drawn from the adult portrait; mature face |
| `maelis/sera/aldina/nyx/oswin_portrait_v1` | Rejected | Circular vignette (4); Sera's face too young |
| `*_portrait_v2` (same five) | **Selected** | Lyria's flat portrait used as a second, framing reference fixes the vignette |
| `brom_portrait_v1`, `rhaedric_portrait_v1` | **Selected** | Flat background |
| `{maelis,sera,aldina,nyx}_portrait_{smile,blush}_v1` | **Selected** | Expression-only edits; adult faces kept |
| `cg_arrival_v1`, `cg_first_fight_v1`, `cg_heroic_oath_v1`, `cg_nyx_pact_v1` | **Selected** | Faces/outfits match sprites |
| `cg_evil_bargain_v1` | Rejected | Off-model domino mask on the PC |
| `cg_evil_bargain_v2` | **Selected** | Non-sexual villainy (bribe), PC bust as reference |
| `cg_sera_dance_v1` | Rejected | Face drifted young |
| `cg_sera_dance_v2` | Rejected | Pillarboxed, face still soft |
| `cg_sera_dance_v3` | **Selected** | From `sera_full_v2` + portrait + interior BG; adult, full frame |

Explicit CG slots are declared as `needed` (rating `explicit`, `consent: true`):
`lyria_campfire`, `sera_backroom`, `maelis_after_hours`, `aldina_vigil_night`,
`nyx_pact_sealed`.

## Open items

- Rhaedric re-roll at ~7 heads with cleaner shading.
- Explicit CGs (`needed`) from a pipeline that supports them, with the same review.
- Expressions: `angry` for Rhaedric.
- Bust slots for the new cast.

## Round 9 — romance and path CGs, locations, UI

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `cg_{lyria_campfire,sera_backroom,maelis_after_hours,aldina_vigil_night,nyx_pact_sealed}_v1` | **Selected** as each beat's non-explicit default | Clothed, mutual, consensual; adult faces match portraits. The Nyx scene is power-play with both smiling |
| `cg_heroic_duel_v1` | **Selected** | PC + Aldina vs Rhaedric on the burning palisade |
| `cg_evil_raid_v1` | **Selected** | Non-sexual villainy: tax raid with Rhaedric |
| `bg_{border_street,forest_edge,inn_room}_v1` | **Selected** (1080p upscales) | Consistent with the tavern backgrounds |
| `ui_title_bg_v1` | **Selected** → `title_screen.ui` | Calm upper center for the logo |
| `ui_dialogue_frame_v1` | **Selected** → transparent PNG | Gold leaf filigree, name plate top-left |
| `ui_icons_v1` | **Selected** → 6 icons | d20, moral die (sun/thorn), charm, stamina, reputation, gold; greens kept after keying |

Explicit cuts stay `needed` as `<beat>.cg.explicit`.

## Round 10 — chapter art requests (cast from `studio/beats.json`)

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `tamsin_portrait_v1` | Rejected | Adult, but missing freckles and hair too orange |
| `tamsin_portrait_v2` | **Selected** | Auburn ponytail, freckles, adult face |
| `faelan_portrait_v1`, `gorrick_portrait_v1`, `thalorin_portrait_v1` | **Selected** | Match the chapter descriptions |
| `vesna_bust_v1`, `vesna_portrait_v1` | **Selected** | Full-figured adult ~34; the portrait is drawn from the bust plus a framing reference |
| `aerendil_portrait_v1` | Candidate (not committed) | On hold pending the cast mapping |

## Round 11 — chapter backgrounds and full expression sets

Picked with `tools/art-pipeline/art.mjs pick`. Every candidate is logged in
`packs/ch01_elven_border_tavern/art/candidates.json`.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `bg_tavern_interior_night_v1` | **Selected** → `tavern_interior.scene_bg.night` | Same composition as the selected interior: lamps dimmed, hearth down to embers, teal ward light at the windows |
| `bg_{bathhouse,ember_dream,tavern_cellar,thornveil_gate}_v1` | **Selected** (1080p) | Gate: the caravan is an empty wagon, so the background has no people |
| `bg_{tavern_backyard,tavern_courtyard,tavern_private_room}_night_v1` | **Selected** (1080p) | The private room shows a bed rather than a daybed, but keeps the candles, curtains and scattered coins |
| `{lyria}_portrait_{sad,surprised}_v1` | **Selected** | Completes neutral/smile/blush/annoyed/sad/surprised |
| `{maelis,sera,aldina,nyx}_portrait_{annoyed,sad,surprised}_v1` | **Selected** | Same face, outfit and framing as each base portrait; all adult faces |
| `{tamsin,vesna,brom}_portrait_{smile,blush,annoyed,sad,surprised}_v1` | **Selected** | Brom takes over Mara's companion-night route. His blush is strong but readable |
| `rhaedric_bust_v1`, `maelis_bust_v1` | Rejected | Framed to the knee, not head to waist |
| `rhaedric_bust_v2`, `maelis_bust_v2`, `brom_bust_v1`, `sera_bust_v1` | **Selected** | Busts requested by the chapter cast mapping (#12). The look follows the drawn character: the request briefs still describe the replaced cast |

The romanceable cast after the chapter mapping (ninaril → maelis, seliel → sera,
mara → brom) now has the full six-expression portrait set: lyria, maelis,
sera, aldina, nyx, tamsin, vesna and brom. Skipped per the cast decision:
ninaril, ilvaine, aerendil, seliel and mara, which the chapter follow-up maps
onto cast that is already drawn.

## Round 12 — Wren, combat tokens, item and hotspot icons

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `wren_full_v1` | **Selected** | Petite but about 7 heads with an adult face; freckles, braid, fang, crest tabard, twin swords, crossbow |
| `wren_full_v2` | Rejected | Grittier rendering, off the soft house style |
| `wren_bust_v1`, `wren_portrait_v1`, `wren_portrait_{smile,blush,annoyed,sad,surprised}_v1` | **Selected** | Drawn from the selected full; all six expressions keep the adult face |
| `guard_portrait_v1` | Rejected | Reads as Faelan (same braid, no helmet) |
| `guard_portrait_v2`, `bandit_portrait_v1`, `thug_portrait_v1`, `cellar_rat_portrait_v1` | **Selected** | Enemy portraits used as token sources |
| `token_ring_{party,enemy}_v1` | **Selected** → `token_ring_*.ui` | Procedural two-tone gold / crimson rings |
| `<subject>.token` ×10 | **Built** with `art.mjs token` | Party: pc_default, lyria, brom, wren. Enemies (every chapter 1 encounter monster): bandit, thug, gorrick, cellar_rat, guard, faelan |
| `icons_items_v1`, `icon_potion_healing_v1` | **Selected** → 5 item icons | smuggler_token, guard_badge, buyer_ledger, oswin_ledger (from PR #15), potion_healing |
| `icons_hotspots_v1` | **Selected** → 4 hotspot markers | `hotspot_{npc,object,door,hostile}.icon`, all on a matching gold-rim badge |

## Round 13 — Chapter 2 cast and scenes, chapter 1 scene coverage, finish upgrade

All picks use the upgraded finish styles (splash-art characters, atmospheric
backgrounds) and Real-ESRGAN upscaling: full and bust at 1296×1728, scene
backgrounds and CGs at 2560×1440.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `ivette_full_v1`–`v5` | Rejected | c2 had elf ears (Lyria reference leak); c5 had a floating second pole; the rest used the older outline look |
| `ivette_full_v6` | **Selected** | Round human ears, red bandana, rope scars, teal sash, pole and short bow |
| `mordrey_full_v1`/`v2`, `natalia_full_v1`/`v2` | Rejected | Older outline look, off the upgraded finish |
| `mordrey_full_v3`, `natalia_full_v3`, `corin_full_v1` | **Selected** | Mordrey's single black glove is on his left hand |
| `{mordrey,ivette,natalia}_bust_v2`, `{mordrey,ivette,natalia,corin}_portrait_*` | **Selected** | Drawn from the selected fulls |
| `{ivette,natalia}_portrait_{smile,blush,annoyed,sad,surprised}_v1` | **Selected** | Full six-expression set, same face and outfit |
| `hook_dorn_portrait_v1`, `warden_sergeant_portrait_v1` | **Selected** | New enemy looks (hook on the left hand; elven heron-crest sergeant) |
| `{ivette,hook_dorn,warden_sergeant}.token` | **Built** | Ivette on the party ring; the two enemies on the enemy ring (ring frames inherited from chapter 1) |
| `ford_docks_v1` | Rejected | Motor tug in the harbour: anachronistic |
| ch02 backgrounds `v1`/`v2` (outline round) | Rejected | Re-rolled in the atmospheric style |
| `river_barge` c1, `toll_house` c3, `ford_docks` c4, `barge_cabin` c3, `toll_warehouse` c3, `ashen_ford` c3 | **Selected** | One scene background per visited chapter 2 location |
| `ford_docks.scene_bg.night`, `ashen_ford.scene_bg.dawn` | **Selected** | Same layout as the day picks |
| `{wren_cabin_night,ivette_river_night,natalia_ledger_night}.cg` | **Selected** (suggestive, consensual, clothed) | Their `.cg.explicit` slots stay `needed`: this lane does not generate explicit images |
| ch01 `inn_room.scene_bg.night`, `tavern_exterior.scene_bg.dawn`, `old_tunnel.scene_bg`, `thornveil_jail.scene_bg`, `thornveil_square.scene_bg` | **Selected** | Fill chapter 1 locations that had no background; wired into the room, dawn-oath, tunnel-chase, jail and ending nodes |
| ch01 `aldina.token`, `nyx.token` | **Built** | Party ring |

## Round 14 — Chapter 3 (Saltmist Harbor)

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `vessa_full_c1` | **Selected** | Grey-white braid, navy captain's coat, tin cup, shell ring |
| `selin_full_c1` | Rejected | Softer painterly rendering, off the crisp cel finish |
| `selin_full_c2` | **Selected** | Tall, adult face, brass lantern badge, crossbow and logbook |
| `karan_full_c1` | Rejected | Scar on the right cheek, sword drawn |
| `karan_full_c2` | **Selected, mirrored** | The generator kept the scar on his right cheek; the mirrored sprite puts it on the left as the brief asks. Sheathed sword, wolf-fang pin |
| `karan_portrait_c1` | **Selected, mirrored** | Same mirror as the full |
| `vessa_portrait_c1` | Rejected | Read younger than 47 |
| `vessa_portrait_c2`, `{vessa,selin}_bust_c1`, `selin_portrait_c1` | **Selected** | From the selected fulls |
| `{vessa,selin}_portrait_{smile,blush,annoyed,sad,surprised}_c1` | **Selected** | Full six-expression sets |
| `{anchor_hand,blacktide_sailor,harbor_watch}_portrait_c1` | **Selected** | Foe portraits used as token sources |
| `{selin,karan,anchor_hand,blacktide_sailor,harbor_watch}.token` | **Built** | Enemy ring inherited from chapter 1 through the pack chain |
| 10 base scene backgrounds `c1` | **Selected** (2560×1440) | The eight requested locations plus sub-locations the scenes visit: the fighting pit, the old pier, the tavern roof and the harbor-office dungeon |
| `saltmist_harbor` night/dawn, `lighthouse` night | **Selected** | Same layout as the base; the dawn variant adds the low-tide flats and the wreck's mast from the request |
| `{brom_rooftop_night,selin_lighthouse_night,vessa_cabin_night}_cg_c1` | **Selected** (suggestive, consensual, clothed) | Brom checked against his chapter 1 portrait. Their `.cg.explicit` slots stay `needed` |

## Round 15 — Chapter 4 (Sunken Bell Isle)

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `marta_full_c1`, `marta_bust_c1`, `marta_portrait_c1` | **Selected** | Cropped silver hair, grey linen robe, brass handbell on an iron chain, blue-wrapped fingers |
| `ilsa_full_c1` | Rejected | Face read too young for the adult floor |
| `ilsa_full_c2` | **Selected, mirrored** | Stronger adult cues; mirrored so the shell earplug sits in her left ear (the story turns her right side to listen) |
| `ilsa_portrait_c1` | Rejected | Earplug hidden by hair |
| `ilsa_portrait_c2`, `hedda_portrait_c1` | **Selected** | Hedda: net-twine hair bunch, dried kelp, oilskin apron |
| `{bell_warden,bell_cultist,net_militia,barto_militia}_portrait_c1` | **Selected** | Foe portraits; enemy-ring tokens built through the pack chain |
| `sunken_bell_isle_bg_c1` | Rejected | The cliff-top temple read as a castle |
| `sunken_bell_isle_bg_c2` | **Selected** | Keel-rib jetty with a bell on every piling, plain grey temple |
| `sunken_bell_isle_night_bg_c1` | Rejected | Lighthouse beam from the temple |
| `sunken_bell_isle_night_bg_c2`, `sunken_bell_isle_dawn_bg_c1` | **Selected** | Night keeps the sunken temple roof implied rather than drawn; dawn is high tide with seabirds on the keel ribs |
| 11 other scene backgrounds `c1` | **Selected** (2560×1440) | The requested open_sea, cliff_temple, cliff_edge, net_village and drowned_nave, plus sub-locations the scenes visit: tideline, nyx_room, isle_lodging, temple_steps, sea_cave, stone_hut |
| `wren_oath_night_cg_c1` | Rejected | Cloak on the PC instead of Wren; Wren read young |
| `wren_oath_night_cg_c2`, `nyx_contract_night_cg_c1` | **Selected** (suggestive, consensual, clothed) | Their `.cg.explicit` slots stay `needed` |

## Rounds 17–21 — Heroine identity redesign (Wren, Nyx, Maelis, Sera, Ivette, Selin, Marta)

Feedback: the leads looked generic, like villagers. Each now has a signature
color pair, a silhouette hook and a unique piece (art bible § Heroine
identity). The face reference is the old portrait only, so the old outfit and
pose don't carry over.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `r16_*_full_c1` (costume enrichment from the v1 fulls) | Rejected | Same poses and silhouettes as v1; added detail without identity |
| `r17_wren_full_c1` | Rejected | Sword hilt over the shoulder; the chapter data puts both swords at the waist |
| `r17_wren_full_c2` | **Selected** | Scarlet scarf, asymmetric hooded green half-cape, copper oak-leaf clip, swords at the hips |
| `r17_nyx_full_c1` | **Selected** | Gold-ringed swept horns, bat-wing collar, orbiting violet fire-script, floating grimoire |
| `r17_maelis_full_c1`, `c2` | Rejected | Still a rustic tavern bodice; c2 better but plainer than c3 |
| `r17_maelis_full_c3` | **Selected** | High-elf hostess in burgundy velvet, sheer bell sleeves, silver-branch hairpin, wine tray |
| `r17_sera_full_c1` | **Selected** | Teal and gold veil scarves mid-turn, coin brow chain and hip belt, tambourine |
| `r17_ivette_full_c1` | **Selected** | Streaming red bandana, ochre fringed sash, rope coil, red ferry lantern, ferry pole |
| `r17_selin_full_c1`–`c3` | Rejected | Face read boyish next to the other leads |
| `r17_selin_full_c4` | **Selected** | Navy storm coat, glowing brass lantern, softer adult face |
| `r18_*_portrait_c1` | **Selected** | From the selected fulls (Selin: `c2`; `c1` was a circular cutout) |
| `r19_{wren,maelis,sera,ivette,selin}_bust_c1` | **Selected** | Match the redesigned fulls |
| `r20_*_{smile,blush,annoyed,sad,surprised,determined,smirk,worried}` | **Selected** | 48 expressions from the new portraits; `determined`, `smirk` and `worried` are new lead-only variants |
| `{wren,nyx,ivette}.token` (party), `selin.token` (enemy) | **Rebuilt** | From the new portraits |
| `r21_marta_full_c1` | Rejected | Mantle reads well but the robe hangs straight; weaker silhouette |
| `r21_marta_full_c2` | **Selected** | Inverted-bell mantle with votive bells, trailing blue finger strips, raised handbell |
| `r21_marta_{portrait,bust}_c1`, `r21_marta_{smile,annoyed,sad,surprised,determined,smirk,worried}` | **Selected** | Portrait, bust and seven expressions (no `blush` for the antagonist) |

The superseded v1/v2 files are removed. Their CGs are redrawn in round 23.

## Round 22 — Aldina, main heroine (romance lead, #54)

The strongest redesign in the cast: white-silver, royal blue and dawn gold;
upward sunray pauldrons, hip-length ponytail with a streaming ribbon and a wide
cape; a perfectly round sunburst shield as her prop.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `r22_aldina_full_c1`–`c7` | Rejected | Kite or heater shields, or a spiked crown instead of a circlet |
| `r22_aldina_full_c8` | **Selected** | Round sunburst shield, sunray pauldrons, gold-lined blue cape, ribbon |
| `r22_aldina_portrait_c1` | Rejected | Top of the head cropped; circlet read as a crown |
| `r22_aldina_portrait_c2` | **Selected** | Full head in frame, flat circlet |
| `r22_aldina_bust_c1` | **Selected** | New `aldina.bust` slot |
| `r22_aldina_{smile,blush,annoyed,sad,surprised,determined,smirk,worried}` | **Selected** | Full nine-expression set with the neutral portrait |
| `aldina.token` (party) | **Rebuilt** | From the new portrait |
| `r22_heroic_oath_cg_c1`, `r22_aldina_vigil_cg_c1` | **Selected** | ch01 CGs redrawn with the new design; the vigil's explicit fallback follows |
| `r22_aldina_dock_cg_c1` | **Selected** | ch02 `aldina_dock_night.cg` (al2_camp / al2_seen): his hand over hers on the shield cloth |
| `r22_aldina_linen_cg_c1` | **Selected** | ch03 `aldina_linen_dusk.cg` (al3_close): linen shirt, holding hands through tears |
| `r22_aldina_kiss_cg_c1` | **Selected** | ch04 `aldina_cliff_kiss.cg` (al4_kiss_n): mutual cliff-top kiss, dropped gauntlet; suggestive, clothed |

The new ch02–ch04 CGs are wired to their nodes once #54 lands.

## Round 23 — CG redraws for the redesigned heroines

Every CG that shows Wren, Nyx, Maelis, Sera, Ivette or Selin is redrawn with
her identity redesign (rounds 17–21). Beats, cast, ratings and composition stay
the same. References: the heroine's new full, the PC full and the location's
`scene_bg`. Marta has no CGs. Explicit fallbacks follow their base CG.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `r23_arrival_cg_c1` | **Selected** | Maelis in burgundy velvet greets the rain-soaked PC with her wine tray |
| `r23_sera_dance_cg_c1` | Rejected | Added a seated man; the slot's cast is Sera alone |
| `r23_sera_dance_cg_c2` | **Selected** | Mid-turn, veils flaring, tambourine, wink |
| `r23_nyx_pact_cg_c1`, `r23_nyx_pact_sealed_cg_c1` | Rejected | Gold-ringed horns lost in the dark |
| `r23_nyx_pact_cg_c2`, `r23_nyx_pact_sealed_cg_c2` | **Selected** | Throne, violet sigil, horns visible; sealed is consensual power play, both smiling |
| `r23_sera_backroom_cg_c1` | **Selected** | Cellar, coin brow chain and veils |
| `r23_maelis_after_hours_cg_c1` | **Selected** | Pouring wine, silver branch hairpin |
| `r23_wren_cabin_night_cg_c1` | **Selected** | Barge cabin; scarlet scarf, oak-leaf clip, green half-cape |
| `r23_ivette_river_night_cg_c1` | **Selected** | Deck bench, red bandana tails, ochre sash, red lantern |
| `r23_selin_lighthouse_night_cg_c1` | **Selected** | Lamp room; navy storm coat, brass lantern |
| `r23_wren_oath_night_cg_c1` | **Selected** | Moonlit tideline vow |
| `r23_nyx_contract_night_cg_c1` | **Selected** | Glowing contract scroll, fire-script; both smiling |

All are clothed; suggestive ones are mutual and consensual; all cast are adults.

## Round 26 — Aldina, oathbroken (evil route)

`aldina_fallen` is Aldina after she breaks her oath on the evil route
(ch05 `fall`, where she tears off her sun medallion). It is a palette shift, not
a redesign: same face, ponytail, pauldron silhouette, cape and round shield, so
she still reads as Aldina. White-silver becomes blackened gunmetal, royal blue
becomes wine crimson, gold becomes tarnished bronze. Her medallion is pried out
(empty socket), the shield's sun is painted over in black, and a black ribbon
replaces the gold one. Wired on the ch05 beats after the fall: `fall`,
`fall_night`, `fall_bound`, `fall_kneel`. The branches where she takes the sun
back and leaves (`fall_sees`, `fall_refused`) keep her normal portrait.

| Candidate | Verdict | Notes |
| --- | --- | --- |
| `r26_aldina_fallen_full_c1` | Rejected | Torn-off medallion drawn as a hole in the breastplate showing skin; shield sun intact |
| `r26_aldina_fallen_full_c2` | **Selected** | Closed plate with an empty socket, shield painted black with sword gouges |
| `r26_aldina_fallen_portrait_c1` | Rejected | Original portrait reference pulled back the white plate and gold medallion |
| `r26_aldina_fallen_portrait_c2` | **Selected** | Dark plate throughout, cracked empty socket |
| `r26_aldina_fallen_{smirk,annoyed,sad,determined}_c1` | **Selected** | From the selected portrait; cold eyes kept |

Fully clothed, non-sexual; adult (~30).
