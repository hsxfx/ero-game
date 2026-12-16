// Shapes of the runtime content pack (packs/schema/content-pack.schema.json, v0.1.x).
// The JSON Schema in packs/schema/ is the contract; these types only cover what Studio emits.

export type Branch = "heroic" | "grey" | "evil";
export type Axis = "good_evil" | "law_chaos";
export type Op = ">=" | ">" | "<=" | "<" | "==" | "!=";

export type RtReq =
  | { kind: "flag"; flag: string; value?: unknown }
  | { kind: "not_flag"; flag: string }
  | { kind: "stat"; stat: string; value: number; op?: Op; target?: string }
  | { kind: "relationship"; npc: string; value: number; op?: Op }
  | { kind: "item"; item: string; count?: number }
  | { kind: "gold"; value: number }
  | { kind: "in_party" | "not_in_party"; companion: string }
  | { kind: "seen"; node: string }
  | { kind: "any"; of: RtReq[] }
  | { kind: "not"; of: RtReq }
  | { kind: "alignment"; axis: Axis; value: number; op?: Op }
  | { kind: "reputation"; faction: string; value: number; op?: Op }
  | { kind: "exclusive_open"; group: string }
  | { kind: "exclusive_is"; group: string; choice: string };

export interface RtModifier {
  id?: string;
  key: string;
  value?: number;
  mode?: "adv" | "dis";
  uses?: number;
  duration?: "permanent" | "long_rest" | "short_rest" | "encounter" | "scene";
  label?: string;
  source?: string;
}

export type RtEffect =
  | { kind: "stat"; stat: "charm" | "stamina" | "stamina_max" | "hp" | "max_hp" | "temp_hp"; delta: number; target?: string }
  | { kind: "modifier"; target?: string; modifier: RtModifier }
  | { kind: "heal" | "damage"; dice: string; target?: string }
  | { kind: "flag"; flag: string; value: unknown }
  | { kind: "relationship"; npc: string; delta: number }
  | { kind: "item"; item: string; count: number }
  | { kind: "gold"; delta: number }
  | { kind: "xp"; amount: number }
  | { kind: "recruit" | "dismiss"; companion: string }
  | { kind: "journal"; text: string }
  | { kind: "alignment"; axis: Axis; delta: number }
  | { kind: "reputation"; faction: string; delta: number }
  | { kind: "exclusive"; group: string; choice?: string }
  | { kind: "if"; requires: RtReq[]; then: RtEffect[]; else?: RtEffect[] };

export interface RtBand {
  min?: number;
  max?: number;
  branch: Branch;
}

export interface RtMoral {
  axis?: Axis;
  die?: string;
  lean?: number;
  lean_label?: string;
  companions?: boolean;
  table?: string | RtBand[];
}

export interface RtOutcome {
  text?: string;
  effects?: RtEffect[];
  next?: string;
  moral_branches?: Partial<Record<Branch, RtOutcome>>;
}

export interface RtCheck {
  skill?: string;
  ability?: string;
  save?: string;
  dc: number | string;
  actor?: string;
  target?: string;
  advantage?: boolean;
  group?: boolean;
  passive?: boolean;
  moral?: RtMoral;
}

export type ChoiceRole = "accept" | "refuse" | "alternate";

export interface RtChoice {
  id?: string;
  /** Required on intimate nodes: at least one accept, one refuse (with effects) and one alternate. */
  role?: ChoiceRole;
  text: string;
  /** Short outcome intro shown under the option. */
  hint?: string;
  requires?: RtReq[];
  hidden_if_locked?: boolean;
  locked_text?: string;
  exclusive?: string;
  effects?: RtEffect[];
  next?: string;
  check?: RtCheck;
  on_success?: RtOutcome;
  on_failure?: RtOutcome;
  stamina_cost?: number;
  moral?: RtMoral;
  moral_branches?: Partial<Record<Branch, RtOutcome>>;
  tags?: string[];
}

export type RtNodeType = "dialogue" | "check" | "moral" | "combat" | "intimate" | "rest" | "end" | "shop";

export interface RtNode {
  id: string;
  type?: RtNodeType;
  speaker?: string;
  text?: string;
  portrait?: string;
  background?: string;
  rules_refs?: string[];
  effects?: RtEffect[];
  next?: string;
  choices?: RtChoice[];
  check?: RtCheck;
  on_success?: RtOutcome;
  on_failure?: RtOutcome;
  moral?: RtMoral;
  moral_branches?: Partial<Record<Branch, RtOutcome>>;
  roll_text?: string;
  encounter?: string;
  on_victory?: RtOutcome;
  on_defeat?: RtOutcome;
  rest?: "short" | "long";
  consent?: true;
  participants?: string[];
  tags?: string[];
  afterglow?: RtEffect[];
  /** shop nodes: id of a pack shop. */
  shop?: string;
  /** type=end: chapter wrap-up (recap, closed/continuing beats, handoff). wrap_node names this node. */
  wrap?: RtWrap;
  /** ADV rest pause: runtime injects optional 进入幕间 beside 继续. */
  rest_gate?: boolean;
}

export type RtWrapBeatStatus = "resolved" | "failed" | "abandoned";

export interface RtWrapBeat {
  id: string;
  status?: RtWrapBeatStatus;
  summary: string;
}

export interface RtWrap {
  recap: string;
  closed: RtWrapBeat[];
  continuing: RtWrapBeat[];
  handoff: string;
}

export interface RtAttack {
  id: string;
  name?: string;
  ability?: string;
  proficient?: boolean;
  to_hit?: number;
  damage: string;
  damage_bonus?: number;
  damage_type?: string;
  range?: number;
}

