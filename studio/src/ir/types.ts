// Studio internal model (not the pack format). JSON Schemas in src/ir/schema/ are its source of
// truth; src/runtime/compile.ts turns it into the runtime pack defined in packs/schema/.

export type Id = string;
export type Text = string | Record<string, string>;
export type Ability = "str" | "dex" | "con" | "int" | "wis" | "cha";
export type Skill =
  | "acrobatics" | "animal_handling" | "arcana" | "athletics" | "deception"
  | "history" | "insight" | "intimidation" | "investigation" | "medicine"
  | "nature" | "perception" | "performance" | "persuasion" | "religion"
  | "sleight_of_hand" | "stealth" | "survival";
export type AbilityScores = Record<Ability, number>;
export type Duration = "scene" | "encounter" | "short_rest" | "long_rest" | "chapter" | "permanent";
/** "pc" | "party" | npc/companion id */
export type Target = string;
/** ability:<ab> | skill:<skill> | save:<ab> | attack | damage | ac | initiative | stat:<id> */
export type ModifierKey = string;

export type Effect =
  | { op: "stat"; target: Target; stat: Id; delta: number }
  | { op: "modifier"; id?: Id; target: Target; key: ModifierKey; delta: number; duration: Duration; label?: Text }
  | { op: "advantage"; target: Target; key: ModifierKey; mode: "advantage" | "disadvantage"; duration: Duration }
  | { op: "flag"; flag: Id; value: boolean | number | string; mode?: "set" | "add" }
  | { op: "relationship"; relationship: Id; delta: number }
  | { op: "hp"; target: Target; amount: number | string; kind?: "heal" | "damage" | "temp" }
  | { op: "item"; item: Id; count: number }
  | { op: "gold"; delta: number }
  | { op: "xp"; amount: number }
  | { op: "companion"; companion: Id; action: "join" | "leave" }
  | { op: "branch"; branch: Id };

export type Path = "heroic" | "evil" | "neutral";
export type AlignmentTag = "lawful" | "chaotic" | "good" | "evil";

/** Character leaning: companions may be heroic, grey (neutral) or evil. */
export interface CharacterAlignment {
  lean: Path;
  tags?: AlignmentTag[];
}

export type Condition =
  | { flag: Id; eq?: boolean | number | string; gte?: number; lte?: number }
  | { stat: Id; target?: Target; gte?: number; lte?: number }
  | { relationship: Id; gte?: number; lte?: number }
  | { companion_in_party: Id }
  | { branch: Id; chosen?: boolean }
  | { branch_group: Id; decided?: boolean }
  | { path: "heroic" | "evil" }
  | { all: Condition[] }
  | { any: Condition[] }
  | { not: Condition };

export type MoralResult = "good" | "grey" | "evil";
export type MoralWeights = Record<MoralResult, number>;
export type DieSize = "d4" | "d6" | "d8" | "d10" | "d12" | "d20";

export interface MoralRow {
  check?: "success" | "failure" | "crit_success" | "crit_failure" | "any";
  moral: MoralResult | "any";
  text?: Text;
  effects?: Effect[];
  goto?: Goto;
}

export interface MoralDie {
  die?: DieSize;
  weights: MoralWeights;
  alignment_bias?: boolean;
  shifts?: { when: Condition; good?: number; grey?: number; evil?: number }[];
  table: MoralRow[];
}

export interface Provenance {
  generator?: string;
  version?: string;
  seed?: string;
  score?: number;
  /** Hand-edited: regeneration keeps this record as is. */
  edited?: boolean;
  /** Content hash at generation time (core/edits.ts); a record that no longer matches it was edited by hand. */
  hash?: string;
}

export type BeatKind = "intro" | "hook" | "twist" | "climax" | "resolution" | "side" | "recruit";

