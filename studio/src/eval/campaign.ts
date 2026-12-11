import { buildCampaign, regenerateChapter, type CampaignBuild, type CampaignBuildOptions } from "../campaign/build";
import { planCampaign, type CampaignPlan, type ThreadKind } from "../campaign/plan";
import { parseMinutes } from "../core/playtime";
import { createLlmGenerators } from "../llm/registry";
import { StubLlmClient, STUB_LLM_KINDS } from "../llm/stub";

export interface CampaignFixture {
  name: string;
  outline: string;
  config: {
    seed: string;
    playtime: string;
    chapter_min?: string;
    candidates?: number;
    expect_chapters?: number;
    /** "stub": the offline stub LLM drives the writer path. */
    llm?: "stub";
    regen: { chapter: number; seed: string };
  };
}

export interface Invariant {
  name: string;
  ok: boolean;
  detail?: string;
}

export interface CampaignReport {
  name: string;
  plan: CampaignPlan;
  build: CampaignBuild;
  invariants: Invariant[];
  digests: string[];
  regen: { chapter: number; changed: number[]; digests: string[] };
  deterministic: boolean;
}

const THREAD_KINDS: ThreadKind[] = ["romance", "rival", "reward", "shop", "pivot"];

async function run(fx: CampaignFixture) {
  const total = parseMinutes(fx.config.playtime);
  const chapterMin = parseMinutes(fx.config.chapter_min ?? "30m");
  const plan = planCampaign(fx.outline, { ...(total ? { total } : {}), ...(chapterMin ? { chapterMin } : {}) });
  const client = fx.config.llm === "stub" ? new StubLlmClient() : undefined;
  const opts: CampaignBuildOptions = { seed: fx.config.seed, candidates: fx.config.candidates ?? 2, ...(client ? { generators: createLlmGenerators(client, STUB_LLM_KINDS) } : {}) };
  const build = await buildCampaign(plan, opts);
  const k = fx.config.regen.chapter - 1;
  const regen = await regenerateChapter(plan, build, k, fx.config.regen.seed, opts);
  return { plan, build, regen, total, chapterMin, calls: client?.calls.length ?? 0 };
}

/** Plan, build and regenerate one campaign fixture; every invariant must hold and two runs must agree. */
export async function evaluateCampaign(fx: CampaignFixture): Promise<CampaignReport> {
  const a = await run(fx);
  const b = await run(fx);
  const { plan, build, regen } = a;
  const inv: Invariant[] = [];
  const add = (name: string, ok: boolean, detail?: string) => inv.push({ name, ok, ...(ok || !detail ? {} : { detail }) });
  const n = plan.chapters.length;
  add("chapter_count", n === (fx.config.expect_chapters ?? n), `${n} chapters, expected ${fx.config.expect_chapters}`);
  add("budgets_sum_to_total", plan.chapters.reduce((s, c) => s + c.budget, 0) === a.total, `${plan.chapters.map((c) => c.budget).join("+")} ≠ ${a.total}`);
  add("budgets_at_least_min", plan.chapters.every((c) => c.budget >= (a.chapterMin ?? 30)));
  add("acts_1_2_3", plan.chapters[0]?.act === 1 && plan.chapters[n - 1]?.act === 3 && plan.chapters.slice(1, -1).every((c) => c.act === 2));
  for (const c of build.chapters) {
    const budget = plan.chapters[c.index]!.budget;
    add(`ch${c.index + 1}_reaches_budget`, c.export.playtime.minutes >= budget, `${c.export.playtime.minutes} < ${budget}`);
    add(`ch${c.index + 1}_reports_pass`, c.result.issues.ok && c.export.report.ok, [...c.result.issues.errors.map((e) => `${e.code} ${e.path}`), ...c.export.report.errors].slice(0, 3).join("; "));
    add(`ch${c.index + 1}_continues_previous`, c.index === 0 ? !c.export.runtime.manifest.start?.carry : c.export.runtime.manifest.start?.carry?.from_pack === build.chapters[c.index - 1]!.export.runtime.manifest.id);
  }
  add("chain_ok", build.chain.ok, build.chain.errors.slice(0, 3).join("; "));
  const kinds = new Set(plan.threads.map((t) => t.kind));
  add("all_thread_kinds", THREAD_KINDS.every((k) => kinds.has(k)), `missing ${THREAD_KINDS.filter((k) => !kinds.has(k)).join(", ")}`);
  add("shops_in_every_chapter", build.chapters.every((c) => (c.export.runtime.shops?.length ?? 0) > 0 && c.export.runtime.nodes.some((x) => x.type === "shop")));
  if (fx.config.llm === "stub") add("stub_llm_used", a.calls > 0);
  const k = fx.config.regen.chapter - 1;
  add("regen_keeps_earlier_chapters", regen.chapters.slice(0, k).every((c, j) => c.digest === build.chapters[j]!.digest));
  add("regen_changes_chapter", regen.changed.includes(k));
  add("regen_chain_ok", regen.chain.ok, regen.chain.errors.slice(0, 3).join("; "));
  const digests = build.chapters.map((c) => c.digest);
  const deterministic = digests.join() === b.build.chapters.map((c) => c.digest).join() && regen.chapters.map((c) => c.digest).join() === b.regen.chapters.map((c) => c.digest).join();
  return { name: fx.name, plan, build, invariants: inv, digests, regen: { chapter: k, changed: regen.changed, digests: regen.chapters.map((c) => c.digest) }, deterministic };
}

/** What evals/expected/campaign-<name>.json pins: the plan's shape, threads and every chapter digest. */
export function campaignSnapshot(r: CampaignReport) {
  return {
    campaign: r.plan.campaign_id,
    total_minutes: r.plan.total_minutes,
    chapters: r.plan.chapters.map((c, k) => ({ act: c.act, budget: c.budget, beats: c.beat_ids, estimate: r.build.chapters[k]!.export.playtime.minutes, digest: r.digests[k] })),
    threads: r.plan.threads.map((t) => ({ kind: t.kind, id: t.id, stages: t.stages.map((s) => [s.chapter + 1, s.beat, s.flag ?? null]) })),
    regen: { chapter: r.regen.chapter + 1, changed: r.regen.changed.map((j) => j + 1), digests: r.regen.digests },
    invariants: r.invariants.map((i) => `${i.ok ? "ok" : "FAIL"} ${i.name}`),
  };
}
