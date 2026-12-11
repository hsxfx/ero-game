// Usage: npm run pack -- --outline <file> [--config <json>] [--seed <s>] [--out <dir>] [--zip <file>] [--sheet <file>]
import { readFileSync, writeFileSync } from "node:fs";
import { analyzeOutline, normalizeSheet } from "../analyzer/outline";
import { packToFiles, zipFiles } from "../export/pack-files";
import { runPipeline } from "../pipeline/run";
import { arg, readExistingArt, writeFiles } from "./fs-pack";

async function main() {
  const outline = arg("outline");
  const sheetPath = arg("sheet");
  if (!outline && !sheetPath) throw new Error("--outline <file> or --sheet <beat-sheet.json> required");
  const config = arg("config") ? JSON.parse(readFileSync(arg("config")!, "utf8")) : {};
  const seed = arg("seed") ?? String(config.seed ?? "1");
  const sheet = sheetPath ? normalizeSheet(JSON.parse(readFileSync(sheetPath, "utf8"))) : analyzeOutline(readFileSync(outline!, "utf8"));
  const result = await runPipeline(sheet, { seed, candidates: config.candidates ?? 3 });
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
  const counts = (["characters", "nodes", "encounters", "items"] as const).map((k) => `${k}=${exp.runtime[k].length}`).join(" ");
  console.log(`pack ${exp.runtime.manifest.id} seed=${seed} ${counts}${out ? ` → ${out}` : ""}`);
  if (!result.issues.ok || !exp.report.ok) process.exit(1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
