import type { BeatDraft, BeatSheet } from "../analyzer/types";
import type { Rng } from "../core/rng";
import type { PriorChapter } from "../chain/prior";
import type {
  ArtKind, ArtSlot, ArtSubjectTable, Branch, Check, Faction, Path, Companion, Creature, Encounter, Location, Manifest, Npc, NsfwBeat,
  Pack, Relationship, Scene, StatDef, TableName, TableRows,
} from "../ir/types";

/**
 * Slot kinds and the table their primary record lands in. A slot is one unit of
 * generation: "produce record <id> for table <table>, given this beat and this canon".
 */
export interface SlotRecordMap {
  location: Location;
  npc: Npc;
  companion: Companion;
  branch: Branch;
  creature: Creature;
  check: Check;
  encounter: Encounter;
  nsfw_beat: NsfwBeat;
  scene: Scene;
  art_slot: ArtSlot;
}
export type SlotKind = keyof SlotRecordMap;

export const SLOT_TABLE: { [K in SlotKind]: TableName } = {
  location: "locations",
  npc: "npcs",
  companion: "companions",
  branch: "branches",
  creature: "bestiary",
  check: "checks",
  encounter: "encounters",
  nsfw_beat: "nsfw_beats",
  scene: "scenes",
  art_slot: "art_slots",
};

/** Generation order. Later kinds may read earlier kinds from canon; never the reverse. */
export const SLOT_ORDER: readonly SlotKind[] = [
  "location", "npc", "companion", "branch", "creature", "check", "encounter", "nsfw_beat", "scene", "art_slot",
];

/**
 * Planner output. Ids are assigned up front so slots can reference records that are
 * generated later (e.g. an encounter's on_victory points at a scene node).
 */
export interface SlotSpec<K extends SlotKind = SlotKind> {
  /** Stable key, also the RNG fork label: `${kind}:${id}`. */
  key: string;
  kind: K;
  id: string;
  beat_id?: string;
  /** Kind-specific request from the beat sheet (CheckRequest, FightRequest, ...). */
  request: SlotRequestMap[K];
}

export interface SlotRequestMap {
  location: { draft: import("../analyzer/types").LocationDraft; neighbours: string[] };
  npc: { draft: import("../analyzer/types").NpcDraft; beat_ids: string[]; nsfw_tags: string[] };
  companion: { draft: import("../analyzer/types").CompanionDraft; recruit_beat_id: string; beat_ids: string[]; nsfw_tags: string[] };
  branch: {
    group_id: string;
    group_title: string;
    option: import("../analyzer/types").BranchOption;
    /** Other branches in the same exclusive group. */
    sibling_ids: string[];
  };
  creature: { hint: string; cr_hint?: string };
  check: { req: import("../analyzer/types").CheckRequest; index: number };
  encounter: { req: import("../analyzer/types").FightRequest; index: number; scene_id: string; creature_ids: string[] };
  nsfw_beat: {
    req: import("../analyzer/types").NsfwRequest;
    index: number;
    scene_id: string;
    check_id: string;
    /** Latest branch on the requested path at or before this beat, if any. */
    gate_branch_id?: string;
  };
  scene: {
    /** Next main-line scene (main beats only); it unlocks on this scene's done flag. */
    next_scene_id?: string;
    /** Done flag of the previous main beat; this scene's map hotspot appears once it is set. */
    unlock_flag?: string;
    /** Last main beat: its outro is wrap_node (recap/closed/continuing/handoff). Every other scene returns to the chapter hub. */
    final?: boolean;
    done_flag: string;
    check_ids: string[];
    encounter_ids: string[];
    nsfw_beat_ids: string[];
    recruit_ids: string[];
    branch_group_ids: string[];
    /** Whole-beat path restriction. */
    path?: Path;
    /** Whole-beat flag gate (`@requires`). */
    requires?: import("../ir/types").Condition;
    /** For path-restricted checks: branch that unlocks them. */
    path_branches: Partial<Record<Path, string>>;
  };
  art_slot: { subject: string; subject_table: ArtSubjectTable; kind: ArtKind; variant?: string; note?: string };
}

/**
 * Read-only view of everything committed so far. Generators must treat canon as
 * fixed truth (NPC identities, ancestries, ages, names) and never contradict it.
 */
export interface Canon {
  get<T extends TableName>(table: T, id: string): TableRows[T] | undefined;
  all<T extends TableName>(table: T): readonly TableRows[T][];
  has(table: TableName, id: string): boolean;
  /** Ids planned for a table, including ones not generated yet. */
  planned(table: TableName): ReadonlySet<string>;
}

/** Verbatim prompt blocks from the art bible (docs/art-slots.md §4). */
export interface ArtPromptStyle {
  /** Path of the art bible, written to art_slots.json `style`. */
  style_ref: string;
  style_char: string;
  style_bg: string;
  /** Contains {gender}, {age}, {adult_cues}. */
  adult_block: string;
}

