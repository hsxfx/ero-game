import { estimatePack, scaleSheet } from "../core/playtime";
import { attachStudioContracts } from "../core/studio-contracts";
import { ensureWrapBeat } from "../core/wrap";
import type { BeatSheet, ChainInfo } from "../analyzer/types";
import { textOf } from "../core/ids";
import { Rng } from "../core/rng";
import type {
  Canon, CandidateTrace, Constraints, GeneratorRegistry, InjectedContext, PipelineResult, ScoreDimension, Scorer,
  SlotGenerator, SlotKind, SlotResult, SlotSpec, SlotTrace,
} from "../generators/contracts";
import { SLOT_TABLE } from "../generators/contracts";
import { ART_PROMPT_STYLE, DEFAULT_STAT_DEFS } from "../generators/stub/pools";
import { createStubRegistry } from "../generators/stub";
import { validateRecord } from "../ir/schema";
import {
  TABLE_NAMES, TABLE_PATHS, type Beat, type Faction, type Flag, type Manifest, type Pack, type StatDef, type TableName, type TableRows,
} from "../ir/types";
import { validatePack } from "../ir/validate";
import { collectSites } from "../ir/walk";
import { DEFAULT_SCORERS, DEFAULT_WEIGHTS } from "../scoring/scorers";
import { editedRows, stampHashes } from "../core/edits";
import { rebalanceEncounters } from "../export/balance";
import { ids, planSlots } from "./plan";
import { mergePriors, type PriorChapter } from "../chain/prior";

export const STUDIO_VERSION = "0.2.0";

export interface PipelineOptions {
  seed: string;
  /** Candidates per slot (default 3). */
  candidates?: number;
  /** Per-kind override of `candidates` (e.g. more for LLM-written scenes, one for stub art). */
  candidatesByKind?: Partial<Record<SlotKind, number>>;
  /** Override generators per slot kind; unspecified kinds use the stubs. */
  generators?: Partial<GeneratorRegistry>;
  scorers?: Scorer[];
  weights?: Partial<Record<ScoreDimension, number>>;
  /** Omit for byte-identical output across runs. */
  built_at?: string;
  onSlot?: (trace: SlotTrace) => void;
  /**
   * Previous Studio model (e.g. `_studio/model.json`). Its hand-edited rows (`provenance.edited`, or
   * content that no longer matches `provenance.hash`) replace what this run would generate under the same id.
   */
  keep?: Pick<Pack, "tables">;
  /** Earlier chapters whose lines, openers and beat shapes this one must not repeat (oldest first). */
  prior?: readonly PriorChapter[];
}

class CanonStore implements Canon {
  readonly rows = new Map<TableName, Map<string, unknown>>();
  constructor(private readonly plannedIds: Record<TableName, Set<string>>) {
    for (const t of TABLE_NAMES) this.rows.set(t, new Map());
  }
  get<T extends TableName>(table: T, id: string): TableRows[T] | undefined {
    return this.rows.get(table)!.get(id) as TableRows[T] | undefined;
  }
  all<T extends TableName>(table: T): readonly TableRows[T][] {
    return [...this.rows.get(table)!.values()] as TableRows[T][];
  }
  has(table: TableName, id: string): boolean {
    return this.rows.get(table)!.has(id);
  }
  planned(table: TableName): ReadonlySet<string> {
    return this.plannedIds[table];
  }
  put(table: TableName, row: { id: string; provenance?: unknown }): boolean {
    const m = this.rows.get(table)!;
    if (m.has(row.id)) return false;
    m.set(row.id, row);
    return true;
  }
}

