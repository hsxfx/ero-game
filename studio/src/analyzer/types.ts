import type { Ability, AlignmentTag, Condition, ArtKind, BeatKind, CombatRole, NsfwFraming, DieSize, Difficulty, IntimateModuleKind, MoralWeights, NsfwMechanicType, Path, Skill, SrdClass } from "../ir/types";

/** Moral-die request: weights and die; generators write the branch table. */
export interface MoralRequest {
  die?: DieSize;
  weights: MoralWeights;
}

/**
 * The beat sheet: the human-editable key-point table between analysis and generation.
 * The analyzer only fills this; it never writes prose. Generators read it as their
 * single source of intent, so anything an author edits here wins.
 */
export interface BeatSheet {
  meta: SheetMeta;
  beats: BeatDraft[];
  locations: LocationDraft[];
  npcs: NpcDraft[];
  companions: CompanionDraft[];
  warnings: string[];
}

export interface SheetMeta {
  title: string;
  pack_id: string;
  version: string;
  language: string;
  chapter: number;
  level: number;
  party_size: number;
  tone: string[];
  themes: string[];
  factions: FactionDraft[];
  /** Default player-character name (front matter `pc_name:`). */
  pc_name?: string;
  /** This chapter continues an earlier pack; see `chain/`. */
  continues?: ChainInfo;
  /** Requested playtime (front matter `playtime: 30m` / `时长: 1小时`); generation expands the outline to reach it. */
  playtime_minutes?: number;
}

/**
 * Chapter chaining. The analyzer records only what the author asked for
 * (`source`, optional character/flag/party lists); `applyChain` resolves it
 * against the previous chapter's runtime pack and fills the rest, so a saved
 * beat sheet rebuilds without the parent on disk.
 */
export interface ChainInfo {
  /** Path to the previous chapter's runtime pack dir, relative to the outline or studio dir. */
  source?: string;
  /** Previous pack id; empty until resolved. */
  from_pack: string;
  /** Carried character ids (PC included). */
  characters: string[];
  /** Carried flags with the defaults the previous pack declared. */
  flags: { id: string; default: unknown }[];
  /** Companions in the party when the chapter starts. */
  party: string[];
  /** Runtime character records copied verbatim from the previous pack. */
  inherited: Record<string, unknown>[];
  /** Art slots of inherited characters, from the previous pack's art manifest. */
  art?: Record<string, unknown>[];
}

export interface FactionDraft {
  id: string;
  name: string;
  /** Which path this faction rewards; heroic factions like heroic choices. */
  favours?: Path;
}

/** One exclusive decision offered in a beat. */
export interface BranchRequest {
  title: string;
  options: BranchOption[];
}

export interface BranchOption {
  path: Path;
  title: string;
  alignment: AlignmentTag[];
}

export interface CheckRequest {
  skill?: Skill;
  ability?: Ability;
  /** Explicit DC wins over difficulty. */
  dc?: number;
  difficulty?: "easy" | "medium" | "hard" | "very_hard";
  label?: string;
  path?: Path;
  moral?: MoralRequest;
  /** Flag gate (`requires=…`); the choice is hidden until it holds. */
  requires?: Condition;
}

export interface FightRequest {
  difficulty: Difficulty;
  /** Free-form enemy hints, e.g. "bandit x3". */
  enemies: { hint: string; count?: number }[];
  tutorial?: boolean;
  path?: Path;
  /** Flag gate: players who don't meet it skip the fight. */
  requires?: Condition;
}

export interface NsfwRequest {
  tags: string[];
  with: string[];
  mechanic?: NsfwMechanicType;
  intensity?: number;
  framing: NsfwFraming;
  path?: Path;
  moral?: MoralRequest;
  /** Flag gate, on top of the path gate. */
  requires?: Condition;
  /** `@spice(…)`: an optional add-on riding on the beat (docs/intimate-modules.md). */
  module?: SpiceRequest;
}

export interface SpiceRequest {
  kinds: IntimateModuleKind[];
  /** Cast who see it happen; each must be a declared adult. */
  observers: string[];
  /** Beat flags the module delivers early; the beat's outro sets them for players who skip it. */
  carries: string[];
}

/** Extra art the author wants for a beat (variant expression, time-of-day background...). */
export interface ArtRequest {
  /** npc, companion or location id, or "pc". */
  subject: string;
  kind: ArtKind;
  variant?: string;
  note?: string;
}

export interface BeatDraft {
  id: string;
  order: number;
  kind: BeatKind;
  title: string;
  summary: string;
  tone: string[];
  optional: boolean;
  location_ids: string[];
  npc_ids: string[];
  companion_ids: string[];
  checks: CheckRequest[];
  fights: FightRequest[];
  nsfw: NsfwRequest[];
  flags: string[];
  notes: string;
  /** Chapter wrap-up: last main beat recaps arcs from PC POV. Injected if the outline omits it. */
  wrap?: boolean;
  /** Restrict the whole beat to one path. */
  path?: Path;
  /** Beat-level moral die: default for its checks and a moral roll at the beat's end. */
  moral?: MoralRequest;
  branches: BranchRequest[];
  /** Per-path or per-flag tellings of the beat; a variant with `requires` wins over a plain path one. */
  variants: { path: Path; summary: string; requires?: Condition }[];
  /** Flag gate (`@requires(…)`): the scene only opens once it holds, outside the main chain. */
  requires?: Condition;
  /** Key story points the scene text must hit, in order. */
  key_points?: string[];
  art?: ArtRequest[];
  /** `@shop(…)`: a shop the beat's hub opens. */
  shop?: ShopRequest;
  /** `@reward(…)`: items and gold handed out when the beat ends. */
  rewards?: RewardRequest[];
}

export interface ShopRequest {
  /** Shop id; the same id in several chapters is the same shop. */
  id: string;
  name: string;
  /** npc id of the shopkeeper. */
  keeper?: string;
  /** Item ids from core/items.ts, with an optional base price. */
  stock: { item: string; price?: number }[];
}

export interface RewardRequest {
  item?: string;
  count?: number;
  gold?: number;
}

export interface LocationDraft {
  id: string;
  name: string;
  kind?: "interior" | "exterior" | "district" | "wilderness" | "dungeon";
  parent_id?: string;
  tags: string[];
}

export interface NpcDraft {
  id: string;
  name: string;
  ancestry?: string;
  role?: string;
  age?: number;
  tags: string[];
  /** Met in an earlier chapter: no introduction. */
  existing?: boolean;
}

export interface CompanionDraft {
  id: string;
  name: string;
  ancestry?: string;
  class?: SrdClass;
  roles: CombatRole[];
  /** Moral leaning; drives companion reactions to branches. */
  leaning?: Path;
  age?: number;
  tags: string[];
  /** Already in the party from an earlier chapter: no recruit scene or recruit choice. */
  existing?: boolean;
}
