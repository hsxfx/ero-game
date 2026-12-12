# Art Bible

Style authority for every character and scene asset in the content packs.
Slot sizes, file naming and prompt templates live in [`art-slots.md`](art-slots.md).

## 中文摘要

本文是内容包所有角色与场景美术的风格依据。下面的英文正文为准，本节只做摘要。出图提示词保持英文（生成器对英文最稳定）；玩家看得到的名字一律用中文别名（见 [`art-slots.md`](art-slots.md) 的 `label` 字段）。

**硬性规则（违反即淘汰）**

1. **只画成年人。** 画面里每个角色都是成年人（18 岁以上，观感 20 岁以上）。每条角色提示词都写明成年特征，每张候选图选用前都要过审核清单。凡是看起来像未成年的图，直接删除，不做修改。
2. **主角是人类外观。** 默认主角是人类，或外观完全是人类的提夫林混血：圆耳朵、无角、无尾、人类肤色与眼睛，绝不画成精灵。
3. **不使用第三方 IP。** 不出现官方 D&D／Pathfinder 角色、徽标、设定符号或真实画师名。
4. **图里不烘焙可读文字。** 招牌只用图形；界面文字由运行时渲染。
5. **可替换。** 每张图都填一个已声明的槽位；游戏逻辑只引用槽位 id，不引用文件路径。

**风格支柱**

- 日系动画／手游立绘风格，大而有神的眼睛，简洁的鼻和嘴。
- 线条干净：细而均匀的线稿，形体闭合，剪影简洁。
- 柔和的“面具式”阴影：平涂底色，加一到两层边缘干净的柔和阴影，再加一道柔和轮廓光。
- 可爱比例：头部略大、形体圆润、表情温暖。不画 Q 版或超变形身体，也不画显幼的身材。
- 精致完成度：服饰分层（内外衣、镶边、缝线、扣件、小饰品），材质可辨（布、皮、金属），眼睛有高光，脸部有暖色主光，表情有光影。
- 场景完整有氛围：前景遮挡、中景主体、远景纵深，带叙事道具；光束、灯火、雾气、柔光。几乎每个可进入的地点都有自己的场景图，白天／夜间版本按剧情需要提供。
- 分辨率：背景与 CG 2560×1440，全身与半身 1296×1728，经 Real-ESRGAN 放大。

**比例：可爱与成年的平衡**

可爱靠头部大小和柔和的形体实现，身体始终是成年人。全身立绘的目标是 6–7 头身（6.5 最佳），**下限 6 头身**。生成器常把苗条角色画到 7 头身，可以接受。每个角色至少写两条成年特征：成年体格、成熟的脸部结构（下颌、颧骨）、与年龄相符的细节，以及明确的年龄数字。

**色彩与光照**：角色用柔和、略偏粉彩的饱和度，第一章的点缀色是奶油色加森林绿。背景对比和细节都低于角色，暖色室内光配冷色阴影。

**审核清单（每张候选图都要过）**：成年观感、风格、比例、解剖（手、握持、眼睛）、槽位规格、设定（主角是人类外观，精灵有尖耳）、无文字无水印。

**事件 CG 分级**

- 年龄规则对画面中每个角色都适用，任何分级都一样。
- **必须有明确同意。** 黑暗、权力游戏等主题可以有，但不画、也不暗示缺乏同意的内容。
- **恶徒线的恶行不进入分级内容。**
- 分级高于 `sfw` 的槽位必须标 `consent: true`。
- 最高分级的图产出前借用低一级的图（`fallback_of`），运行时不会出现空图。

**第一章角色表**见 §5。玩家可见的中文名来自章节数据（`studio/characters`、`studio/items.json` 等），其余（CG 标题、界面）在 `art/labels.json` 中维护。

## 1. Hard rules (reject on violation)

1. **Adults only.** Every depicted character is an adult (18+, and reads as 20+).
   Each character prompt must state adult cues, and every candidate is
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
6. **Prompts in English, player-visible names in Chinese.** Prompt templates stay
   English for the generator. Anything a player sees (gallery titles, item and
   location names) uses the slot's zh-CN `label`, never the snake_case id.

## 2. Style pillars

