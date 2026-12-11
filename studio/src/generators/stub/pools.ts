import type { Ability, CombatRole, CR, DamageType, Skill, SrdClass } from "../../ir/types";

/** Default custom stats every Studio pack declares. */
export const DEFAULT_STAT_DEFS = [
  {
    id: "charm",
    name: { en: "Charm", zh: "魅力" },
    description: { en: "Social allure built through adult encounters. Adds to Charisma social skills.", zh: "通过成人向互动累积的吸引力，加成魅力类社交检定。" },
    min: 0, max: 20, default: 0, kind: "score" as const,
    roll_bonus: { applies_to: ["skill:persuasion", "skill:deception", "skill:performance"], pivot: 0, step: 5, max_bonus: 3 },
  },
  {
    id: "stamina",
    name: { en: "Stamina", zh: "体力" },
    description: { en: "Spent on demanding activities; refills on a long rest.", zh: "进行高强度活动时消耗，长休后回满。" },
    min: 0, max: 10, default: 6, kind: "resource" as const, recovers_on: "long_rest" as const,
  },
];

/** Verbatim blocks from docs/art-slots.md §4 (owned by the art contract). */
export const ART_PROMPT_STYLE = {
  style_ref: "docs/art-bible.md",
  style_char:
    "Modern anime gacha-game character art. Very clean thin lineart, flat cel shading with two soft shadow tones like clean masks, minimal texture, soft pastel-leaning palette, subtle soft rim light. Cute stylized proportions about 6 heads tall with a slightly larger head, soft rounded shapes.",
  style_bg:
    "Anime visual novel background, clean and simplified. Clean flat-shaded anime background style with simple soft gradients and clean shape blocks, reduced fine texture and clutter, soft pastel palette.",
  adult_block: "Clearly grown adult {gender} around {age} years old: {adult_cues}. Mature adult face.",
};

export const SPECIES_TRAITS: Record<string, string> = {
  human: "Round human ears, no horns, no tail, no pointed ears",
  tiefling_bloodline: "Round human ears, no horns, no tail, no pointed ears",
  elf: "Long pointed elf ears",
  half_elf: "Slightly pointed ears",
  dwarf: "Stocky adult dwarf build, braided beard or braided hair",
  half_orc: "Small lower tusks, grey-green skin",
  tiefling: "Curved horns, slender tail",
};

export const ADULT_ANCESTRIES: { id: string; age: [number, number]; apparent: [number, number] }[] = [
  { id: "elf", age: [110, 520], apparent: [22, 35] },
  { id: "half_elf", age: [24, 90], apparent: [22, 38] },
  { id: "human", age: [21, 48], apparent: [21, 48] },
  { id: "dwarf", age: [55, 220], apparent: [28, 50] },
  { id: "half_orc", age: [20, 45], apparent: [21, 42] },
  { id: "tiefling", age: [21, 60], apparent: [21, 45] },
];

export const NPC_ROLES = ["tavern_keeper", "bard", "informant", "smuggler", "guard_captain", "herbalist", "dancer", "merchant", "priestess", "mercenary"];

export const MOTIVATIONS = [
  "keep the {loc} out of debt before the border tax collector returns",
  "find out who has been skimming the caravan tolls",
  "win back a reputation lost in an old scandal",
  "earn enough coin to buy passage beyond the border",
  "protect a secret lover from the watch",
  "outshine a rival in front of the whole {loc}",
  "repay a debt owed to a dangerous patron",
  "learn the truth about a missing sibling",
];

export const SECRETS = [
  "is quietly paying protection money to the bandits on the road",
  "once served the very lord the town despises",
  "keeps a ledger of everyone's debts — and favours",
  "is not as loyal to the border wardens as they claim",
  "has been forging travel writs for refugees",
];

export const VOICE_STYLES = ["teasing", "dry_wit", "warm", "formal", "flirtatious", "blunt", "melancholic", "playful"];

