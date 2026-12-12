import { analyzeWithLlm } from "../analyzer/llm";
import { analyzeOutline } from "../analyzer/outline";
import type { SlotKind } from "../generators/contracts";
import { cjkRatio, screenStyle } from "../llm/screen";
import { textOf } from "../core/ids";
import { RecordedClient, type LlmFixture } from "../llm/recorded";
import { createLlmGenerators, LLM_KINDS } from "../llm/registry";
import type { BeatSheet } from "../analyzer/types";
import { canonicalJson, packToFiles, type ExportResult } from "../export/pack-files";
import type { PipelineOptions } from "../pipeline/run";
import { runPipeline } from "../pipeline/run";
import type { Pack, TableName } from "../ir/types";
import { unreachableScenes } from "../ir/validate";

export interface FixtureConfig {
  seed: string;
  alt_seed: string;
  candidates?: number;
  /** Expected analyzer warnings (substrings); anything else fails the eval. */
  allow_warnings?: string[];
  /** Validator warning codes tolerated for this fixture. */
  allow_issue_codes?: string[];
  /** Runtime validator warnings tolerated (substrings), e.g. "dead end". */
  allow_runtime_warnings?: string[];
  /** Replay recorded model replies (no network) through the LLM analyzer and generators. */
  llm?: {
    /** Recording next to outline.md. */
    fixture: string;
    analyzer?: boolean;
    kinds?: SlotKind[];
    candidates_by_kind?: Partial<Record<SlotKind, number>>;
    /** Call keys whose recorded reply must be rejected by the screens (bad candidates on purpose). */
    expect_rejected?: string[];
    /** Call keys whose recorded reply fails the screens and is fixed by the writer's rewrite round. */
    expect_rewritten?: string[];
    /** Minimum share of runtime lines in the pack language (default 0.95). */
    min_language_share?: number;
  };
}

export interface Fixture {
  name: string;
  outline: string;
  config: FixtureConfig;
  llm?: LlmFixture;
}

export interface Invariant {
  name: string;
  ok: boolean;
  detail?: string;
}

/** Seed-independent structure: if this changes, the planner or analyzer changed. */
export interface Shape {
  slot_keys: string[];
  ids: Partial<Record<TableName, string[]>>;
  branch_groups: string[];
}

export interface EvalSummary {
  fixture: string;
  seed: string;
  shape: Shape;
  stats: {
    counts: Record<string, number>;
    nsfw: { tags: string[]; mechanics: string[]; framing: string[] };
    encounters: { id: string; difficulty: string; adjusted_xp: number }[];
    moral_dice: number;
    runtime: { nodes: Record<string, number>; characters: number; hotspots: number; moral_tables: string[]; compile_notes: number };
    mean_score: Record<string, number>;
    fallbacks: number;
    llm?: { calls: number; rejected: string[] };
  };
  invariants: Invariant[];
  digest: string;
}

/** Tables whose ids come only from the planner (never from generator extras). */
const SHAPE_TABLES: TableName[] = ["beats", "locations", "npcs", "companions", "encounters", "nsfw_beats", "scenes", "bestiary", "branches", "relationships"];

async function digestOf(files: Record<string, string>): Promise<string> {
  const text = Object.keys(files).sort().map((k) => `${k}\n${files[k]}`).join("\n");
  const buf = await globalThis.crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("").slice(0, 16);
}

function shapeOf(pack: Pack, slotKeys: string[]): Shape {
  const ids: Shape["ids"] = {};
  for (const t of SHAPE_TABLES) ids[t] = (pack.tables[t] as { id: string }[]).map((r) => r.id).sort();
  return { slot_keys: slotKeys, ids, branch_groups: pack.branch_groups.map((g) => g.id) };
}

