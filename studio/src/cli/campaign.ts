// Usage: npm run campaign -- --outline <file> [--playtime 3h] [--chapter-min 30m] [--chapters N] [--seed s] [--out dir]
//                          [--llm stub|env|<recording.json>] [--zip]
//   splits one long outline into chained chapter packs: <out>/<pack_id>/ per chapter plus <out>/campaign.json
// Usage: npm run campaign -- --out <dir> --regen <chapter> [--regen-seed s] [--llm …]
//   rebuilds one chapter with a new seed; earlier chapters stay as they are on disk, later ones are re-chained
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { buildChapter, chainCheck, chapterSeed, regenerateChapter, type CampaignBuildOptions, type ChapterBuild, type ChapterRef } from "../campaign/build";
import { planCampaign, type CampaignPlan } from "../campaign/plan";
import { priorFromRuntime } from "../chain/prior";
import { MIN_CHAPTER_MINUTES, parseMinutes } from "../core/playtime";
import { zipFiles } from "../export/pack-files";
import { zhDiff } from "../i18n/messages";
import { clientFromEnv } from "../llm/openai";
import { RecordedClient } from "../llm/recorded";
import { createLlmGenerators } from "../llm/registry";
import { StubLlmClient, STUB_LLM_KINDS } from "../llm/stub";
import type { LlmClient } from "../llm/types";
import { arg, readRuntimeDir, writeFiles } from "./fs-pack";
import { fail, L, say } from "./out";

const PLAN_FILE = "campaign.json";

/** campaign.json: the plan (with chapter sheets, so a regeneration needs no outline) and what was built. */
interface SavedCampaign {
  plan: CampaignPlan;
  built: { index: number; pack_id: string; seed: string; digest: string; minutes: number }[];
}

function minutes(flag: string, v: string | undefined): number | undefined {
  if (v === undefined) return undefined;
  const m = parseMinutes(v);
  if (!m) throw new Error(`--${flag} ${v}: expected minutes such as 30, 45m, 2h, 1小时`);
  return m;
}

function generators(): Pick<CampaignBuildOptions, "generators"> {
  const llm = arg("llm");
  let client: LlmClient | undefined;
  if (llm === "stub") return { generators: createLlmGenerators(new StubLlmClient(), STUB_LLM_KINDS) };
  if (llm === "env") {
    client = clientFromEnv(process.env);
    if (!client) throw new Error("--llm env needs STUDIO_LLM_API_KEY (endpoint and model default to xAI; override with STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL)");
  } else if (llm) client = new RecordedClient(JSON.parse(readFileSync(llm, "utf8")), { mode: "replay" });
  return client ? { generators: createLlmGenerators(client) } : {};
}

function report(plan: CampaignPlan, chapters: (ChapterBuild | undefined)[], saved: SavedCampaign["built"]): boolean {
  let ok = true;
  for (const w of plan.warnings) say.warn(`campaign: ${w}`);
  for (const c of plan.chapters) {
    const b = chapters[c.index];
    const s = saved[c.index]!;
    const head = L(`第${c.index + 1}章「${c.title}」 第${c.act}幕 预算 ${c.budget} 分钟`, `chapter ${c.index + 1} "${c.title}" act ${c.act} budget ${c.budget} min`);
    if (!b) { say.log(`${head} ${L(`沿用（预计 ${s.minutes} 分钟）`, `kept (estimate ${s.minutes} min)`)}`); continue; }
    const e = b.export;
    const good = b.result.issues.ok && e.report.ok && e.playtime.minutes >= c.budget;
    ok &&= good;
    say.log(`${head} ${L(`预计 ${e.playtime.minutes} 分钟 种子=${b.seed} ${good ? "通过" : "不通过"}`, `estimate ${e.playtime.minutes} min seed=${b.seed} ${good ? "ok" : "FAIL"}`)}`);
    for (const x of b.result.issues.errors) say.error(`error studio ${x.code} ${x.path}: ${x.message}`);
    for (const x of e.report.errors) say.error(`error runtime ${x}`);
    for (const x of e.style) say.warn(`warning ${x}`);
    for (const x of e.balance.filter((f) => f.fails.length)) say.error(L(`战斗平衡 ${x.encounter} ${zhDiff(x.difficulty)} 不合格`, `balance ${x.encounter} ${x.difficulty} FAIL`));
    if (e.playtime.minutes < c.budget) say.error(L(`第${c.index + 1}章预计 ${e.playtime.minutes} 分钟，低于预算 ${c.budget} 分钟`, `chapter ${c.index + 1}: estimate ${e.playtime.minutes} min is below its ${c.budget} min budget`));
  }
  for (const t of plan.threads) console.log(L(`线索 ${t.label}：`, `thread ${t.label}: `) + t.stages.map((s) => `${s.chapter + 1}/${s.beat}${s.flag ? `→${s.flag}` : ""}`).join("  "));
  return ok;
}

