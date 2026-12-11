import type { BeatSheet } from "../analyzer/types";
import { applyChain, resolveChain, type ChainSource } from "../chain/chain";
import { priorFromRuntime, type PriorChapter } from "../chain/prior";
import { packToFiles, type ExportResult } from "../export/pack-files";
import type { GeneratorRegistry, PipelineResult, SlotKind } from "../generators/contracts";
import type { Condition } from "../ir/types";
import { runPipeline } from "../pipeline/run";
import type { RuntimePack } from "../runtime/types";
import type { CampaignPlan } from "./plan";

export interface CampaignBuildOptions {
  /** Base seed; chapter k uses `<seed>.<k+1>` unless `seeds[k]` is set. */
  seed: string;
  seeds?: (string | undefined)[];
  candidates?: number;
  candidatesByKind?: Partial<Record<SlotKind, number>>;
  generators?: Partial<GeneratorRegistry>;
  onChapter?: (k: number) => void;
}

export interface ChapterBuild {
  index: number;
  seed: string;
  sheet: BeatSheet;
  result: PipelineResult;
  export: ExportResult;
  /** Stable digest of the exported files, to tell which chapters a regeneration changed. */
  digest: string;
}

/** What later chapters and the chain check need from a built chapter; a pack read back from disk is enough. */
export interface ChapterRef {
  index: number;
  seed: string;
  digest: string;
  export: Pick<ExportResult, "runtime">;
}

export interface CampaignBuild<C extends ChapterRef = ChapterBuild> {
  chapters: C[];
  chain: ChainCheck;
}

export interface ChainCheck {
  ok: boolean;
  errors: string[];
}

export const chapterSeed = (opts: Pick<CampaignBuildOptions, "seed" | "seeds">, k: number) => opts.seeds?.[k] ?? `${opts.seed}.${k + 1}`;

export function digest(files: Record<string, string>): string {
  let h = 0x811c9dc5;
  for (const k of Object.keys(files).sort()) for (const s of [k, files[k]!]) for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 0x01000193) >>> 0;
  return h.toString(16).padStart(8, "0");
}

/** Characters chapter k carries: the PC, every companion, and NPCs that appear in chapter k or later. */
function carryIds(plan: CampaignPlan, k: number, prev: RuntimePack): string[] {
  const later = new Set(plan.chapters.slice(k).flatMap((c) => c.sheet.npcs.map((n) => n.id)));
  return prev.characters.filter((c) => c.kind === "pc" || c.kind === "companion" || (c.kind === "npc" && later.has(c.id))).map((c) => c.id);
}

/** Build chapter k on top of chapter k-1's runtime pack. */
export async function buildChapter(plan: CampaignPlan, k: number, prev: ChapterRef | undefined, priors: PriorChapter[], seed: string, opts: CampaignBuildOptions): Promise<ChapterBuild> {
  const sheet = structuredClone(plan.chapters[k]!.sheet);
  if (prev) {
    const src: ChainSource = { pack: prev.export.runtime };
    const recruited = prev.export.runtime.characters.filter((c) => c.kind === "companion").map((c) => c.id);
    const { info, warnings } = resolveChain(src, { characters: carryIds(plan, k, prev.export.runtime), party: recruited });
    sheet.warnings.push(...warnings);
    applyChain(sheet, info);
  }
  const result = await runPipeline(sheet, {
    seed,
    candidates: opts.candidates ?? 3,
    prior: priors,
    ...(opts.generators ? { generators: opts.generators } : {}),
    ...(opts.candidatesByKind ? { candidatesByKind: opts.candidatesByKind } : {}),
  });
  const exp = packToFiles(result.pack, { beatSheet: sheet, trace: result.trace, prior: priors });
  return { index: k, seed, sheet, result, export: exp, digest: digest(exp.files) };
}

/** Build every chapter in order; each continues the one before it. */
export async function buildCampaign(plan: CampaignPlan, opts: CampaignBuildOptions): Promise<CampaignBuild> {
  const chapters: ChapterBuild[] = [];
  for (let k = 0; k < plan.chapters.length; k++) {
    opts.onChapter?.(k);
    chapters.push(await buildChapter(plan, k, chapters[k - 1], chapters.map((c) => priorFromRuntime(c.export.runtime)), chapterSeed(opts, k), opts));
  }
  return { chapters, chain: chainCheck(plan, chapters) };
}