export function moralityStats(sheet: BeatSheet): { stat_defs: StatDef[]; factions: Faction[] } {
  const stat_defs: StatDef[] = [
    ...DEFAULT_STAT_DEFS.map((s) => ({ ...s })),
    {
      id: "good_evil",
      name: { en: "Good / Evil", zh: "善恶" },
      description: { en: "Runtime alignment axis: heroic (positive) to evil (negative); every 25 points shifts the moral die by 1.", zh: "运行时阵营轴：正值为善、负值为恶；每 25 点使道德骰偏移 1。" },
      min: -100, max: 100, default: 0, kind: "alignment",
    },
    {
      id: "law_chaos",
      name: { en: "Law / Chaos", zh: "守序混乱" },
      description: { en: "Runtime alignment axis: lawful (positive) to chaotic (negative).", zh: "运行时阵营轴：正值守序、负值混乱。" },
      min: -100, max: 100, default: 0, kind: "alignment",
    },
  ];
  const factions: Faction[] = sheet.meta.factions.map((f) => ({ id: f.id, name: f.name, reputation_stat: ids.reputation(f.id), hostile_below: -60 }));
  for (const f of sheet.meta.factions) {
    stat_defs.push({ id: ids.reputation(f.id), name: { en: `Reputation: ${f.name}` }, min: -100, max: 100, default: 0, kind: "reputation", faction: f.id });
  }
  return { stat_defs, factions };
}

function storySoFar(sheet: BeatSheet, order: number | undefined): string {
  if (order === undefined) return "";
  const s = [...sheet.beats].filter((b) => b.order < order).sort((a, b) => a.order - b.order).map((b) => `${b.title}: ${b.summary}`).join(" ");
  return s.length > 600 ? `…${s.slice(-600)}` : s;
}

function carriedManifest(c: ChainInfo): NonNullable<Manifest["continues"]> {
  return {
    from_pack: c.from_pack, ...(c.source ? { source: c.source } : {}), characters: c.characters,
    flags: c.flags.map((f) => ({ id: f.id, default: f.default === null || typeof f.default === "object" ? false : f.default })),
    party: c.party, inherited: c.inherited, ...(c.art?.length ? { art: c.art } : {}),
  };
}

function deriveFlags(pack: Pack): Flag[] {
  const types = new Map<string, Flag["type"]>();
  const note = (id: string, t: Flag["type"]) => { if (!types.has(id)) types.set(id, t); };
  for (const g of pack.branch_groups) note(g.flag, "string");
  for (const r of pack.tables.relationships) r.thresholds?.forEach((th) => th.sets_flag && note(th.sets_flag, "bool"));
  const sites = collectSites(pack);
  for (const { effect: e } of sites.effects) {
    if (e.op === "flag") note(e.flag, typeof e.value === "boolean" ? "bool" : typeof e.value === "number" ? "int" : "string");
  }
  for (const { condition: c } of sites.conditions) {
    if ("flag" in c) note(c.flag, c.eq !== undefined ? (typeof c.eq === "boolean" ? "bool" : typeof c.eq === "number" ? "int" : "string") : c.gte !== undefined || c.lte !== undefined ? "int" : "bool");
  }
  for (const row of [...pack.tables.npcs, ...pack.tables.companions]) {
    for (const intro of row.storybook ?? []) {
      const c = intro.requires;
      if (c && "flag" in c) note(c.flag, "bool");
    }
  }
  for (const b of pack.tables.beats) b.sets_flags?.forEach((f) => note(f, "bool"));
  const carried = new Map((pack.manifest.continues?.flags ?? []).map((f) => [f.id, f.default]));
  const typeOf = (v: unknown): Flag["type"] => (typeof v === "boolean" ? "bool" : typeof v === "number" ? "int" : "string");
  for (const [id, v] of carried) types.set(id, typeOf(v));
  return [...types.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([id, type]) => {
    const v = carried.get(id);
    return carried.has(id) && typeOf(v) === type
      ? { id, type, default: v as Flag["default"], scope: "campaign" as const }
      : { id, type, default: type === "bool" ? false : type === "int" ? 0 : "", scope: "chapter" as const };
  });
}

/**
 * Run the full Studio pipeline on a beat sheet. Same sheet + same seed + same
 * generators ⇒ identical pack. The trace records every candidate's validity and scores.
 */