export interface Beat {
  id: Id;
  order: number;
  kind: BeatKind;
  title: Text;
  summary: Text;
  tone?: string[];
  optional?: boolean;
  location_ids: Id[];
  npc_ids?: Id[];
  companion_ids?: Id[];
  check_ids?: Id[];
  encounter_ids?: Id[];
  nsfw_beat_ids?: Id[];
  scene_ids?: Id[];
  path?: Path;
  moral_die?: MoralDie;
  branch_group_ids?: Id[];
  variants?: { branch_id?: Id; path?: Path; summary: Text }[];
  requires?: Condition;
  sets_flags?: Id[];
  notes?: string;
  /** Last main beat: chapter wrap-up. Compiled to chapters[].wrap_node. */
  wrap?: boolean;
  provenance?: Provenance;
}

export interface Location {
  id: Id;
  name: Text;
  description: Text;
  kind: "interior" | "exterior" | "district" | "wilderness" | "dungeon";
  parent_id?: Id;
  exits?: { to: Id; label?: Text; requires?: Condition }[];
  ambient_tags?: string[];
  rest?: "none" | "short" | "long";
  bg_art_slot?: Id;
  provenance?: Provenance;
}

export interface Voice {
  style: string;
  sample_lines?: Text[];
}

export interface Npc {
  id: Id;
  name: Text;
  ancestry: string;
  adult: true;
  age: number;
  apparent_age?: number;
  pronouns?: string;
  role: string;
  motivation: Text;
  bio?: Text;
  alignment?: CharacterAlignment;
  /** English visual description for art prompts (not shown to players). */
  appearance?: string;
  secret?: Text;
  voice: Voice;
  home_location_id?: Id;
  stat_block_id?: Id;
  attitude?: "hostile" | "unfriendly" | "indifferent" | "friendly" | "helpful";
  art_slot_ids?: Id[];
  nsfw_prefs?: string[];
  /** Protagonist-POV intros that change by story stage (storybook-log-ui sibling). */
  storybook?: StorybookIntro[];
  provenance?: Provenance;
}

export type StorybookStage = "meet" | "party" | "climax" | "wrap";

export interface StorybookIntro {
  stage: StorybookStage;
  text: Text;
  requires?: Condition;
}

export type DamageType =
  | "acid" | "bludgeoning" | "cold" | "fire" | "force" | "lightning" | "necrotic"
  | "piercing" | "poison" | "psychic" | "radiant" | "slashing" | "thunder";

export interface Attack {
  id: Id;
  name: Text;
  kind: "melee" | "ranged" | "spell";
  to_hit: number;
  reach_ft?: number;
  range_ft?: [number, number];
  damage: string;
  damage_type: DamageType;
  save?: { ability: Ability; dc: number; half_on_success?: boolean };
}

export type CombatRole = "tank" | "striker" | "controller" | "support";
export type SrdClass =
  | "barbarian" | "bard" | "cleric" | "druid" | "fighter" | "monk"
  | "paladin" | "ranger" | "rogue" | "sorcerer" | "warlock" | "wizard";

export interface Companion {
  id: Id;
  name: Text;
  ancestry: string;
  adult: true;
  age: number;
  apparent_age?: number;
  pronouns?: string;
  class: SrdClass;
  background?: string;
  level: number;
  abilities: AbilityScores;
  hp_max: number;
  ac: number;
  speed: number;
  proficiency_bonus: number;
  saving_throws: Ability[];
  skills: Skill[];
  attacks: Attack[];
  spells?: { id: Id; level: number; slots_per_long_rest?: number }[];
  combat_role: CombatRole[];
  ai: {
    default_stance: "follow" | "attack" | "defend";
    target_priority?: ("nearest" | "lowest_hp" | "highest_threat" | "caster" | "attacking_pc")[];
    heal_threshold?: number;
    retreat_threshold?: number;
  };
  voice: Voice;
  motivation: Text;
  bio?: Text;
  alignment?: CharacterAlignment;
  /** English visual description for art prompts (not shown to players). */
  appearance?: string;
  banter?: { trigger: "combat_start" | "low_hp" | "victory" | "idle" | "location_enter" | "nsfw_after"; location_id?: Id; line: Text }[];
  /** `carried`: already in the party from an earlier chapter; nothing in this pack recruits them. */
  recruit: { beat_id: Id; requires?: Condition; carried?: true };
  relationship_id?: Id;
  art_slot_ids?: Id[];
  nsfw_prefs?: string[];
  /** Protagonist-POV intros that change by story stage (storybook-log-ui sibling). */
  storybook?: StorybookIntro[];
  provenance?: Provenance;
}