/** Hard and soft constraints injected into every slot. */
export interface Constraints {
  language: string;
  tone: string[];
  level: number;
  party_size: number;
  stat_defs: readonly StatDef[];
  protagonist: Manifest["protagonist"];
  /** Canon facts phrased as "do not contradict" statements, e.g. "lirael is an elf, age 212". */
  facts: string[];
  /** Phrases/claims generators must not emit. */
  forbid: string[];
  art_style: ArtPromptStyle;
  morality: {
    axis_stat: string;
    /** Optional second axis (lawful positive / chaotic negative). */
    law_stat?: string;
    factions: readonly Faction[];
    /** Faction id → path it rewards. */
    favours: Record<string, Path | undefined>;
  };
  nsfw: {
    /** Every adult beat outcome must change at least one numeric stat/modifier. */
    require_numeric_effects: true;
    /** Tags and mechanics already used, for diversity. */
    used_tags: string[];
    used_mechanics: string[];
  };
}

/**
 * Everything a generator is allowed to depend on. This is the injection contract:
 * no globals, no Math.random, no network unless the generator was constructed with a client.
 */
export interface InjectedContext {
  sheet: Readonly<BeatSheet>;
  beat?: Readonly<BeatDraft>;
  /** One-paragraph recap of beats ordered before this one. */
  story_so_far: string;
  canon: Canon;
  constraints: Constraints;
  /** Forked from the root seed by slot key and candidate index. */
  rng: Rng;
  /** Candidate label within the slot ("c0", "c1", "fallback0"); LLM generators key recordings by it. */
  candidate: string;
  /** Earlier chapters (the `continues` chain, or packs generated just before): lines, openers and beat shapes to avoid. */
  prior?: Readonly<PriorChapter>;
}

/**
 * Extra records a slot may emit alongside its primary record (e.g. an nsfw beat's
 * check, a companion's relationship track). Extras go through the same validation.
 */
export type ExtraRecords = Partial<{ [T in TableName]: TableRows[T][] }>;

export interface SlotResult<K extends SlotKind = SlotKind> {
  record: SlotRecordMap[K];
  extras?: ExtraRecords;
  /** Generator's own notes for the trace (why it chose something). */
  notes?: string[];
  /** Writer generators: share of the rewritten prose (by characters) that is a near-copy of the stub draft. */
  draft_copy?: number;
}

export interface SlotGenerator<K extends SlotKind = SlotKind> {
  readonly id: string;
  readonly version: string;
  readonly kind: K;
  /**
   * Produce up to `n` candidates. Candidate i must use `ctx.rng` exactly as given
   * (the pipeline passes a fresh fork per candidate), so output is reproducible.
   */
  generate(ctx: InjectedContext, slot: SlotSpec<K>): SlotResult<K> | Promise<SlotResult<K>>;
}

export type GeneratorRegistry = { [K in SlotKind]: SlotGenerator<K> };

export type ScoreDimension = "coherence" | "playability" | "rules_legal" | "repetition" | "nsfw_diversity" | "language" | "context" | "novelty";

export interface Scorer {
  readonly id: string;
  readonly dimension: ScoreDimension;
  /** Which slot kinds this scorer applies to; omitted = all. */
  readonly kinds?: readonly SlotKind[];
  /** Return 0..1, or undefined when the scorer does not apply to this result. */
  score(result: SlotResult, ctx: InjectedContext, slot: SlotSpec): number | undefined;
}

export interface CandidateTrace {
  index: number;
  valid: boolean;
  errors: string[];
  scores: Partial<Record<ScoreDimension, number>>;
  total: number;
  /** Prose-screen violations the writer's rewrite rounds fixed for this candidate. */
  rewrites?: string[];
}

export interface SlotTrace {
  key: string;
  kind: SlotKind;
  id: string;
  beat_id?: string;
  generator: string;
  candidates: CandidateTrace[];
  /** The generator's own candidates when all failed and the stub fallback replaced them. */
  rejected?: CandidateTrace[];
  chosen: number;
  fallback: boolean;
  /** The slot's record was hand-edited in the previous model and kept as is. */
  kept?: boolean;
  /** Enemy counts or declared difficulty changed by the balance pass (export/balance.ts). */
  rebalanced?: string;
}

export interface PipelineResult {
  pack: Pack;
  trace: SlotTrace[];
  /** Hand-edited rows carried over from `PipelineOptions.keep` ("table.id"), and edited rows dropped because nothing generates them any more. */
  edits: { kept: string[]; dropped: string[] };
  issues: import("../ir/validate").ValidationReport;
  /** The outline expanded to its requested playtime (`meta.playtime_minutes`), when one was set. */
  scale?: import("../core/playtime").ScaleResult;
}
