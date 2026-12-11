// Usage: npm run pack -- --outline <file> [--config <json>] [--seed <s>] [--out <dir>] [--zip <file>] [--sheet <file>]
//                       [--llm env|<recording.json>] [--analyzer llm] [--record <recording.json>]
//   --llm env             model from STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL / STUDIO_LLM_API_KEY
//   --llm <file>          replay a recording offline (see `npm run llm`)
//   --analyzer llm        analyze a prose outline with the model instead of the @tag parser
//   --record <file>       with --llm env: save every reply so the build can be replayed
//   --keep <pack dir>     keep hand edits from that pack's _studio/model.json (default: the --out pack, if it has one)
//   --fresh               ignore any previous model; regenerate everything
//   --after <pack dir>    (repeatable) a chapter built just before this one; its lines, openers and beat shapes are
//                         avoided and checked like the `continues:` chain's
//   --playtime <30|45m|1h|off>  target playtime; Studio adds checks and side quests until the estimate reaches it
//                         (default: the outline's `playtime:`/`时长:` front matter, else 30 minutes)
// Usage: npm run pack -- --model <pack dir> [--out <dir>] [--zip <file>]
//   recompile a pack from its edited _studio/model.json without regenerating anything
import { zhDiff } from "../i18n/messages";
import { fail, L, say } from "./out";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { analyzeWithLlm } from "../analyzer/llm";
import { analyzeOutline, normalizeSheet } from "../analyzer/outline";
import { clientFromEnv } from "../llm/openai";
import { emptyFixture, RecordedClient } from "../llm/recorded";
import { createLlmGenerators } from "../llm/registry";
import type { LlmClient } from "../llm/types";
import { packToFiles, zipFiles } from "../export/pack-files";
import { MIN_CHAPTER_MINUTES, parseMinutes } from "../core/playtime";
import { runPipeline } from "../pipeline/run";
import { STUDIO_DIR } from "../export/pack-files";
import { validatePack } from "../ir/validate";
import { applyChain, resolveChain } from "../chain/chain";
import { arg, argAll, readChainSource, readExistingArt, readPriorChain, readStudioModel, writeFiles } from "./fs-pack";

/** `packs/x`, `packs/x/_studio` or `packs/x/_studio/model.json` → `packs/x`. */
const packDir = (p: string) => (p.endsWith(".json") ? dirname(dirname(p)) : p.replace(/[/\\]_studio[/\\]?$/, ""));

function compileModel(dir: string) {
  const pack = readStudioModel(dir);
  if (!pack) throw new Error(`${join(dir, STUDIO_DIR, "model.json")} not found`);
  const sheetFile = join(dir, STUDIO_DIR, "beat_sheet.json");
  const out = arg("out") ?? dir;
  const exp = packToFiles(pack, { existingArt: readExistingArt(out), ...(existsSync(sheetFile) ? { beatSheet: JSON.parse(readFileSync(sheetFile, "utf8")) } : {}) });
  writeFiles(out, exp.files);
  const zip = arg("zip");
  if (zip) writeFileSync(zip, zipFiles(exp.files, pack.manifest.pack_id));
  const issues = validatePack(pack);
  for (const e of issues.errors) say.error(`error studio ${e.code} ${e.path}: ${e.message}`);
  for (const e of exp.report.errors) say.error(`error runtime ${e}`);
  for (const w of exp.report.warnings) say.warn(`warning runtime ${w}`);
  for (const w of exp.style) say.warn(`warning ${w}`);
  for (const b of exp.balance) console.log(balanceLine(b));
  console.log(L(`内容包 ${exp.runtime.manifest.id} 已从 ${join(dir, STUDIO_DIR, "model.json")} 编译 → ${out}`, `pack ${exp.runtime.manifest.id} compiled from ${join(dir, STUDIO_DIR, "model.json")} → ${out}`));
  if (!issues.ok || !exp.report.ok) process.exit(1);
}