export type CR = "0" | "1/8" | "1/4" | "1/2" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" | "10";

export interface Creature {
  id: Id;
  name: Text;
  size: "tiny" | "small" | "medium" | "large" | "huge" | "gargantuan";
  type: string;
  cr: CR;
  xp: number;
  ac: number;
  hp: number;
  hp_dice: string;
  speed: number;
  abilities: AbilityScores;
  saving_throws?: Record<string, number>;
  skills?: Record<string, number>;
  attacks: Attack[];
  multiattack?: number;
  traits?: { id: Id; text: Text }[];
  srd_source?: string;
  /** SRD spell ids (runtime/data/srd/spells.json); hostile casters use them via the runtime's MonsterSpells. */
  spells?: Id[];
  spell_slots?: Record<string, number>;
  spellcasting_ability?: Ability;
  condition_immunities?: string[];
  art_slot_ids?: Id[];
  provenance?: Provenance;
}

export interface CheckOutcome {
  text?: Text;
  effects?: Effect[];
}

export interface Check {
  id: Id;
  kind: "skill" | "ability" | "save" | "contest" | "group";
  ability: Ability;
  skill?: Skill;
  dc: number;
  opponent?: Id;
  roller?: "pc" | "best_in_party" | "all";
  advantage_if?: Condition;
  disadvantage_if?: Condition;
  stat_bonus?: Id[];
  retry?: "never" | "after_rest" | "always";
  /** Choice text that starts the check: an action with a stance, not just the skill name. */
  label?: Text;
  success: CheckOutcome;
  failure: CheckOutcome;
  crit_success?: CheckOutcome;
  crit_failure?: CheckOutcome;
  beat_id?: Id;
  path?: Path;
  /** Flag gate: the check's choice is hidden until this holds. */
  requires?: Condition;
  moral_die?: MoralDie;
  srd_rule?: string;
  provenance?: Provenance;
}

export interface Goto {
  scene?: Id;
  node?: Id;
  end?: true;
}

export type Difficulty = "easy" | "medium" | "hard" | "deadly";

export interface Encounter {
  id: Id;
  name?: Text;
  beat_id?: Id;
  location_id: Id;
  tutorial?: boolean;
  difficulty: Difficulty;
  party: { size: number; level: number };
  /** `simulated_win`: party win rate in the balance simulation; it overrides the XP band. */
  budget: { threshold_xp: number; adjusted_xp: number; raw_xp?: number; multiplier?: number; simulated_win?: number };
  enemies: { creature_id: Id; count: number; npc_id?: Id }[];
  allies?: Id[];
  terrain?: string[];
  /** Mechanical terrain the runtime resolves (fire, deep water, cover); `terrain` stays descriptive tags. */
  terrain_features?: TerrainFeature[];
  boss?: EncounterBoss;
  surprise?: "none" | "party" | "enemies";
  can_flee?: boolean;
  path?: Path;
  requires?: Condition;
  on_victory: { goto?: Goto; effects?: Effect[] };
  on_defeat: { goto?: Goto; effects?: Effect[] };
  on_flee?: { goto?: Goto; effects?: Effect[] };
  provenance?: Provenance;
}

export interface TerrainFeature {
  id: Id;
  kind: "fire" | "deep_water" | "cover";
  name: Text;
  active?: boolean;
  damage?: string;
  damage_type?: string;
  save?: Ability;
  dc?: number;
  grade?: "half" | "three_quarters";
  side?: "party" | "hostile" | "both";
}

/** Exactly one of `attack` (an attack id of the boss's creature), `save`, `kind` or `hazard`. */
export interface BossAction {
  id: Id;
  name: Text;
  bark?: Text;
  cost?: number;
  attack?: Id;
  save?: Ability;
  dc?: number;
  damage?: string;
  damage_type?: string;
  half_on_save?: boolean;
  condition?: string;
  rounds?: number;
  targets?: number | "all";
  kind?: "heal" | "withdraw";
  amount?: string;
  hazard?: Id;
  active?: boolean;
}