export interface RtCharacter {
  id: string;
  kind: "pc" | "companion" | "npc" | "monster";
  name?: string;
  age?: number;
  ancestry?: string;
  appearance?: string;
  /** Set by Studio from pronouns; intimate-scene participants must not be "male". */
  sex?: "female" | "male";
  class?: string;
  level?: number;
  hp_per_level?: number;
  proficiency_bonus?: number;
  xp?: number;
  abilities: Record<"str" | "dex" | "con" | "int" | "wis" | "cha", number>;
  proficiencies?: { skills?: string[]; expertise?: string[]; saves?: string[] };
  ac?: number;
  hp: number;
  attacks?: RtAttack[];
  features?: Record<string, unknown>[];
  resources?: { charm?: number; stamina?: number; stamina_max?: number };
  combat_role?: "" | "tank" | "damage" | "control" | "support";
  default_mode?: "follow" | "attack" | "defend";
  faction?: string;
  values?: { good_evil?: number; law_chaos?: number };
  art?: Record<string, string>;
  bio?: string;
  /** Protagonist-POV intros by story stage (storybook-log-ui). Extra field; schema allows it. */
  storybook?: { stage: "meet" | "party" | "climax" | "wrap"; text: string; requires?: RtReq[] }[];
  srd?: string;
  spells?: string[];
  spell_slots?: Record<string, number>;
  spellcasting_ability?: string;
  condition_immunities?: string[];
}

export interface RtHotspot {
  id: string;
  label?: string;
  rect: [number, number, number, number];
  node: string;
  kind?: "npc" | "object" | "door";
  color?: string;
  hostile?: boolean;
  requires?: RtReq[];
}

export interface RtChapter {
  id: string;
  title?: string;
  entry_node?: string;
  /** End node of the wrap-up beat. PACA-94 runtime wrap reads this; Studio only emits it. */
  wrap_node?: string;
  next_chapter?: string;
  map?: {
    size?: [number, number];
    spawn?: [number, number];
    background?: string;
    background_color?: string;
    /** Hub of destinations. Not a walkable overworld. */
    hotspots?: RtHotspot[];
  };
}

export interface RtEncounter {
  id: string;
  name?: string;
  difficulty?: string;
  xp?: number;
  monsters: { ref: string; count?: number }[];
  rewards?: RtEffect[];
  rules_refs?: string[];
  boss?: RtBoss;
  terrain?: RtTerrain[];
}

/** packs/schema/content-pack.schema.json $defs/terrain items. */
export interface RtTerrain {
  id: string;
  kind: "fire" | "deep_water" | "cover";
  name: string;
  active?: boolean;
  damage?: string;
  damage_type?: string;
  save?: string;
  dc?: number;
  grade?: "half" | "three_quarters";
  side?: "party" | "hostile" | "both";
}

export interface RtBossAction {
  id: string;
  name: string;
  bark?: string;
  cost?: number;
  attack?: string;
  save?: string;
  dc?: number;
  damage?: string;
  damage_type?: string;
  half_on_save?: boolean;
  condition?: string;
  rounds?: number;
  targets?: number | "all";
  kind?: "heal" | "withdraw";
  amount?: string;
  hazard?: string;
  active?: boolean;
}

/** packs/schema/content-pack.schema.json $defs/boss. */
export interface RtBoss {
  ref: string;
  intro_bark?: string;
  phases?: { id: string; name?: string; at_hp_fraction?: number; at_round?: number; bark: string; effects?: Record<string, unknown>[] }[];
  legendary?: { per_round: number; actions: RtBossAction[] };
  lair?: { actions: RtBossAction[] };
}

export interface RtItem {
  id: string;
  name: string;
  description?: string;
  value?: number;
  use?: { heal?: string; action?: "action" | "bonus" | "free"; modifiers?: RtModifier[] };
}

export interface RtFaction {
  id: string;
  name: string;
  initial?: number;
  description?: string;
}

export interface RtManifest {
  schema_version: string;
  id: string;
  version: string;
  title: string;
  description?: string;
  adult_only: true;
  /** adv = linear ADV runner; hub = destination hub. Omitted defaults to hub. */
  flow?: "adv" | "hub";
  campaign?: { id: string; title: string; role?: "main" | "demo" };
  language?: string;
  authors?: string[];
  license?: Record<string, string>;
  entry: { chapter: string };
  start?: {
    pc?: string;
    party?: string[];
    inventory?: Record<string, number>;
    gold?: number;
    flags?: Record<string, unknown>;
    alignment?: { good_evil?: number; law_chaos?: number };
    /** Chapter chaining: what the runtime copies from the previous chapter's save. */
    carry?: { from_pack: string; flags: string[]; characters: string[] };
  };
  content?: string[];
  moral_die?: string;
  moral_tables?: Record<string, RtBand[]>;
  factions?: RtFaction[];
  build?: {
    tool: string;
    tool_version?: string;
    seed?: string;
    generators?: Record<string, string>;
    source_sha256?: string;
  };
}

export interface RtShop {
  id: string;
  name: string;
  keeper?: string;
  stock: { item: string; price?: number }[];
}

export interface RuntimePack {
  manifest: RtManifest;
  characters: RtCharacter[];
  chapters: RtChapter[];
  nodes: RtNode[];
  encounters: RtEncounter[];
  items: RtItem[];
  /** Written into items.json next to the items (the runtime loads `shops` from any content doc). */
  shops?: RtShop[];
}

export const RUNTIME_COLLECTIONS = ["characters", "chapters", "nodes", "encounters", "items"] as const;
export type RuntimeCollection = (typeof RUNTIME_COLLECTIONS)[number];