const balanceLine = (b: ReturnType<typeof packToFiles>["balance"][number]) => L(
  `战斗平衡 ${b.encounter} ${zhDiff(b.difficulty)} 胜率=${(b.winRate * 100).toFixed(1)}% 主角倒地=${(b.pcDownRate * 100).toFixed(1)}% 回合=${b.avgRounds.toFixed(1)}${b.fails.length ? " 不合格" : ""}`,
  `balance ${b.encounter} ${b.difficulty} win=${(b.winRate * 100).toFixed(1)}% pc_down=${(b.pcDownRate * 100).toFixed(1)}% rounds=${b.avgRounds.toFixed(1)}${b.fails.length ? " FAIL" : ""}`,
);

async function main() {
  const modelArg = arg("model");
  if (modelArg) return compileModel(packDir(modelArg));
  const outline = arg("outline");
  const sheetPath = arg("sheet");
  if (!outline && !sheetPath) throw new Error("--outline <file> or --sheet <beat-sheet.json> required");
  const config = arg("config") ? JSON.parse(readFileSync(arg("config")!, "utf8")) : {};
  const seed = arg("seed") ?? String(config.seed ?? "1");
  const llm = arg("llm");
  const recordPath = arg("record");
  let client: LlmClient | undefined;
  let recorder: RecordedClient | undefined;
  if (llm === "env") {
    const live = clientFromEnv(process.env);
    if (!live) throw new Error("--llm env needs STUDIO_LLM_API_KEY (endpoint and model default to xAI; override with STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL)");
    client = recordPath ? (recorder = new RecordedClient(existsSync(recordPath) ? JSON.parse(readFileSync(recordPath, "utf8")) : emptyFixture(live.id), { mode: "record", inner: live })) : live;
  } else if (llm) {
    recorder = new RecordedClient(JSON.parse(readFileSync(llm, "utf8")), { mode: "replay" });
    client = recorder;
  }
  let sheet = sheetPath
    ? normalizeSheet(JSON.parse(readFileSync(sheetPath, "utf8")))
    : client && arg("analyzer") === "llm"
      ? await analyzeWithLlm(readFileSync(outline!, "utf8"), client, { seed: Number.parseInt(seed, 36) || 1 })
      : analyzeOutline(readFileSync(outline!, "utf8"));
  const cont = sheet.meta.continues;
  // Earlier chapters this one must not echo: the `continues` chain, then any `--after <pack dir>` built just before it.
  const prior = [
    ...(cont?.source ? readPriorChain(resolve(dirname(sheetPath ?? outline!), cont.source)) : []),
    ...argAll("after").flatMap((d) => readPriorChain(resolve(d))),
  ].filter((p, i, all) => all.findIndex((q) => q.pack_id === p.pack_id) === i);
  if (cont?.source && !cont.from_pack) {
    const parent = readChainSource(resolve(dirname(sheetPath ?? outline!), cont.source));
    if (parent && outline && !sheetPath && arg("analyzer") !== "llm") sheet = analyzeOutline(readFileSync(outline, "utf8"), { chain: parent });
    else if (parent) {
      const { info, warnings } = resolveChain(parent, { characters: cont.characters, flags: cont.flags.map((f) => f.id), party: cont.party }, cont.source);
      sheet.warnings = sheet.warnings.filter((w) => !w.startsWith("continues:")).concat(warnings);
      applyChain(sheet, info);
    }
  }
  // Requested playtime: --playtime beats the outline's front matter; with neither, the locked 30-minute floor applies.
  const pt = arg("playtime") ?? arg("minutes");
  if (pt !== undefined) {
    const m = /^(0|off|none|关)$/i.test(pt) ? 0 : parseMinutes(pt);
    if (m === undefined) throw new Error(`--playtime ${pt}: expected minutes such as 30, 45m, 1h, 1小时, or off`);
    if (m) sheet.meta.playtime_minutes = m;
    else delete sheet.meta.playtime_minutes;
  } else sheet.meta.playtime_minutes ??= MIN_CHAPTER_MINUTES;
  const out = arg("out");
  const keepDir = process.argv.includes("--fresh") ? undefined : arg("keep") ? packDir(arg("keep")!) : out;
  const keep = keepDir ? readStudioModel(keepDir) : undefined;
  const result = await runPipeline(sheet, {
    seed, candidates: config.candidates ?? 3, prior,
    ...(keep ? { keep } : {}),
    ...(client ? { generators: createLlmGenerators(client), candidatesByKind: config.llm?.candidates_by_kind ?? { scene: 3, nsfw_beat: 3, art_slot: 1, encounter: 1, creature: 1 } } : {}),
    onSlot: (t) => { if (client) console.warn(L(`槽位 ${t.key}：${t.fallback ? "退回离线模板" : `采用候选 ${t.chosen}`}（${t.candidates.filter((c) => !c.valid).length} 个未通过）`, `slot ${t.key}: ${t.fallback ? "fallback to stub" : `candidate ${t.chosen}`} (${t.candidates.filter((c) => !c.valid).length} rejected)`)); },
  });
  if (recorder && recordPath && llm === "env") writeFileSync(recordPath, `${JSON.stringify(recorder.fixture, null, 2)}\n`);
  if (recorder && llm !== "env" && (recorder.misses.length || recorder.drift.length)) console.warn(L(`录制文件：缺少 ${recorder.misses.length} 条，提示词变化 ${recorder.drift.length} 条`, `recording: ${recorder.misses.length} missing, ${recorder.drift.length} drifted prompts`));
  if (result.edits.kept.length) console.warn(L(`保留了 ${keepDir} 里 ${result.edits.kept.length} 条手改记录：${result.edits.kept.join(", ")}`, `kept ${result.edits.kept.length} hand-edited record(s) from ${keepDir}: ${result.edits.kept.join(", ")}`));
  for (const d of result.edits.dropped) console.warn(L(`警告 手改的 ${d} 已丢弃：节拍表里已经没有生成它的内容`, `warning: hand-edited ${d} dropped: nothing in the beat sheet generates it any more`));
  const exp = packToFiles(result.pack, { existingArt: out ? readExistingArt(out) : undefined, beatSheet: sheet, trace: result.trace, prior });
  if (out) writeFiles(out, exp.files);
  const zip = arg("zip");
  if (zip) writeFileSync(zip, zipFiles(exp.files, result.pack.manifest.pack_id));
  for (const w of sheet.warnings) say.warn(`analyzer: ${w}`);
  for (const e of result.issues.errors) say.error(`error studio ${e.code} ${e.path}: ${e.message}`);
  for (const w of result.issues.warnings) say.warn(`warning studio ${w.code} ${w.path}: ${w.message}`);
  for (const n of exp.notes) say.warn(`compile: ${n}`);
  for (const e of exp.report.errors) say.error(`error runtime ${e}`);
  for (const w of exp.report.warnings) say.warn(`warning runtime ${w}`);
  for (const w of exp.style) say.warn(`warning ${w}`);
  for (const b of exp.balance) console.log(balanceLine(b));
  if (result.scale?.added.length) console.warn(L(`游玩时长：大纲 ${result.scale.before} 分钟 → ${result.scale.after} 分钟；补充了 ${result.scale.added.join("、")}`, `playtime: outline ${result.scale.before} min → ${result.scale.after} min; added ${result.scale.added.join(", ")}`));
  const pp = exp.playtime;
  console.log(L(`游玩时长 预计 ${pp.minutes} 分钟${pp.target ? `，目标 ${pp.target} 分钟` : ""}；场景 ${pp.parts.scenes}、检定 ${pp.parts.checks}、战斗 ${pp.parts.fights}、亲密 ${pp.parts.intimate}、分支 ${pp.parts.branches}`, `playtime estimate=${pp.minutes}min${pp.target ? ` target=${pp.target}min` : ""} scenes=${pp.parts.scenes} checks=${pp.parts.checks} fights=${pp.parts.fights} intimate=${pp.parts.intimate} branches=${pp.parts.branches}`));
  const counts = (["characters", "nodes", "encounters", "items"] as const).map((k) => `${k}=${exp.runtime[k].length}`).join(" ");
  const r = exp.runtime;
  console.log(L(`内容包 ${r.manifest.id} 种子=${seed} 角色 ${r.characters.length}、节点 ${r.nodes.length}、遭遇 ${r.encounters.length}、物品 ${r.items.length}${out ? ` → ${out}` : ""}`, `pack ${r.manifest.id} seed=${seed} ${counts}${out ? ` → ${out}` : ""}`));
  if (!result.issues.ok || !exp.report.ok) process.exit(1);
}

main().catch((e) => fail(e));