export interface BossPhaseEffect {
  kind: "modifier" | "heal" | "summon" | "hazard" | "legendary" | "cleanse";
  key?: string;
  value?: number;
  mode?: "advantage" | "disadvantage";
  label?: Text;
  amount?: string;
  creature_id?: Id;
  count?: number;
  hazard?: Id;
  active?: boolean;
  per_round?: number;
}

export interface BossPhase {
  id: Id;
  name?: Text;
  at_hp_fraction?: number;
  at_round?: number;
  /** Shouted at the phase change; required. */
  bark: Text;
  effects?: BossPhaseEffect[];
}

export interface EncounterBoss {
  creature_id: Id;
  intro_bark?: Text;
  phases?: BossPhase[];
  legendary?: { per_round: number; actions: BossAction[] };
  lair?: { actions: BossAction[] };
}

export interface Flag {
  id: Id;
  type: "bool" | "int" | "string";
  default: boolean | number | string;
  scope?: "chapter" | "campaign";
  description?: string;
  provenance?: Provenance;
}

export interface Relationship {
  id: Id;
  a: Target;
  b: Id;
  kind: "affinity" | "trust" | "romance" | "rivalry" | "lust";
  initial: number;
  min: number;
  max: number;
  thresholds?: { value: number; label: Text; sets_flag?: Id }[];
  provenance?: Provenance;
}

/** warm = affectionate/playful; dark = consensual but morally dark (manipulation, corruption, power play, leverage). */
export type NsfwFraming = "warm" | "dark";
export type NsfwMechanicType = "check" | "contest" | "choice" | "resource";
/** Optional add-on kinds (docs/intimate-modules.md). */
export type IntimateModuleKind =
  | "exhibition" | "discreet" | "quest_tease" | "mid_task" | "observed"
  | "fondle" | "oral" | "mark" | "clothes";
export const MODULE_KINDS: readonly IntimateModuleKind[] = [
  "exhibition", "discreet", "quest_tease", "mid_task", "observed",
  "fondle", "oral", "mark", "clothes",
];

export interface NsfwApproach {
  id: Id;
  label: Text;
  check_id?: Id;
  requires?: Condition;
  effects?: Effect[];
}

export interface NsfwBeat {
  id: Id;
  beat_id: Id;
  scene_id: Id;
  location_id: Id;
  title: Text;
  summary?: Text;
  participants: Id[];
  consent: true;
  framing?: NsfwFraming;
  path?: Path;
  branch_id?: Id;
  victims_faction?: Id;
  moral_die?: MoralDie;
  tags: string[];
  intensity?: number;
  mechanic: {
    type: NsfwMechanicType;
    check_id?: Id;
    approaches?: NsfwApproach[];
  };
  requires?: Condition;
  costs?: Effect[];
  outcomes: {
    success: { text?: Text; effects: Effect[] };
    failure: { text?: Text; effects: Effect[] };
  };
  /** The player declines; always offered, always with consequences. */
  refusal: { label?: Text; text: Text; effects: Effect[] };
  /** Non-sexual way through the same beat; always offered. */
  alternate: {
    label: Text;
    check_id?: Id;
    success: { text?: Text; effects: Effect[] };
    failure: { text?: Text; effects: Effect[] };
  };
  repeatable?: "once" | "per_long_rest" | "always";
  art_slot_ids?: Id[];
  /** Set when the beat is an optional add-on to its scene's main beat; see docs/intimate-modules.md. */
  module?: {
    kinds: IntimateModuleKind[];
    observers: Id[];
    /** Plot flags every route of the beat sets (success, failure, refusal, alternate). */
    carries: Id[];
  };
  provenance?: Provenance;
}

/** Art contract types: docs/art-slots.md (format ero-game.art_slots/1). */
export type ArtKind = "portrait" | "bust" | "full" | "scene_bg" | "cg" | "icon";
export type ArtSubjectTable = "pc" | "npcs" | "companions" | "locations" | "nsfw_beats" | "bestiary";
export type PromptTemplate = "character_full" | "character_bust" | "character_portrait" | "expression_variant" | "scene_bg" | "cg" | "icon";
/** `<subject>.<type>[.<variant>]` */
export type ArtSlotRef = string;