export const VOICE_LINES: Record<string, string[]> = {
  teasing: ["Lost, traveller? Or just looking for trouble with a pretty face?", "You blush easily. I like that."],
  dry_wit: ["Another hero. Wonderful. Mind the floor, the last one bled on it.", "I've seen braver drunks."],
  warm: ["Sit, sit — you look like the road chewed you up.", "First cup is on the house. The second, we'll talk."],
  formal: ["State your business at the border, if you would.", "Courtesy costs nothing here. Everything else does."],
  flirtatious: ["Stay a while longer. The night is young and so is the wine.", "I could be persuaded to show you around."],
  blunt: ["Pay, drink, or leave.", "You fight? Good. We need someone who does."],
  melancholic: ["The border remembers everyone who crosses it.", "Some nights the songs here sound like goodbyes."],
  playful: ["Bet you a silver you can't out-dance me.", "Ooh, a new face. Let's see what you're made of."],
};

export const LOCATION_DESCRIPTIONS: Record<string, string[]> = {
  interior: [
    "Lantern light spills over carved rootwood beams; the air smells of spiced wine and pipe smoke.",
    "Low tables crowd a sunken hearth, and a balcony of woven branches looks down on the common room.",
    "Silk partitions divide the room into private nooks, each lit by a single moth-glass lamp.",
  ],
  exterior: [
    "Lantern-strung walkways wind between the trunks, slick with evening dew.",
    "A moss-cobbled square where caravans unload under the watchful eyes of elven wardens.",
  ],
  district: [
    "A tangle of stalls, shrines and stairways climbing the great trees at the edge of the border.",
    "Narrow lanes of traders and gamblers, where human coin and elven custom uneasily mix.",
  ],
  wilderness: [
    "The old road runs beneath silver-barked trees; somewhere ahead, wolves call to each other.",
    "Ferns swallow the trail; broken wagon wheels mark where the last ambush happened.",
  ],
  dungeon: [
    "Damp stone, old root-tunnels and the drip of water in the dark.",
    "A forgotten cellar whose walls are scratched with smugglers' tallies.",
  ],
};

export const TAVERN_RE = /tavern|inn|酒馆|旅店|hall|lounge|bath/i;
export const OUTDOOR_RE = /street|square|market|lane|road|街|广场|集市/i;
export const WILD_RE = /forest|wood|road|trail|camp|林|森|野/i;
export const DUNGEON_RE = /cellar|cave|crypt|ruin|地窖|洞|遗迹/i;

