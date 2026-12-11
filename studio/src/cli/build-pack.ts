// Usage: npm run pack -- --outline <file> [--config <json>] [--seed <s>] [--out <dir>] [--zip <file>] [--sheet <file>]
//                       [--llm env|<recording.json>] [--analyzer llm] [--record <recording.json>]
//   --llm env             model from STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL / STUDIO_LLM_API_KEY
//   --llm <file>          replay a recording offline (see `npm run llm`)
//   --analyzer llm        analyze a prose outline with the model instead of the @tag parser
//   --record <file>       with --llm env: save every reply so the build can be replayed
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { analyzeWithLlm } from "../analyzer/llm";
import { analyzeOutline, normalizeSheet } from "../analyzer/outline";
import { clientFromEnv } from "../llm/openai";
import { emptyFixture, RecordedClient } from "../llm/recorded";
import { createLlmGenerators } from "../llm/registry";
import type { LlmClient } from "../llm/types";
import { packToFiles, zipFiles } from "../export/pack-files";
import { runPipeline } from "../pipeline/run";
import { arg, readExistingArt, writeFiles } from "./fs-pack";

async function main() {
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
    if (!live) throw new Error("--llm env needs STUDIO_LLM_BASE_URL and STUDIO_LLM_MODEL (STUDIO_LLM_API_KEY if the server requires it)");
    client = recordPath ? (recorder = new RecordedClient(existsSync(recordPath) ? JSON.parse(readFileSync(recordPath, "utf8")) : emptyFixture(live.id), { mode: "record", inner: live })) : live;
  } else if (llm) {
    recorder = new RecordedClient(JSON.parse(readFileSync(llm, "utf8")), { mode: "replay" });
    client = recorder;
  }
  const sheet = sheetPath
    ? normalizeSheet(JSON.parse(readFileSync(sheetPath, "utf8")))
    : client && arg("analyzer") === "llm"
      ? await analyzeWithLlm(readFileSync(outline!, "utf8"), client, { seed: Number.parseInt(seed, 36) || 1 })
      : analyzeOutline(readFileSync(outline!, "utf8"));
  const result = await runPipeline(sheet, {
    seed, candidates: config.candidates ?? 3,
    ...(client ? { generators: createLlmGenerators(client), candidatesByKind: config.llm?.candidates_by_kind ?? { scene: 3, nsfw_beat: 3, art_slot: 1, encounter: 1, creature: 1 } } : {}),
    onSlot: (t) => { if (client) console.warn(`slot ${t.key}: ${t.fallback ? "fallback to stub" : `candidate ${t.chosen}`} (${t.candidates.filter((c) => !c.valid).length} rejected)`); },
  });
  if (recorder && recordPath && llm === "env") writeFileSync(recordPath, `${JSON.stringify(recorder.fixture, null, 2)}\n`);
  if (recorder && llm !== "env" && (recorder.misses.length || recorder.drift.length)) console.warn(`recording: ${recorder.misses.length} missing, ${recorder.drift.length} drifted prompts`);
  const out = arg("out");
  const exp = packToFiles(result.pack, { existingArt: out ? readExistingArt(out) : undefined, beatSheet: sheet });
  if (out) writeFiles(out, exp.files);
  const zip = arg("zip");
  if (zip) writeFileSync(zip, zipFiles(exp.files, result.pack.manifest.pack_id));
  for (const w of sheet.warnings) console.warn(`analyzer: ${w}`);
  for (const e of result.issues.errors) console.error(`error studio ${e.code} ${e.path}: ${e.message}`);
  for (const w of result.issues.warnings) console.warn(`warning studio ${w.code} ${w.path}: ${w.message}`);
  for (const n of exp.notes) console.warn(`compile: ${n}`);
  for (const e of exp.report.errors) console.error(`error runtime ${e}`);
  for (const w of exp.report.warnings) console.warn(`warning runtime ${w}`);
  for (const w of exp.style) console.warn(`warning ${w}`);
  const counts = (["characters", "nodes", "encounters", "items"] as const).map((k) => `${k}=${exp.runtime[k].length}`).join(" ");
  console.log(`pack ${exp.runtime.manifest.id} seed=${seed} ${counts}${out ? ` → ${out}` : ""}`);
  if (!result.issues.ok || !exp.report.ok) process.exit(1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