function invariantsOf(pack: Pack, sheet: BeatSheet, cfg: FixtureConfig, issues: Awaited<ReturnType<typeof runPipeline>>["issues"], exp: ExportResult): Invariant[] {
  const t = pack.tables;
  const inv: Invariant[] = [];
  const add = (name: string, ok: boolean, detail?: string) => inv.push({ name, ok, ...(detail && !ok ? { detail } : {}) });
  add("runtime_pack_valid", exp.report.ok, exp.report.errors.slice(0, 5).join("; "));
  const rtAllowed = cfg.allow_runtime_warnings ?? [];
  const rtUnexpected = exp.report.warnings.filter((w) => !rtAllowed.some((a) => w.includes(a)));
  add("no_unexpected_runtime_warnings", rtUnexpected.length === 0, rtUnexpected.slice(0, 5).join("; "));
  const intimate = exp.runtime.nodes.filter((n) => n.type === "intimate");
  add("runtime_intimate_consensual", intimate.length === t.nsfw_beats.length && intimate.every((n) => n.consent === true));
  add("runtime_intimate_full_choice", intimate.every((n) => {
    const cs = n.choices ?? [];
    return cs.some((c) => c.role === "accept") && cs.some((c) => c.role === "alternate") && cs.some((c) => c.role === "refuse" && (c.effects?.length ?? 0) > 0) && cs.every((c) => !c.hidden_if_locked);
  }));
  add("nsfw_proposals_visible", t.scenes.every((s) => s.nodes.every((nd) => (nd.choices ?? []).every((c) => !c.goto?.node?.endsWith("_play") || !c.requires || c.show_locked === true))));
  const pc = exp.runtime.characters.find((c) => c.kind === "pc");
  add("runtime_pc_human", !!pc && pc.appearance === "human" && ["human", "tiefling_bloodline"].includes(pc.ancestry ?? ""));
  add("runtime_exclusive_groups", pack.branch_groups.every((g) => exp.runtime.nodes.some((n) => n.choices?.filter((c) => c.exclusive === g.id).length! >= 2)));
  add("validator_ok", issues.ok, issues.errors.slice(0, 5).map((e) => `${e.code} ${e.path}`).join("; "));
  const allowed = new Set(cfg.allow_issue_codes ?? []);
  const unexpected = issues.warnings.filter((w) => !allowed.has(w.code));
  add("no_unexpected_warnings", unexpected.length === 0, unexpected.slice(0, 5).map((w) => `${w.code} ${w.path}`).join("; "));
  const allowAn = cfg.allow_warnings ?? [];
  const anUnexpected = sheet.warnings.filter((w) => !allowAn.some((a) => w.includes(a)));
  add("no_unexpected_analyzer_warnings", anUnexpected.length === 0, anUnexpected.slice(0, 3).join("; "));
  const chars = [...t.npcs, ...t.companions];
  add("all_characters_adult", chars.every((c) => c.adult === true && c.age >= 18 && (c.apparent_age ?? 18) >= 18));
  add("protagonist_human_appearance", pack.manifest.protagonist.appearance === "human" && !pack.manifest.protagonist.allowed_ancestries.some((a) => !["human", "tiefling_bloodline"].includes(a)));
  add("nsfw_numeric_outcomes", t.nsfw_beats.every((n) => [n.outcomes.success, n.outcomes.failure].every((o) => o.effects.some((e) => e.op === "stat" || e.op === "modifier"))));
  add("nsfw_all_consensual", t.nsfw_beats.every((n) => n.consent === true));
  add("dark_nsfw_gated_with_consequences", t.nsfw_beats.every((n) => n.framing !== "dark" || (!!n.requires && !!n.victims_faction)));
  add("nsfw_reachable_from_scene", t.nsfw_beats.every((n) => t.scenes.some((s) => s.id === n.scene_id && s.nodes.some((x) => x.nsfw_beat_id === n.id))));
  add("scenes_reachable", unreachableScenes(pack).length === 0, unreachableScenes(pack).join(", "));
  const groupsOk = pack.branch_groups.every((g) => {
    const paths = new Set(t.branches.filter((b) => b.group_id === g.id).map((b) => b.path));
    return paths.size >= 2;
  });
  add("branch_groups_have_alternatives", groupsOk);
  add("branches_committable", t.branches.every((b) => t.scenes.some((s) => s.nodes.some((n) => n.choices?.some((c) => c.effects?.some((e) => e.op === "branch" && e.branch === b.id))))));
  add("encounters_in_band", t.encounters.every((e) => e.budget.simulated_win !== undefined || e.budget.adjusted_xp >= e.budget.threshold_xp));
  const styleHits = t.checks.flatMap((c) => [
    ...[c.success, c.failure].flatMap((o) => screenStyle(textOf(o.text, sheet.meta.language), "outcome")),
    ...(c.label ? screenStyle(textOf(c.label, sheet.meta.language), "choice") : []),
  ].map((h) => `${c.id}: ${h.rule} "${h.match.slice(0, 30)}"`));
  add("checks_concrete_and_stanced", styleHits.length === 0, styleHits.slice(0, 3).join("; "));
  add("style_clean", exp.style.length === 0, exp.style.slice(0, 3).join("; "));
  const wrapBeat = t.beats.find((b) => b.wrap);
  add("chapter_wrap_beat", !!wrapBeat, "generated packs need a wrap beat");
  const wrapNode = exp.runtime.chapters[0]?.wrap_node;
  add("runtime_wrap_node", !!wrapNode && exp.runtime.nodes.some((n) => n.id === wrapNode && n.type === "end"), wrapNode ?? "missing wrap_node");
  add("studio_arcs_board", (pack.studio?.arcs?.arcs.length ?? 0) >= 0 && !!exp.files["_studio/arcs.json"]);
  const book = pack.studio?.storybook;
  const entries = (book?.entries ?? []) as { intros?: { stage: string; text: string }[] }[];
  add("storybook_pc_pov", book?.pov === "pc" && entries.every((e) => (e.intros ?? []).some((i) => i.stage === "meet" && /你|You /.test(i.text))), "storybook intros must be protagonist POV");
  return inv;
}