export interface ArtSlot {
  id: ArtSlotRef;
  subject: Id;
  type: ArtKind;
  variant?: string;
  status: "needed" | "candidate" | "selected";
  /** Relative to art/. */
  file?: string;
  size: [number, number];
  prompt_template: PromptTemplate;
  adult_verified?: boolean;
  notes?: string;
  subject_table?: ArtSubjectTable;
  prompt_fields?: Record<string, string>;
  placeholder_color?: string;
  /** cg only (docs/art-slots.md): unlocking story path, rating, runtime ids in frame, consent. */
  path?: "neutral" | "heroic" | "evil";
  rating?: "sfw" | "suggestive" | "explicit";
  cast?: Id[];
  consent?: true;
  provenance?: Provenance;
}

export interface ArtManifest {
  schema: "ero-game.art_slots/1";
  pack_id: Id;
  style?: string;
  slots: ArtSlot[];
}

export interface Choice {
  id: Id;
  text: Text;
  /** Short outcome intro for the choice UI; runtime derives one if omitted. */
  hint?: Text;
  requires?: Condition;
  show_locked?: boolean;
  once?: boolean;
  effects?: Effect[];
  goto?: Goto;
  check_id?: Id;
  on_success?: Goto;
  on_failure?: Goto;
  path?: Path;
  alignment?: AlignmentTag[];
}

export type NodeKind = "line" | "choice" | "check" | "encounter" | "nsfw" | "switch" | "moral" | "end" | "shop";

export type WrapBeatStatus = "resolved" | "failed" | "abandoned";

/** Chapter-end wrap: recap, close beats or mark them continuing, then hand off. Compiled onto the wrap_node end node. */
export interface WrapBeat {
  id: Id;
  status?: WrapBeatStatus;
  summary: Text;
}

export interface ChapterWrap {
  recap: Text;
  closed: WrapBeat[];
  continuing: WrapBeat[];
  handoff: Text;
}

export interface SceneNode {
  id: Id;
  kind: NodeKind;
  speaker?: string;
  portrait_slot?: Id;
  text?: Text;
  effects?: Effect[];
  next?: Goto;
  choices?: Choice[];
  check_id?: Id;
  encounter_id?: Id;
  nsfw_beat_id?: Id;
  on_success?: Goto;
  on_failure?: Goto;
  /** `label`: the line the player clicks on that route (switch nodes compile to hidden-if-locked choices). */
  cases?: { when: Condition; goto: Goto; label?: Text }[];
  /** Switch nodes: the label of the fall-through route (`next`). */
  default_label?: Text;
  moral_die?: MoralDie;
  /** Shop nodes: the shop opened here; the same id in several chapters is the same shop. */
  shop?: { id: Id; name: Text; keeper?: Id; stock: { item: Id; price?: number }[] };
  /** kind=end: recap / closed / continuing / handoff. Runtime wrap UI reads this on wrap_node. */
  wrap?: ChapterWrap;
}

export interface Scene {
  id: Id;
  title?: Text;
  beat_id: Id;
  location_id: Id;
  trigger?: { type: "enter" | "talk" | "manual"; npc_id?: Id; requires?: Condition; once?: boolean };
  path?: Path;
  bg_art_slot?: Id;
  entry: Id;
  nodes: SceneNode[];
  provenance?: Provenance;
}

export interface StatDef {
  id: Id;
  name: Text;
  description?: Text;
  min: number;
  max: number;
  default: number;
  kind?: "resource" | "score" | "alignment" | "reputation";
  faction?: Id;
  recovers_on?: "short_rest" | "long_rest" | "never";
  roll_bonus?: { applies_to: ModifierKey[]; pivot: number; step: number; max_bonus?: number };
}

export interface BranchGroup {
  id: Id;
  beat_id: Id;
  title: Text;
  flag: Id;
  exclusive: true;
  default_branch?: Id;
  provenance?: Provenance;
}

export interface Branch {
  id: Id;
  group_id: Id;
  path: Path;
  alignment?: AlignmentTag[];
  title: Text;
  summary: Text;
  requires?: Condition;
  on_commit: Effect[];
  companion_reactions?: { companion: Id; delta: number; line?: Text; leaves_below?: number }[];
  provenance?: Provenance;
}