async function main() {
  const out = arg("out");
  const regen = arg("regen");
  const opts: CampaignBuildOptions = { seed: arg("seed") ?? "1", candidates: Number(arg("candidates") ?? 3), ...generators() };
  if (regen !== undefined) {
    if (!out || !existsSync(join(out, PLAN_FILE))) throw new Error(`--regen needs --out <dir> with a ${PLAN_FILE} from an earlier run`);
    const saved = JSON.parse(readFileSync(join(out, PLAN_FILE), "utf8")) as SavedCampaign;
    const k = Number(regen) - 1;
    if (!Number.isInteger(k) || !saved.plan.chapters[k]) throw new Error(`--regen ${regen}: the campaign has chapters 1-${saved.plan.chapters.length}`);
    const disk: ChapterRef[] = saved.built.map((b) => ({ index: b.index, seed: b.seed, digest: b.digest, export: { runtime: readRuntimeDir(join(out, b.pack_id)).pack } }));
    const seed = arg("regen-seed") ?? `${saved.built[k]!.seed}~`;
    const r = await regenerateChapter(saved.plan, { chapters: disk, chain: chainCheck(saved.plan, disk) }, k, seed, { ...opts, seeds: saved.built.map((b) => b.seed) });
    const fresh = r.chapters.map((c) => ("result" in c ? (c as ChapterBuild) : undefined));
    for (const c of fresh) if (c) writeFiles(join(out, c.export.runtime.manifest.id), c.export.files);
    const built = r.chapters.map((c, j) => (fresh[j] ? { index: j, pack_id: c.export.runtime.manifest.id, seed: c.seed, digest: c.digest, minutes: fresh[j]!.export.playtime.minutes } : saved.built[j]!));
    writeFileSync(join(out, PLAN_FILE), `${JSON.stringify({ plan: saved.plan, built }, null, 2)}\n`);
    const ok = report(saved.plan, fresh, built);
    console.log(L(`重新生成第${k + 1}章（种子=${seed}）；内容有变化的章节：${r.changed.map((j) => j + 1).join("、") || "无"}`, `regenerated chapter ${k + 1} (seed=${seed}); chapters that changed: ${r.changed.map((j) => j + 1).join(", ") || "none"}`));
    for (const e of r.chain.errors) say.error(`chain: ${e}`);
    console.log(L(`章节衔接${r.chain.ok ? "通过" : "不通过"}`, `chain ${r.chain.ok ? "ok" : "FAIL"}`));
    if (!ok || !r.chain.ok) process.exit(1);
    return;
  }

  const outline = arg("outline");
  if (!outline) throw new Error("--outline <file> required (or --out <dir> --regen <chapter>)");
  const src = readFileSync(outline, "utf8");
  const chapterMin = minutes("chapter-min", arg("chapter-min")) ?? MIN_CHAPTER_MINUTES;
  const total = minutes("playtime", arg("playtime"));
  const plan = planCampaign(src, { chapterMin, ...(total ? { total } : {}), ...(arg("chapters") ? { chapters: Number(arg("chapters")) } : {}) });
  const dir = out ?? join("out", plan.campaign_id);
  const chapters: ChapterBuild[] = [];
  for (let k = 0; k < plan.chapters.length; k++) {
    console.warn(L(`生成第${k + 1}/${plan.chapters.length}章…`, `building chapter ${k + 1}/${plan.chapters.length}…`));
    chapters.push(await buildChapter(plan, k, chapters[k - 1], chapters.map((c) => priorFromRuntime(c.export.runtime)), chapterSeed(opts, k), opts));
  }
  for (const c of chapters) writeFiles(join(dir, c.export.runtime.manifest.id), c.export.files);
  const built = chapters.map((c) => ({ index: c.index, pack_id: c.export.runtime.manifest.id, seed: c.seed, digest: c.digest, minutes: c.export.playtime.minutes }));
  writeFileSync(join(dir, PLAN_FILE), `${JSON.stringify({ plan, built }, null, 2)}\n`);
  if (process.argv.includes("--zip")) {
    const all: Record<string, string> = {};
    for (const c of chapters) for (const [p, t] of Object.entries(c.export.files)) all[`${c.export.runtime.manifest.id}/${p}`] = t;
    all[PLAN_FILE] = readFileSync(join(dir, PLAN_FILE), "utf8");
    writeFileSync(`${dir}.zip`, zipFiles(all, plan.campaign_id));
  }
  const ok = report(plan, chapters, built);
  const chain = chainCheck(plan, chapters);
  for (const e of chain.errors) say.error(`chain: ${e}`);
  console.log(L(`战役 ${plan.campaign_id}：${plan.chapters.length} 章，共 ${plan.total_minutes} 分钟；章节衔接${chain.ok ? "通过" : "不通过"} → ${dir}`, `campaign ${plan.campaign_id}: ${plan.chapters.length} chapters, ${plan.total_minutes} min; chain ${chain.ok ? "ok" : "FAIL"} → ${dir}`));
  if (!ok || !chain.ok) process.exit(1);
}

main().catch((e) => fail(e));