export async function runPipeline(input: BeatSheet, opts: PipelineOptions): Promise<PipelineResult> {
  const wrapped = ensureWrapBeat(input);
  const scale = wrapped.meta.playtime_minutes ? scaleSheet(wrapped, wrapped.meta.playtime_minutes) : undefined;
  const sheet = scale?.sheet ?? wrapped;
  const registry: GeneratorRegistry = { ...createStubRegistry(), ...(opts.generators ?? {}) } as GeneratorRegistry;
  const stubs = createStubRegistry();
  const nCand = Math.max(1, opts.candidates ?? 3);
  const scorers = opts.scorers ?? DEFAULT_SCORERS;
  const weights = { ...DEFAULT_WEIGHTS, ...(opts.weights ?? {}) };
  const root = new Rng(opts.seed);
  const prior = opts.prior?.length ? mergePriors(opts.prior) : undefined;
  const plan = planSlots(sheet);
  const canon = new CanonStore(plan.planned);
  const { stat_defs, factions } = moralityStats(sheet);
  const facts: string[] = [];
  const protagonist: Manifest["protagonist"] = {
    allowed_ancestries: ["human", "tiefling_bloodline"], appearance: "human", default_ancestry: "human",
    ...(sheet.meta.pc_name ? { name: sheet.meta.pc_name } : {}), start_level: sheet.meta.level,
  };

  const constraints = (): Constraints => ({
    language: sheet.meta.language,
    tone: sheet.meta.tone,
    level: sheet.meta.level,
    party_size: sheet.meta.party_size,
    stat_defs,
    protagonist,
    facts: [...facts, "The protagonist is human or a human-looking tiefling bloodline; never an elf; always fully human in appearance."],
    forbid: ["underage", "not yet an adult", "pointed ears protagonist"],
    art_style: ART_PROMPT_STYLE,
    morality: {
      axis_stat: "good_evil",
      law_stat: "law_chaos",
      factions,
      favours: Object.fromEntries(sheet.meta.factions.map((f) => [f.id, f.favours])),
    },
    nsfw: {
      require_numeric_effects: true,
      used_tags: canon.all("nsfw_beats").flatMap((n) => n.tags),
      used_mechanics: canon.all("nsfw_beats").map((n) => n.mechanic.type),
    },
  });

  const trace: SlotTrace[] = [];
  const edited = opts.keep ? editedRows(opts.keep) : new Map<TableName, Map<string, { id: string }>>();
  const kept: string[] = [];
  const put = (table: TableName, row: { id: string; provenance?: unknown }) => {
    const mine = edited.get(table)?.get(row.id) as { id: string; provenance?: Record<string, unknown> } | undefined;
    if (!mine) return canon.put(table, row);
    kept.push(`${table}.${row.id}`);
    return canon.put(table, { ...mine, provenance: { ...(mine.provenance ?? {}), edited: true } });
  };
  const recordErrors = (res: SlotResult, slot: SlotSpec): string[] => {
    const errs: string[] = [];
    const table = SLOT_TABLE[slot.kind];
    if ((res.record as { id: string }).id !== slot.id) errs.push(`record id "${(res.record as { id: string }).id}" != slot id "${slot.id}"`);
    for (const e of validateRecord(table, res.record)) errs.push(`${e.path}: ${e.message}`);
    for (const [t, rows] of Object.entries(res.extras ?? {}) as [TableName, { id: string }[]][]) {
      for (const row of rows) for (const e of validateRecord(t, row)) errs.push(`${e.path}: ${e.message}`);
    }
    return errs;
  };
  const scoreOf = (res: SlotResult, ctx: InjectedContext, slot: SlotSpec) => {
    const scores: Partial<Record<ScoreDimension, number>> = {};
    let total = 0;
    let wsum = 0;
    for (const sc of scorers) {
      if (sc.kinds && !sc.kinds.includes(slot.kind)) continue;
      const raw = sc.score(res, ctx, slot);
      if (raw === undefined) continue;
      const v = Math.max(0, Math.min(1, raw));
      scores[sc.dimension] = Math.round(v * 1000) / 1000;
      total += v * weights[sc.dimension];
      wsum += weights[sc.dimension];
    }
    return { scores, total: wsum ? Math.round((total / wsum) * 1000) / 1000 : 0 };
  };

  for (const slot of plan.slots) {
    const beat = slot.beat_id ? sheet.beats.find((b) => b.id === slot.beat_id) : undefined;
    const run = async (gen: SlotGenerator, count: number, label: string) => {
      const out: { res: SlotResult; t: CandidateTrace }[] = [];
      for (let i = 0; i < count; i++) {
        const ctx: InjectedContext = {
          sheet, beat, story_so_far: storySoFar(sheet, beat?.order), canon, constraints: constraints(),
          rng: root.fork(slot.key).fork(`${label}${i}`),
          candidate: `${label}${i}`,
          ...(prior ? { prior } : {}),
        };
        let res: SlotResult;
        let errors: string[];
        try {
          res = await (gen as SlotGenerator<SlotKind>).generate(ctx, slot as SlotSpec<SlotKind>);
          errors = recordErrors(res, slot);
        } catch (e) {
          res = { record: { id: slot.id } as never };
          errors = [`generator threw: ${(e as Error).message}`];
        }
        const { scores, total } = errors.length ? { scores: {}, total: 0 } : scoreOf(res, ctx, slot);
        const rewrites = (res.notes ?? []).filter((n) => n.startsWith("writer rewrite ")).map((n) => n.slice("writer ".length));
        out.push({ res, t: { index: i, valid: errors.length === 0, errors, scores, total, ...(rewrites.length ? { rewrites } : {}) } });
      }
      return out;
    };
    // A hand-edited main record is not rewritten: only the stub runs, for any extras the slot owns.
    const keepMain = edited.get(SLOT_TABLE[slot.kind])?.has(slot.id) ?? false;
    const wrapScene = slot.kind === "scene" && !!sheet.beats.find((b) => b.id === slot.beat_id)?.wrap;
    const gen = (keepMain || wrapScene ? stubs[slot.kind] : registry[slot.kind]) as SlotGenerator;
    let cands = await run(gen, keepMain ? 1 : Math.max(1, opts.candidatesByKind?.[slot.kind] ?? nCand), "c");
    let fallback = false;
    let rejected: CandidateTrace[] = [];
    if (!cands.some((c) => c.t.valid) && gen !== stubs[slot.kind]) {
      rejected = cands.map((c) => c.t);
      cands = await run(stubs[slot.kind] as SlotGenerator, 1, "fallback");
      fallback = true;
    }
    const valid = cands.filter((c) => c.t.valid);
    const best = (valid.length ? valid : cands).reduce((a, b) => (b.t.total > a.t.total ? b : a));
    const used = fallback ? stubs[slot.kind] : gen;
    const prov = { generator: used.id, version: used.version, seed: `${opts.seed}/${slot.key}/${fallback ? "fallback" : "c"}${best.t.index}`, score: best.t.total };
    const table = SLOT_TABLE[slot.kind];
    put(table, { ...(best.res.record as unknown as { id: string }), provenance: prov });
    for (const [t, rows] of Object.entries(best.res.extras ?? {}) as [TableName, { id: string }[]][]) {
      for (const row of rows) put(t, { ...row, provenance: prov } as { id: string });
    }
    const record = canon.get(table, slot.id) ?? best.res.record;
    if (slot.kind === "npc" || slot.kind === "companion") {
      const c = record as TableRows["npcs"];
      facts.push(`${c.id} (${textOf(c.name)}) is ${c.ancestry}, age ${c.age}${"role" in c ? `, ${c.role}` : ""}.`);
    } else if (slot.kind === "location") {
      const l = record as TableRows["locations"];
      facts.push(`${l.id} is called ${textOf(l.name)} (${l.kind}).`);
    }
    const st: SlotTrace = { key: slot.key, kind: slot.kind, id: slot.id, ...(slot.beat_id ? { beat_id: slot.beat_id } : {}), generator: used.id, candidates: cands.map((c) => c.t), ...(rejected.length ? { rejected } : {}), chosen: best.t.index, fallback, ...(keepMain ? { kept: true } : {}) };
    trace.push(st);
    opts.onSlot?.(st);
  }

  // Beats table: the edited sheet plus generated references.
  const beats: Beat[] = [...sheet.beats].sort((a, b) => a.order - b.order).map((b) => {
    const refs = plan.beatRefs.get(b.id)!;
    const scene = canon.get("scenes", ids.scene(b.id));
    const moralNode = scene?.nodes?.find((n) => n.kind === "moral");
    const groups = plan.branchGroups.filter((g) => g.beat_id === b.id).map((g) => g.id);
    return {
      id: b.id, order: b.order, kind: b.kind, title: b.title, summary: b.summary,
      ...(b.tone.length ? { tone: b.tone } : {}),
      optional: b.optional,
      location_ids: b.location_ids,
      ...(b.npc_ids.length ? { npc_ids: b.npc_ids } : {}),
      ...(b.companion_ids.length ? { companion_ids: b.companion_ids } : {}),
      ...(refs.check_ids.length ? { check_ids: refs.check_ids } : {}),
      ...(refs.encounter_ids.length ? { encounter_ids: refs.encounter_ids } : {}),
      ...(refs.nsfw_beat_ids.length ? { nsfw_beat_ids: refs.nsfw_beat_ids } : {}),
      scene_ids: refs.scene_ids,
      ...(b.path ? { path: b.path } : {}),
      ...(moralNode?.moral_die ? { moral_die: moralNode.moral_die } : {}),
      ...(groups.length ? { branch_group_ids: groups } : {}),
      ...(b.variants.length ? { variants: b.variants.map((v) => ({ path: v.path, summary: v.summary })) } : {}),
      ...(b.requires ? { requires: b.requires } : {}),
      sets_flags: [ids.doneFlag(b.id), ...b.flags],
      ...(b.notes ? { notes: b.notes } : {}),
      ...(b.wrap ? { wrap: true } : {}),
    };
  });

  const tables = Object.fromEntries(TABLE_NAMES.map((t) => [t, t === "beats" ? beats : [...canon.all(t)]])) as Pack["tables"];
  const pack: Pack = {
    manifest: {
      format: "ero-pack",
      schema_version: 1,
      pack_id: sheet.meta.pack_id,
      version: sheet.meta.version,
      title: sheet.meta.title,
      language: sheet.meta.language,
      content: { rating: "adult", all_characters_adult: true, ...(sheet.meta.themes.length ? { themes: sheet.meta.themes } : {}) },
      chapter: { index: sheet.meta.chapter, title: sheet.meta.title, level_range: [sheet.meta.level, sheet.meta.level + 1] },
      entry: { scene: plan.entryScene, location: plan.entryLocation },
      protagonist,
      stat_defs,
      ...(factions.length ? { factions } : {}),
      morality: { axis_stat: "good_evil", heroic_at: 25, evil_at: -25 },
      moral_die: { die: "d6", alignment_bias: { step: 25, max_shift: 4 } },
      files: Object.fromEntries(TABLE_NAMES.map((t) => [t, { path: TABLE_PATHS[t] }])) as Manifest["files"],
      assets_dir: "art",
      attribution: "ATTRIBUTION.md",
      ...(sheet.meta.continues?.from_pack || sheet.meta.continues?.source ? { continues: carriedManifest(sheet.meta.continues) } : {}),
      ...(sheet.meta.playtime_minutes ? { playtime: { target_minutes: sheet.meta.playtime_minutes } } : {}),
      build: {
        tool: "ero-studio",
        tool_version: STUDIO_VERSION,
        seed: opts.seed,
        generators: Object.fromEntries(Object.entries(registry).map(([k, g]) => [k, `${g.id}@${g.version}`])),
        ...(opts.built_at ? { built_at: opts.built_at } : {}),
      },
    },
    tables,
    art_style: ART_PROMPT_STYLE.style_ref,
    branch_groups: plan.branchGroups,
  };
  const rebalanced = rebalanceEncounters(pack, new Set(edited.get("encounters")?.keys() ?? []));
  for (const st of trace) if (st.kind === "encounter" && rebalanced.has(st.id)) st.rebalanced = rebalanced.get(st.id);
  attachStudioContracts(pack, sheet);
  pack.tables.flags = deriveFlags(pack);
  for (const t of TABLE_NAMES) pack.manifest.files[t].count = pack.tables[t].length;
  if (pack.manifest.playtime) pack.manifest.playtime.estimated_minutes = estimatePack(pack).minutes;
  stampHashes(pack);
  const dropped = [...edited].flatMap(([t, rows]) => [...rows.keys()].filter((id) => !canon.has(t, id)).map((id) => `${t}.${id}`));
  return { pack, trace, edits: { kept, dropped }, issues: validatePack(pack), ...(scale ? { scale } : {}) };
}