| Pillar | Means | Avoid |
| --- | --- | --- |
| Anime | Modern anime / gacha-sprite look, large expressive eyes, simple nose and mouth | Western comic realism, 3D render look, photoreal skin |
| Clean | Thin even lineart, closed shapes, uncluttered silhouettes | Sketchy lines, heavy texture, noise, painterly smudging on characters |
| Soft mask-like shading | Flat cel base + 1–2 soft shadow tones cut as clean shape "masks", one soft rim light | Airbrushed gradients on characters, hard black shadows, glossy specular overload |
| Cute proportions | Slightly enlarged head, rounded forms, soft faces, warm expressions | Comedic chibi, super-deformed (SD) bodies, youthful body types |
| Finished detail | Splash-art finish: layered costumes (under/over garments, trims, stitching, buckles, small accessories), readable materials (fabric, leather, metal), rendered eyes with catchlights, warm key light on faces and expressions | Flat unfinished sprites, outfits that are one color block, dead-eyed faces |
| Atmospheric scenes | Complete locations with foreground framing, midground set and distant depth; story props; light shafts, lanterns, haze, bloom; day/night versions where the story needs them | Empty boxes, single-plane backdrops, flat even lighting |

### Proportions: the cute/adult balance

"Cute, lower head-to-body ratio" is achieved through **head size and shape softness**,
never through a child-like body.

| Slot | Target height | Floor |
| --- | --- | --- |
| `full` sprite | 6–7 heads (6.5 preferred) | **6 heads** — below this, candidates read as young or comedic chibi (observed in early review rounds) |

The current generator drifts to about 7 heads for slender characters even when
asked for 6. Accept 7 rather than forcing a smaller figure; cuteness comes from
the face and soft shapes.
| `bust` / `portrait` | n/a (crop) | Adult facial structure must be legible at this crop |

Mandatory adult cues (at least two per character, stated in the prompt):

- Adult body build: broad shoulders / adult torso (men); defined waist and adult
  figure (women).
- Mature facial structure: defined jaw, cheekbones, mature eye shape (less round).
- Age-coded details: stubble, adult hairstyle, confident posture.
- A stated age in the prompt ("27 years old", "around 28").

### Heroine identity (leads vs NPCs)

Romanceable or story-lead women must read apart from NPCs at thumbnail size and
in silhouette alone. Each lead gets:

- **A signature color pair** that no other cast member in her chapter uses as
  a main color.
- **A silhouette hook**: a shape visible in a black fill, such as a streaming
  scarf, a flared collar, big horns, veils or a long storm coat.
- **One unique prop or ornament** that reappears in her portrait, bust and CGs.

These never change the chapter data's core look (species, hair, eyes, age, the
props it names); they add costume on top. NPCs stay simpler: one main color, a
plain silhouette, few accessories. Leads get the full expression set
(`neutral`, `smile`, `blush`, `annoyed`, `sad`, `surprised`, `determined`,
`smirk`, `worried`).

| Lead | Signature colors | Silhouette hook | Unique piece |
| --- | --- | --- | --- |
| `aldina` (main heroine) | White-silver + royal blue + dawn gold | Upward-flaring sunray pauldrons, hip-length ponytail with a streaming gold ribbon, wide blue cape | Perfectly round gold sunburst shield (never kite-shaped), slim gold circlet; extra `bust` slot |
| `aldina_fallen` (Aldina, evil route) | Blackened gunmetal + wine crimson + tarnished bronze | Same pauldrons, ponytail and cape as `aldina`; black ribbon, torn crimson cape | Same round shield painted black and gouged, sun medallion pried out (empty socket), no circlet; `full`, `portrait` + `smirk`, `annoyed`, `sad`, `determined` |
| `wren` | Forest green + scarlet | Asymmetric hooded half-cape, long scarlet scarf | Copper oak-leaf hair clip |
| `brom` | Crimson + steel silver | Greataxe over one shoulder, streaming crimson sash, single steel pauldron | Wolf-fang earring (left ear), crimson sash knot |
| `nyx` | Black + crimson, violet fire | Huge swept horns with gold rings, bat-wing collar, knee-length hair | Orbiting violet fire-script, floating grimoire |
| `maelis` | Burgundy + cream + silver | Long velvet gown with sheer bell sleeves and side drape | Silver-branch hairpin (the Silver Branch tavern) |
| `sera` | Teal + gold | Flaring veil scarves, coin hip belt | Gold coin brow chain, tambourine |
| `ivette` | Red + ochre | Streaming bandana tails, tall ferry pole | Red ferry lantern, rope coil |
| `selin` | Navy + cream + lantern gold | Long open oilskin storm coat, tall collar | Glowing brass storm lantern |
| `marta` (antagonist) | Bone-white + faded sea-blue + brass | Mantle flaring like an inverted bell, long trailing blue finger strips | Raised brass handbell, votive bells on the mantle |
| `rowena` (antagonist, romanceable) | Ivory + black + silver | Tall stiff collar fanning behind her head like folded falcon wings, short ivory shoulder cape | White falcon on a black falconer's gauntlet (left hand), silver falcon brooch |