/** Standard array assignment by class (SRD standard array 15,14,13,12,10,8). */
export const CLASS_PROFILE: Record<SrdClass, {
  hit_die: number; primary: Ability[]; saves: Ability[]; skills: Skill[];
  ac: number; roles: CombatRole[]; weapon: { id: string; name: string; kind: "melee" | "ranged" | "spell"; die: string; type: DamageType; ability: Ability; range?: [number, number] };
  spells?: { id: string; level: number }[];
}> = {
  barbarian: { hit_die: 12, primary: ["str", "con", "dex", "wis", "cha", "int"], saves: ["str", "con"], skills: ["athletics", "intimidation", "perception", "survival"], ac: 14, roles: ["tank", "striker"], weapon: { id: "greataxe", name: "Greataxe", kind: "melee", die: "1d12", type: "slashing", ability: "str" } },
  bard: { hit_die: 8, primary: ["cha", "dex", "con", "wis", "int", "str"], saves: ["dex", "cha"], skills: ["performance", "persuasion", "deception", "insight"], ac: 13, roles: ["support", "controller"], weapon: { id: "rapier", name: "Rapier", kind: "melee", die: "1d8", type: "piercing", ability: "dex" }, spells: [{ id: "vicious_mockery", level: 0 }, { id: "healing_word", level: 1 }, { id: "sleep", level: 1 }] },
  cleric: { hit_die: 8, primary: ["wis", "con", "str", "cha", "dex", "int"], saves: ["wis", "cha"], skills: ["medicine", "religion", "insight", "persuasion"], ac: 16, roles: ["support", "tank"], weapon: { id: "mace", name: "Mace", kind: "melee", die: "1d6", type: "bludgeoning", ability: "str" }, spells: [{ id: "sacred_flame", level: 0 }, { id: "cure_wounds", level: 1 }, { id: "bless", level: 1 }] },
  druid: { hit_die: 8, primary: ["wis", "con", "dex", "int", "cha", "str"], saves: ["int", "wis"], skills: ["nature", "animal_handling", "survival", "medicine"], ac: 13, roles: ["controller", "support"], weapon: { id: "quarterstaff", name: "Quarterstaff", kind: "melee", die: "1d6", type: "bludgeoning", ability: "wis" }, spells: [{ id: "produce_flame", level: 0 }, { id: "entangle", level: 1 }, { id: "cure_wounds", level: 1 }] },
  fighter: { hit_die: 10, primary: ["str", "con", "dex", "wis", "cha", "int"], saves: ["str", "con"], skills: ["athletics", "intimidation", "perception", "acrobatics"], ac: 16, roles: ["tank", "striker"], weapon: { id: "longsword", name: "Longsword", kind: "melee", die: "1d8", type: "slashing", ability: "str" } },
  monk: { hit_die: 8, primary: ["dex", "wis", "con", "str", "cha", "int"], saves: ["str", "dex"], skills: ["acrobatics", "insight", "stealth", "athletics"], ac: 15, roles: ["striker"], weapon: { id: "unarmed_strike", name: "Unarmed Strike", kind: "melee", die: "1d4", type: "bludgeoning", ability: "dex" } },
  paladin: { hit_die: 10, primary: ["str", "cha", "con", "wis", "dex", "int"], saves: ["wis", "cha"], skills: ["athletics", "persuasion", "insight", "religion"], ac: 16, roles: ["tank", "support"], weapon: { id: "longsword", name: "Longsword", kind: "melee", die: "1d8", type: "slashing", ability: "str" } },
  ranger: { hit_die: 10, primary: ["dex", "wis", "con", "str", "int", "cha"], saves: ["str", "dex"], skills: ["survival", "perception", "stealth", "nature"], ac: 14, roles: ["striker"], weapon: { id: "longbow", name: "Longbow", kind: "ranged", die: "1d8", type: "piercing", ability: "dex", range: [150, 600] } },
  rogue: { hit_die: 8, primary: ["dex", "con", "cha", "int", "wis", "str"], saves: ["dex", "int"], skills: ["stealth", "sleight_of_hand", "deception", "acrobatics"], ac: 14, roles: ["striker"], weapon: { id: "shortsword", name: "Shortsword", kind: "melee", die: "1d6", type: "piercing", ability: "dex" } },
  sorcerer: { hit_die: 6, primary: ["cha", "con", "dex", "wis", "int", "str"], saves: ["con", "cha"], skills: ["arcana", "persuasion", "deception", "insight"], ac: 12, roles: ["striker", "controller"], weapon: { id: "fire_bolt", name: "Fire Bolt", kind: "spell", die: "1d10", type: "fire", ability: "cha", range: [120, 120] }, spells: [{ id: "fire_bolt", level: 0 }, { id: "magic_missile", level: 1 }, { id: "charm_person", level: 1 }] },
  warlock: { hit_die: 8, primary: ["cha", "con", "dex", "wis", "int", "str"], saves: ["wis", "cha"], skills: ["deception", "intimidation", "arcana", "investigation"], ac: 13, roles: ["striker", "controller"], weapon: { id: "eldritch_blast", name: "Eldritch Blast", kind: "spell", die: "1d10", type: "force", ability: "cha", range: [120, 120] }, spells: [{ id: "eldritch_blast", level: 0 }, { id: "hex", level: 1 }] },
  wizard: { hit_die: 6, primary: ["int", "con", "dex", "wis", "cha", "str"], saves: ["int", "wis"], skills: ["arcana", "history", "investigation", "insight"], ac: 12, roles: ["controller"], weapon: { id: "fire_bolt", name: "Fire Bolt", kind: "spell", die: "1d10", type: "fire", ability: "int", range: [120, 120] }, spells: [{ id: "fire_bolt", level: 0 }, { id: "sleep", level: 1 }, { id: "shield", level: 1 }] },
};

export const ROLE_CLASSES: Record<CombatRole, SrdClass[]> = {
  tank: ["fighter", "paladin", "barbarian"],
  striker: ["ranger", "rogue", "warlock", "sorcerer"],
  controller: ["wizard", "druid", "bard"],
  support: ["cleric", "bard", "druid"],
};