/**
 * Rebuild chapter k with a new seed. Earlier chapters are kept as they are; later chapters are rebuilt
 * on top of the new one with their own seeds, so carried characters, flags and party stay consistent.
 */
export async function regenerateChapter(plan: CampaignPlan, build: CampaignBuild<ChapterRef>, k: number, seed: string, opts: CampaignBuildOptions): Promise<CampaignBuild<ChapterRef> & { changed: number[] }> {
  if (k < 0 || k >= plan.chapters.length) throw new Error(`campaign: no chapter ${k + 1}`);
  const chapters: ChapterRef[] = build.chapters.slice(0, k);
  const seeds = build.chapters.map((c) => c.seed);
  seeds[k] = seed;
  for (let j = k; j < plan.chapters.length; j++) {
    opts.onChapter?.(j);
    chapters.push(await buildChapter(plan, j, chapters[j - 1], chapters.map((c) => priorFromRuntime(c.export.runtime)), seeds[j] ?? chapterSeed(opts, j), opts));
  }
  const changed = chapters.filter((c, j) => c.digest !== build.chapters[j]?.digest).map((c) => c.index);
  return { chapters, chain: chainCheck(plan, chapters), changed };
}

function condFlags(c: Condition | undefined, out: Set<string>): void {
  if (!c) return;
  if ("flag" in c) out.add(c.flag);
  else if ("all" in c) c.all.forEach((x) => condFlags(x, out));
  else if ("any" in c) c.any.forEach((x) => condFlags(x, out));
  else if ("not" in c) condFlags(c.not, out);
}

/** Every chapter continues the previous pack, carries what later chapters read, and each thread gate is set earlier. */
export function chainCheck(plan: CampaignPlan, chapters: readonly ChapterRef[]): ChainCheck {
  const errors: string[] = [];
  for (const c of chapters) {
    const m = c.export.runtime.manifest;
    const prev = chapters[c.index - 1]?.export.runtime;
    const carry = m.start?.carry;
    if (!prev) {
      if (carry) errors.push(`chapter ${c.index + 1}: the first chapter must not continue another pack`);
      continue;
    }
    if (!carry) { errors.push(`chapter ${c.index + 1}: does not continue ${prev.manifest.id}`); continue; }
    if (carry.from_pack !== prev.manifest.id) errors.push(`chapter ${c.index + 1}: continues ${carry.from_pack}, expected ${prev.manifest.id}`);
    const prevFlags = new Set(Object.keys(prev.manifest.start?.flags ?? {}));
    for (const f of carry.flags) if (!prevFlags.has(f)) errors.push(`chapter ${c.index + 1}: carries flag ${f} that ${prev.manifest.id} never declares`);
    const chars = new Set(c.export.runtime.characters.map((x) => x.id));
    for (const id of carry.characters) if (!chars.has(id)) errors.push(`chapter ${c.index + 1}: carried character ${id} is missing from the pack`);
    for (const id of m.start?.party ?? []) if (!chars.has(id)) errors.push(`chapter ${c.index + 1}: party member ${id} is missing from the pack`);
    for (const id of prev.characters.filter((x) => x.kind === "companion").map((x) => x.id)) if (!chars.has(id)) errors.push(`chapter ${c.index + 1}: companion ${id} from chapter ${c.index} was dropped`);
  }
  // Thread gates read flags set by an earlier stage; the setting chapter must declare them so they carry.
  for (const t of plan.threads) {
    for (const s of t.stages) {
      if (!s.gate) continue;
      const need = new Set<string>();
      condFlags(s.gate, need);
      const setBefore = chapters.slice(0, s.chapter).some((c) => [...need].every((f) => f in (c.export.runtime.manifest.start?.flags ?? {}) || c.export.runtime.nodes.some((n) => JSON.stringify(n).includes(`"${f}"`))));
      const carried = [...need].every((f) => chapters[s.chapter]?.export.runtime.manifest.start?.carry?.flags.includes(f));
      if (!setBefore) errors.push(`thread ${t.id}: chapter ${s.chapter + 1} reads ${[...need].join(", ")} that no earlier chapter sets`);
      else if (!carried) errors.push(`thread ${t.id}: chapter ${s.chapter + 1} reads ${[...need].join(", ")} but does not carry it`);
    }
  }
  return { ok: errors.length === 0, errors };
}