### Scene coverage

Every location the player can enter has its own `scene_bg`; scenes don't borrow
another room's background. Add `.night` / `.dusk` / `.dawn` variants when the
story visits the place at that time. New chapters declare a `scene_bg` for each
location by default.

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
| `maelis` | Tavern keeper (elf), romanceable | Adult elven woman who looks ~40, auburn braided low bun with a silver-branch hairpin, amber eyes, silver ear cuffs; burgundy velvet bodice with silver filigree over a cream lace blouse with sheer bell sleeves, long burgundy skirt, silver-embroidered apron panel, antique silver keys, wine-dark shawl, glowing ward-rune ring on the wrist |
| `sera` | Patron/barmaid-dancer (half-elf), romanceable | Adult half-elf woman ~27, copper-red wavy bob with a gold coin brow chain, blue eyes, eyeliner + red lipstick, white off-shoulder blouse, teal corset and short skirt with long teal/gold veil scarves, coin hip belt, gold bangles and choker, ankle bells, tambourine |
| `brom` | Patron, mercenary veteran (human), recruitable tank, beautiful-girl lead | Adult woman ~28, tall athletic womanly build, long silver-white high ponytail tied with a streaming crimson cord, gold-amber eyes, thin scar through the left brow, steel pauldron on the left shoulder, dark leather cuirass cinched at the waist, crimson sash, two-handed greataxe, wolf-fang earring |
| `oswin` | Patron, informant (human) | Adult man ~45, thin mustache + goatee, plum hooded coat, rings, ledger |
| `rhaedric` | Antagonist, corrupt border captain (elf) | Adult elven man who looks ~45, black hair with silver temples, violet eyes, dark teal thorned armor, fur-collared cape, curved saber |
| `aldina` | Main heroine, paladin (human), recruitable + romance lead | Adult woman ~30, hip-length golden ponytail with dawn-gold ribbon, slim gold circlet, pale blue-grey eyes, white-silver sunray plate, sun tabard (no text), royal-blue cape with gold lining, round sunburst shield |
| `nyx` | Evil-path cultist sorceress (tiefling), recruitable + romanceable | Adult woman ~30, lavender skin, very large swept-back black horns with gold rings and chains, spaded tail with a gold band, knee-length dark purple waves, gold eyes; black robe with a tall crimson-lined bat-wing collar, corset with gold sigil clasps, ragged crimson sleeves, gold occult jewelry; violet flame with orbiting fire-script, floating grimoire |
| `tamsin` | Barmaid (human), romanceable | Adult woman ~26, auburn fluffy ponytail, freckles, cream blouse + apron, charcoal pencil |
| `vesna` | Bathhouse masseuse (human), romanceable | Adult woman ~34, curvy, strong arms, chestnut curls in a headscarf, linen wrap, sleeves rolled to the shoulder |
| `faelan` | Honest gate sergeant (elf) | Adult elven man (looks late 20s), brown warrior braid, silver-green guard armor, oath-engraved shield (no text) |
| `gorrick` | Smuggler boss (human) | Adult man ~41, bald, iron jaw plate, scarred arms, studded leather |
| `thalorin` | Gate captain (elf) | Adult elven man (looks ~40), black hair tied back, cold eyes, polished silver-green breastplate |
| `wren` | Loyal retainer companion (human rogue), recruitable | Adult woman 23, petite but about 7 heads with an adult face; chestnut bob with a thin side braid, hazel eyes, freckles, small fang; copper oak-leaf hair clip; long scarlet scarf, asymmetric forest-green hooded half-cape, tooled brown leather cuirass under a short forest-green tabard with the PC's crest; twin short swords at the hips, hand crossbow |
| PC crest | Worn by the PC's household (Wren's tabard) | Cream oak leaf over a crossed sword on forest green (matches the PC's cloak); never with text |
| `bandit`, `thug` | Black Cloth smugglers (human) | Adult men; black cloth headwrap or armband; patched leather (bandit) / studded vest, top knot (thug) |
| `guard` | Thornveil rank-and-file guard (elf) | Adult elven man; closed-cheek silver-green leaf-crest helmet, chain shirt, spear; no braid (that is Faelan) |
| `cellar_rat` | Giant cellar rat (beast) | Dog-sized, matted grey-brown fur, red eyes, yellow incisors |
| `tavern_exterior` | Scene | Timber + pale stone elven inn, curved roof with leaf carvings, crescent-moon-and-cup sign (no text), ivy with lilac flowers, palisade and watchtower, pine forest, dusk |
| `tavern_interior` | Scene | Living-wood pillars, curved bar with bottles, round tables, stone hearth, lute on small stage, curved stairs, round night windows |

Current selected references: see the manifest
[`packs/ch01_elven_border_tavern/art/art_slots.json`](../packs/ch01_elven_border_tavern/art/art_slots.json).

### Chapter 2 cast and locations (Ashen Ford)

Chapter 2 reuses every chapter 1 character from the chapter 1 slots; only new
cast and locations live in
[`packs/ch02_ashen_ford/art/art_slots.json`](../packs/ch02_ashen_ford/art/art_slots.json).

| Id | Role | Look anchors |
| --- | --- | --- |
| `mordrey` | Toll master, chapter antagonist (human) | Adult man ~55, short neat grey-white hair, clean-shaven, grey standing-collar robe-coat, a single black glove on the left hand, teacup |
| `ivette` | Ferry captain, recruitable + romanceable (human) | Adult woman ~31, tan skin, dark brown curls under a red bandana with long streaming tails, gold hoop earring, round human ears, rope scars on the forearms; open cream shirt, worn leather vest, wide fringed ochre sash, rope coil over the shoulder, small red ferry lantern, tall ferry pole, short bow, skinning knife |
| `natalia` | Toll-house clerk, romanceable (human) | Adult woman ~31, black bun with a pencil through it, gold spectacles, crimson cinched coat, ink-stained fingers, ledger |
| `corin` | Debt-ridden dock gambler (human) | Adult man ~33, chestnut hair, freckles, dark circles, stubble, worn vest, a die |
| `hook_dorn` | Dock enforcer (enemy) | Adult man ~40, black beard, iron hook on the left hand, studded jerkin |
| `warden_sergeant` | River-watch sergeant (elf, enemy) | Adult elven woman, silver-blue hair, blue-grey scale armour, heron crest |
| `river_barge`, `barge_cabin` | Scenes | Wide river barge on misty water; lantern-lit wooden cabin with a round porthole |
| `ashen_ford` (+ `.dawn`) | Scene | Grey-shingled river town on a ford, ash-pale stone, ferry ropes, mountains |
| `toll_house`, `toll_warehouse` | Scenes | Stone toll office with ledgers and a weighing scale; crate-stacked bonded warehouse |
| `ford_docks` (+ `.night`) | Scene | Plank docks with red lanterns and moored barges; the night variant is moonlit with mist |

### Chapter 3 cast and locations (Saltmist Harbor)

Chapter 3 inherits chapters 1 and 2 (Brom, Wren, Ivette and the rest come from
their own chapters); new slots live in
[`packs/ch03_saltmist_harbor/art/art_slots.json`](../packs/ch03_saltmist_harbor/art/art_slots.json).

| Id | Role | Look anchors |
| --- | --- | --- |
| `vessa` | "Tide Master", Black Cloth boss and Blacktide captain (human), romanceable | Adult woman 47, short and broad-shouldered, fine sea-wind lines, long grey-white braid over the chest, deep navy captain's coat with gold trim, shell ring on the right little finger, tin cup |
| `karan` | Brom's old company captain, Vessa's bodyguard (human, enemy `karan_boss`) | Adult man 52, tall and lean, scar down the **left** cheek from brow to jaw, short grey-white beard, charcoal coat with a silver wolf-fang pin, sheathed longsword |
| `selin` | Lighthouse keeper and night-watch captain (human), romanceable (enemy `selin_watch` on the evil path) | Adult woman 29, tall, tousled short flaxen hair, freckles, grey-green eyes, long open navy oilskin storm coat with a tall collar, cream cable-knit turtleneck, leather watch vest with a brass lantern badge, glowing brass storm lantern at the hip, short crossbow, logbook, tall sea boots |
| `anchor_hand` | "Anchor-hand" Gro (enemy) | Huge bald adult man, black beard, tarred sleeveless vest, small anchor on the shoulder |
| `blacktide_sailor`, `harbor_watch` | Rank-and-file foes | Black headwrap and striped shirt; round watch helmet, grey-blue gambeson, lantern badge |
| `river_mouth` | Scene (morning) | River channels fanning into sea mist, a cargo sailboat with gulls on the mast |
| `saltmist_harbor` (+ `.night`, `.dawn`) | Scene | Crane arms, fish jetties, fishing boats, the black three-master offshore, a headland lighthouse; dawn is low tide with a wreck's mast |
| `blacktide_cabin`, `blacktide_deck` | Scenes | Lamp-lit captain's cabin with the pinned sea chart; night deck with black sails and whale-oil barrels |
| `broken_mast`, `broken_mast_pit`, `broken_mast_roof` | Scenes | Low-beamed tavern around a snapped mast; the rust-sand fighting pit out back; the tiled roof at night over the harbor |
| `lighthouse` (+ `.night`) | Scene | Lamp room with the great lens, logbook and crossbow, harbor through tall windows |
| `old_pier`, `harbor_dungeon` | Scenes | Rotten abandoned pier in fog; salt-frosted harbor-office cell |

### Chapter 4 cast and locations (Sunken Bell Isle)

Chapter 4 inherits chapters 1–3 (Nyx and Wren come from chapter 1); new slots
live in [`packs/ch04_sunken_bell/art/art_slots.json`](../packs/ch04_sunken_bell/art/art_slots.json).

| Id | Role | Look anchors |
| --- | --- | --- |
| `marta` | "Bell Mother", high priestess of the old-god cult (human), antagonist | Adult woman 58, tall and thin, very short cropped silver hair, deep gentle crow's feet, bone-white layered linen robe with a stiff mantle flaring like an inverted bell (sea-blue wave stitching, small bronze votive bells on the edge), iron waist chain with a brass handbell, every finger wrapped in faded blue cloth with strips trailing to the knees, bare feet |
| `hedda` | Net Horn village headwoman (human) | Adult woman 61, short and stocky, sea-tanned face, grey hair tied with net twine, dried kelp in the mouth, oilskin apron, left little finger half missing |
| `ilsa` | Net mender, this year's "bell tithe" (human) | Adult woman 24, about 7 heads, lean, raggedly hacked black hair, shell earplug in the **left** ear, rope-scar knuckles on the right hand, rolled linen sleeves |
| `bell_warden` | Oren the bell warden (enemy) | Huge bald man, bare chest of bell-shaped brand scars, iron bell clapper |
| `barto_militia` | Barto, Hedda's son (enemy on the evil path) | Burly man in his thirties, tanned, curly black hair, oilskin vest, harpoon |
| `bell_cultist`, `net_militia` | Rank-and-file foes | Grey-hooded cultist with wax earplugs; oilskin fisherman with a harpoon |
| `open_sea` | Scene | Ink-blue sea from a sloop's bow, dead fish in the bow wave, the bell-shaped black island on the horizon |
| `sunken_bell_isle` (+ `.night`, `.dawn`) | Scene | Keel-rib jetty with a bell on every piling, black cliffs, a plain grey temple on top |
| `cliff_temple`, `cliff_edge`, `temple_steps` | Scenes | Idol-less temple with the hanging bell mould and worn cushions; cliff edge over the sunken roof; candle-lined stone steps at dusk |
| `net_village`, `isle_lodging`, `nyx_room` | Scenes | Net drying ground; plain lodging room with an open window; Nyx's dark room lit by floating violet fire script |
| `drowned_nave`, `tideline`, `sea_cave`, `stone_hut` | Scenes | Knee-deep nave with the barnacled bell and candle ring; moonlit black-sand tideline; seaweed-curtained cave; damp stone cell |

### Chapter 5 cast and locations (Falcon City 白隼城)

Chapter 5 inherits chapters 1–4 (Aldina, Wren, Lyria, Nyx, Brom and Ivette come
from their own chapters); new slots live in
[`packs/ch05_falcon_city/art/art_slots.json`](../packs/ch05_falcon_city/art/art_slots.json).

| Id | Role | Look anchors |
| --- | --- | --- |
| `rowena` | Regent of Falcon City, chapter antagonist (human), romanceable | Adult woman 44, jet-black severe bun with silver temple streaks, dark-grey measuring eyes; ivory regent's gown with a falcon-wing stand-up collar, short ivory cape lined black, black silk skirt panels, silver falcon brooch, black falconer's gauntlet on the left hand with a white falcon |
| `cassian` | Masked arena champion (human), romanceable | Adult man 32, dark curly hair, silver falcon half-mask, chin scar, bare-chested with bronze skin, red silk sash, twin scimitars |
| `willow` | Silverbough envoy, Lyria's old captain (elf) | Mature elf woman (looks ~40), silver-grey braid coiled at the nape, green eyes, leaf cuff on a pointed ear, dark green ranger's cloak, short bow |
| `hesse` | Archivist (human) | Elderly man 66, short white hair and beard, round wire spectacles, frayed brown scholar's robe, brass key ring |
| `sebald` | Dawn Hall priest, Aldina's mentor (human) | Gaunt man 62, short silver-white hair, robe washed to grey, gold rising-sun pendant under his right hand, limp |
| `falcon_city` (+ `.dawn`) | Scene | White canal city of white walls and roofs, north-facing stone falcons on the wall, the tower with the covered ballista |
| `river_delta`, `envoy_house`, `falcon_hall`, `feather_yard` | Scenes | Delta approach by boat; Silverbough envoy house on a canal; the regent's white audience hall; the arena yard |
| `archive`, `dawn_hall` (+ `.night`), `halfblood_lane`, `regent_ballroom`, `falcon_tower` (+ `.night`) | Scenes | Ledger archive; the paladin hall with the empty stone altar; the half-blood quarter's laundry-strung lane; masquerade ballroom; the siege tower and its ballista platform |
| `falcon_market`, `fish_alley` (`.dusk`), `falcon_inn_room`, `falcon_rooftops` (`.dusk`), `archive_vault`, `halfblood_laundry`, `regent_balcony` (`.night`), `rowena_study` (`.night`), `tower_armory`, `water_gate` (`.dawn`) | Scenes (coverage) | Canal market of white stalls; fish-market back alley; inn room with Lyria's bow on the sill; white rooftops; archive cellar with the triple-locked door; laundry house; ballroom balcony; map-walled study with the falcon perch; tower pay-chest armory; the canal water gate out of the city |

## 6. Event CGs

`cg` art (see `art-slots.md`) follows the same style pillars, the same age
checklist and the same 6-head floor, with no exceptions. Extra hard rules:

1. The §1 age rule applies to every character in frame, at every rating.
2. **Consent is mandatory.** Dark or power-play *themes* are fine (for example
   the evil-path pact with Nyx), but no CG may depict or imply a lack of consent.
3. **Evil-path villainy stays out of rated content.** Cruelty, bribery, burning
   villages and threats are depicted at the base rating.
4. Every slot rated above `sfw` sets `consent: true`, and its review checks both
   rules 1 and 2.
5. Until art for the top rating exists, that slot is a selected fallback that
   reuses the next rating's file (`fallback_of`; see `docs/art-slots.md` § CG
   variants). The current image generator only covers the lower ratings; other
   art comes from a separate pipeline and passes the same checklist before it
   replaces the fallback file.

Review add-on for CGs: faces match the selected portraits (no age drift, which
was seen in `sera_dance` v1/v2), the frame is full 16:9 with no bars, and the
outfits match the sprites.