export const STANDARD_ARRAY = [15, 14, 13, 12, 10, 8];

/**
 * Creature templates adapted from SRD 5.1 stat blocks (renamed for this setting).
 * `match` lists hint keywords that map an outline enemy hint to the template.
 */
export const CREATURE_TEMPLATES: {
  key: string; match: RegExp; name: string; srd: string; size: "small" | "medium" | "large"; type: string; cr: CR;
  ac: number; hp: number; hp_dice: string; speed: number;
  abilities: [number, number, number, number, number, number];
  attacks: { id: string; name: string; kind: "melee" | "ranged"; to_hit: number; damage: string; type: DamageType; reach?: number; range?: [number, number] }[];
  multiattack?: number;
}[] = [
  { key: "giant_rat", match: /rat|鼠/i, name: "Cellar Rat", srd: "Giant Rat", size: "small", type: "beast", cr: "1/8", ac: 12, hp: 7, hp_dice: "2d6", speed: 30, abilities: [7, 15, 11, 2, 10, 4], attacks: [{ id: "bite", name: "Bite", kind: "melee", to_hit: 4, damage: "1d4+2", type: "piercing", reach: 5 }] },
  { key: "bandit", match: /bandit|brigand|raider|匪|强盗/i, name: "Road Brigand", srd: "Bandit", size: "medium", type: "humanoid", cr: "1/8", ac: 12, hp: 11, hp_dice: "2d8+2", speed: 30, abilities: [11, 12, 12, 10, 10, 10], attacks: [{ id: "scimitar", name: "Scimitar", kind: "melee", to_hit: 3, damage: "1d6+1", type: "slashing", reach: 5 }, { id: "light_crossbow", name: "Light Crossbow", kind: "ranged", to_hit: 3, damage: "1d8+1", type: "piercing", range: [80, 320] }] },
  { key: "thug", match: /thug|bruiser|enforcer|打手|流氓/i, name: "Toll Enforcer", srd: "Thug", size: "medium", type: "humanoid", cr: "1/2", ac: 11, hp: 32, hp_dice: "5d8+10", speed: 30, abilities: [15, 11, 14, 10, 10, 11], attacks: [{ id: "mace", name: "Mace", kind: "melee", to_hit: 4, damage: "1d6+2", type: "bludgeoning", reach: 5 }], multiattack: 2 },
  { key: "wolf", match: /wolf|hound|狼/i, name: "Border Wolf", srd: "Wolf", size: "medium", type: "beast", cr: "1/4", ac: 13, hp: 11, hp_dice: "2d8+2", speed: 40, abilities: [12, 15, 12, 3, 12, 6], attacks: [{ id: "bite", name: "Bite", kind: "melee", to_hit: 4, damage: "2d4+2", type: "piercing", reach: 5 }] },
  { key: "cultist", match: /cult|zealot|邪教/i, name: "Ash Devotee", srd: "Cultist", size: "medium", type: "humanoid", cr: "1/8", ac: 12, hp: 9, hp_dice: "2d8", speed: 30, abilities: [11, 12, 10, 10, 11, 10], attacks: [{ id: "scimitar", name: "Scimitar", kind: "melee", to_hit: 3, damage: "1d6+1", type: "slashing", reach: 5 }] },
  { key: "guard", match: /guard|warden|watch|守卫|卫兵/i, name: "Crooked Warden", srd: "Guard", size: "medium", type: "humanoid", cr: "1/8", ac: 16, hp: 11, hp_dice: "2d8+2", speed: 30, abilities: [13, 12, 12, 10, 11, 10], attacks: [{ id: "spear", name: "Spear", kind: "melee", to_hit: 3, damage: "1d6+1", type: "piercing", reach: 5 }] },
  { key: "scout", match: /scout|archer|hunter|斥候|弓/i, name: "Thornwood Scout", srd: "Scout", size: "medium", type: "humanoid", cr: "1/2", ac: 13, hp: 16, hp_dice: "3d8+3", speed: 30, abilities: [11, 14, 12, 11, 13, 11], attacks: [{ id: "shortsword", name: "Shortsword", kind: "melee", to_hit: 4, damage: "1d6+2", type: "piercing", reach: 5 }, { id: "longbow", name: "Longbow", kind: "ranged", to_hit: 4, damage: "1d8+2", type: "piercing", range: [150, 600] }], multiattack: 2 },
  { key: "bandit_captain", match: /captain|leader|boss|头目|首领/i, name: "Brigand Captain", srd: "Bandit Captain", size: "medium", type: "humanoid", cr: "2", ac: 15, hp: 65, hp_dice: "10d8+20", speed: 30, abilities: [15, 16, 14, 14, 11, 14], attacks: [{ id: "scimitar", name: "Scimitar", kind: "melee", to_hit: 5, damage: "1d6+3", type: "slashing", reach: 5 }, { id: "dagger", name: "Dagger", kind: "melee", to_hit: 5, damage: "1d4+3", type: "piercing", reach: 5 }], multiattack: 3 },
  { key: "goblin", match: /goblin|哥布林/i, name: "Mire Goblin", srd: "Goblin", size: "small", type: "humanoid", cr: "1/4", ac: 15, hp: 7, hp_dice: "2d6", speed: 30, abilities: [8, 14, 10, 10, 8, 8], attacks: [{ id: "scimitar", name: "Scimitar", kind: "melee", to_hit: 4, damage: "1d6+2", type: "slashing", reach: 5 }, { id: "shortbow", name: "Shortbow", kind: "ranged", to_hit: 4, damage: "1d6+2", type: "piercing", range: [80, 320] }] },
];