export async function runFixture(fx: Fixture, seed: string, opts: Partial<PipelineOptions> = {}, useLlm = true, recorder?: RecordedClient): Promise<EvalSummary> {
  const llmCfg = useLlm && fx.llm ? fx.config.llm : undefined;
  const client = llmCfg ? (recorder ?? new RecordedClient(fx.llm!, { mode: "replay" })) : undefined;
  const sheet = client && llmCfg?.analyzer ? await analyzeWithLlm(fx.outline, client, { fallback: false }) : analyzeOutline(fx.outline);
  const res = await runPipeline(sheet, {
    seed, candidates: fx.config.candidates ?? 3, ...opts,
    ...(client ? { generators: createLlmGenerators(client, llmCfg!.kinds ?? LLM_KINDS), candidatesByKind: llmCfg!.candidates_by_kind } : {}),
  });
  const exp = packToFiles(res.pack);
  const rejected = res.trace.flatMap((s) => s.candidates.filter((c) => !c.valid && c.errors.some((e) => /rejected/.test(e))).map((c) => `${s.key}#c${c.index}`)).sort();
  const llmInvariants: Invariant[] = [];
  if (client && llmCfg) {
    const add = (name: string, ok: boolean, detail?: string) => llmInvariants.push({ name, ok, ...(detail && !ok ? { detail } : {}) });
    add("llm_replay_complete", client.misses.length === 0, client.misses.slice(0, 5).join(", "));
    add("llm_no_prompt_drift", client.drift.length === 0, client.drift.slice(0, 5).join(", "));
    const kinds = new Set(llmCfg.kinds ?? LLM_KINDS);
    const fell = res.trace.filter((s) => kinds.has(s.kind) && s.fallback).map((s) => s.key);
    add("llm_slots_written", fell.length === 0, fell.slice(0, 5).join(", "));
    const expected = (llmCfg.expect_rejected ?? []).map((k) => k.replace(/^[a-z]+:/, "")).sort();
    add("llm_bad_candidates_rejected", expected.every((k) => rejected.includes(k)), `expected ${expected.join(", ")}; got ${rejected.join(", ")}`);
    const rewritten = res.trace.flatMap((s) => s.candidates.filter((c) => c.valid && c.rewrites?.length).map((c) => `${s.key}#c${c.index}`)).sort();
    const expectFixed = (llmCfg.expect_rewritten ?? []).map((k) => k.replace(/^[a-z]+:/, "")).sort();
    add("llm_rewrites_fixed", expectFixed.every((k) => rewritten.includes(k)), `expected ${expectFixed.join(", ")}; got ${rewritten.join(", ") || "none"}`);
    if (sheet.meta.language.startsWith("zh")) {
      const lines = exp.runtime.nodes.flatMap((n) => [n.text ?? "", ...(n.choices ?? []).map((c) => c.text)]).filter((t) => t.replace(/\[[^\]]*\]/g, "").trim().length >= 4);
      const share = lines.filter((t) => cjkRatio(t.replace(/\[[^\]]*\]/g, "")) >= 0.5).length / Math.max(1, lines.length);
      const min = llmCfg.min_language_share ?? 0.95;
      add("llm_text_in_pack_language", share >= min, `${Math.round(share * 100)}% of ${lines.length} runtime lines in ${sheet.meta.language} (< ${min * 100}%): ${lines.filter((t) => cjkRatio(t) < 0.5).slice(0, 3).join(" | ")}`);
    }
  }
  const t = res.pack.tables;
  const byKind = new Map<string, number[]>();
  for (const s of res.trace) {
    const chosen = s.candidates.find((c) => c.index === s.chosen);
    (byKind.get(s.kind) ?? byKind.set(s.kind, []).get(s.kind)!).push(chosen?.total ?? 0);
  }
  const moralDice = t.checks.filter((c) => c.moral_die).length + t.nsfw_beats.filter((n) => n.moral_die).length
    + t.scenes.reduce((a, s) => a + s.nodes.filter((n) => n.moral_die).length, 0);
  return {
    fixture: fx.name,
    seed,
    shape: shapeOf(res.pack, res.trace.map((s) => s.key)),
    stats: {
      counts: Object.fromEntries(Object.entries(res.pack.tables).sort(([a], [b]) => a.localeCompare(b)).map(([k, rows]) => [k, rows.length])),
      nsfw: {
        tags: [...new Set(t.nsfw_beats.flatMap((n) => n.tags))].sort(),
        mechanics: t.nsfw_beats.map((n) => n.mechanic.type),
        framing: t.nsfw_beats.map((n) => n.framing ?? "warm"),
      },
      encounters: t.encounters.map((e) => ({ id: e.id, difficulty: e.difficulty, adjusted_xp: e.budget.adjusted_xp })),
      moral_dice: moralDice,
      runtime: {
        nodes: exp.runtime.nodes.reduce<Record<string, number>>((a, n) => ({ ...a, [n.type ?? "dialogue"]: (a[n.type ?? "dialogue"] ?? 0) + 1 }), {}),
        characters: exp.runtime.characters.length,
        hotspots: exp.runtime.chapters.reduce((a, c) => a + (c.map?.hotspots?.length ?? 0), 0),
        moral_tables: Object.keys(exp.runtime.manifest.moral_tables ?? {}),
        compile_notes: exp.notes.length,
      },
      mean_score: Object.fromEntries([...byKind.entries()].sort().map(([k, v]) => [k, Math.round((v.reduce((a, b) => a + b, 0) / v.length) * 1000) / 1000])),
      fallbacks: res.trace.filter((s) => s.fallback).length,
      ...(client ? { llm: { calls: client.calls.length, rejected } } : {}),
    },
    invariants: [...invariantsOf(res.pack, sheet, fx.config, res.issues, exp), ...llmInvariants],
    digest: await digestOf(exp.files),
  };
}