export interface Faction {
  id: Id;
  name: Text;
  description?: Text;
  reputation_stat: Id;
  hostile_below?: number;
}

export const TABLE_NAMES = [
  "beats", "locations", "npcs", "companions", "checks", "encounters",
  "flags", "relationships", "nsfw_beats", "art_slots", "scenes", "bestiary", "branches",
] as const;
export type TableName = (typeof TABLE_NAMES)[number];

export interface TableRows {
  beats: Beat;
  locations: Location;
  npcs: Npc;
  companions: Companion;
  checks: Check;
  encounters: Encounter;
  flags: Flag;
  relationships: Relationship;
  nsfw_beats: NsfwBeat;
  art_slots: ArtSlot;
  scenes: Scene;
  bestiary: Creature;
  branches: Branch;
}

export interface FileEntry {
  path: string;
  sha256?: string;
  count?: number;
}

export interface Manifest {
  format: "ero-pack";
  schema_version: 1;
  pack_id: Id;
  version: string;
  title: Text;
  description?: Text;
  language: string;
  locales?: string[];
  authors?: string[];
  content: { rating: "adult"; all_characters_adult: true; themes?: string[] };
  chapter?: { index: number; title: Text; level_range?: [number, number] };
  entry: { scene: Id; location: Id };
  protagonist: {
    allowed_ancestries: ("human" | "tiefling_bloodline")[];
    appearance: "human";
    default_ancestry?: "human" | "tiefling_bloodline";
    /** Default PC name; falls back to the localized "Wanderer". */
    name?: string;
    start_level: number;
    starting_stats?: Record<string, number>;
  };
  stat_defs: StatDef[];
  factions?: Faction[];
  morality: { axis_stat: Id; heroic_at?: number; evil_at?: number };
  moral_die: { die: DieSize; alignment_bias: { step: number; max_shift: number } };
  files: Record<TableName, FileEntry>;
  assets_dir?: string;
  attribution: string;
  /** Previous chapter this pack continues: carried characters, flags and starting party. */
  continues?: {
    from_pack: Id;
    /** Outline path of the parent pack; kept when the parent was not loaded so export can fail closed. */
    source?: string;
    characters: Id[];
    flags: { id: Id; default: unknown }[];
    party: Id[];
    /** Runtime character records copied verbatim from the previous pack. */
    inherited: Record<string, unknown>[];
    art?: Record<string, unknown>[];
  };
  /** Requested playtime, and what the generated pack is estimated at (core/playtime.ts). */
  playtime?: { target_minutes: number; estimated_minutes?: number };
  build?: {
    tool?: string;
    tool_version?: string;
    seed?: string;
    generators?: Record<string, string>;
    outline_sha256?: string;
    built_at?: string;
  };
}

/** In-memory pack: manifest + every table's rows. */
export interface Pack {
  manifest: Manifest;
  tables: { [K in TableName]: TableRows[K][] };
  /** art/art_slots.json `style` field (path of the art bible). */
  art_style?: string;
  /** branches.json `groups`. */
  branch_groups: BranchGroup[];
  /** `_studio/` sidecars the runtime ignores (arc board, storybook). Shapes live in core/arcs.ts and core/storybook.ts. */
  studio?: {
    arcs?: { schema: string; pack_id: string; arcs: unknown[]; crossings: unknown[]; overlaps: unknown[] };
    storybook?: { schema: string; pack_id: string; pov: "pc"; language: string; entries: unknown[] };
  };
}

/** Where each table lives inside a pack folder. */
export const TABLE_PATHS: Record<TableName, string> = {
  beats: "beats.json",
  locations: "locations.json",
  npcs: "npcs.json",
  companions: "companions.json",
  checks: "checks.json",
  encounters: "encounters.json",
  flags: "flags.json",
  relationships: "relationships.json",
  nsfw_beats: "nsfw_beats.json",
  art_slots: "art/art_slots.json",
  scenes: "scenes.json",
  bestiary: "bestiary.json",
  branches: "branches.json",
};