/**
 * Adult gameplay vocabulary. Each tag maps to the skill most naturally tested and a
 * flavour line used by stub text. Keep tags gameplay-shaped (what you *do*), so
 * diversity scoring rewards different play, not different adjectives.
 */
export const NSFW_TAG_SKILL: Record<string, { skill: Skill; ability: Ability; flavour: string }> = {
  seduction: { skill: "persuasion", ability: "cha", flavour: "a slow game of glances and promises" },
  dance: { skill: "performance", ability: "cha", flavour: "a close, heated dance in front of the crowd" },
  wager: { skill: "sleight_of_hand", ability: "dex", flavour: "a bet where the stakes are more than coin" },
  massage: { skill: "medicine", ability: "wis", flavour: "easing knotted muscles with practised hands" },
  bath: { skill: "insight", ability: "wis", flavour: "a shared soak in the steaming root-baths" },
  endurance: { skill: "athletics", ability: "con", flavour: "a contest of who gives in first" },
  tease: { skill: "deception", ability: "cha", flavour: "a game of almost-touches and denials" },
  drinking: { skill: "athletics", ability: "con", flavour: "a drinking game with forfeits" },
  roleplay: { skill: "performance", ability: "cha", flavour: "playing parts in a private fantasy" },
  bondage: { skill: "sleight_of_hand", ability: "dex", flavour: "silk ties and trust, negotiated up front" },
  dominance: { skill: "intimidation", ability: "cha", flavour: "a negotiated struggle for control" },
  stealth_tryst: { skill: "stealth", ability: "dex", flavour: "a tryst that must not be overheard" },
  bargain: { skill: "persuasion", ability: "cha", flavour: "a favour traded for a favour, terms set by you" },
  manipulation: { skill: "deception", ability: "cha", flavour: "a willing partner steered toward your ends" },
  corruption: { skill: "persuasion", ability: "cha", flavour: "coaxing a principled partner, eyes open, into indulgence" },
  power_play: { skill: "intimidation", ability: "cha", flavour: "an agreed game of command and surrender with real stakes" },
  leverage: { skill: "insight", ability: "wis", flavour: "pleasure freely traded for secrets and favours" },
  temptation: { skill: "persuasion", ability: "cha", flavour: "an offer they want to accept and should not" },
};
export const NSFW_TAGS = Object.keys(NSFW_TAG_SKILL);
/** Consensual but morally dark vocabulary; keep in sync with DARK_NSFW_TAGS in the analyzer. */
export const DARK_TAGS = ["manipulation", "corruption", "power_play", "leverage", "bargain", "temptation"];
export const WARM_TAGS = NSFW_TAGS.filter((t) => !DARK_TAGS.includes(t));