export interface FixtureReport {
  primary: EvalSummary;
  /** Same seed again: must be byte-identical. */
  deterministic: boolean;
  /** Different seed: same shape, different content. */
  alt_same_shape: boolean;
  alt_differs: boolean;
}

export async function evaluateFixture(fx: Fixture): Promise<FixtureReport> {
  const primary = await runFixture(fx, fx.config.seed);
  const again = await runFixture(fx, fx.config.seed);
  // Recordings answer one seed's prompts; the alt-seed run checks shape and variety with the stubs.
  const alt = await runFixture(fx, fx.config.alt_seed, {}, false);
  const altBase = fx.llm ? await runFixture(fx, fx.config.seed, {}, false) : primary;
  return {
    primary,
    deterministic: canonicalJson(primary) === canonicalJson(again),
    alt_same_shape: canonicalJson(altBase.shape) === canonicalJson(alt.shape),
    alt_differs: altBase.digest !== alt.digest,
  };
}

/** What gets committed under evals/expected/: everything except volatile score floats is exact. */
export function snapshotOf(r: FixtureReport): unknown {
  return {
    fixture: r.primary.fixture,
    seed: r.primary.seed,
    digest: r.primary.digest,
    shape: r.primary.shape,
    stats: r.primary.stats,
    invariants: r.primary.invariants,
    determinism: { same_seed_identical: r.deterministic, alt_seed_same_shape: r.alt_same_shape, alt_seed_differs: r.alt_differs },
  };
}
