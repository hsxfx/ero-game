// Usage: npm run validate -- <pack dir>
// Checks a pack folder against packs/schema/ plus the pack_validator.gd port; if the folder
// carries a Studio model (_studio/model.json), that is validated too.
import { validatePack } from "../ir/validate";
import { validateRuntimeFiles, validateRuntimePack } from "../runtime/validate";
import { readExistingArt, readRuntimeDir, readStudioModel } from "./fs-pack";

const dir = process.argv[2];
if (!dir) {
  console.error("usage: validate-pack <pack dir>");
  process.exit(2);
}
const { pack, docs } = readRuntimeDir(dir);
const schemaErrors = validateRuntimeFiles(docs);
const report = validateRuntimePack(pack, readExistingArt(dir));
for (const e of schemaErrors) console.error(`error schema ${e}`);
for (const e of report.errors) console.error(`error ${e}`);
for (const w of report.warnings) console.warn(`warning ${w}`);
let ok = schemaErrors.length === 0 && report.ok;
const model = readStudioModel(dir);
if (model) {
  const ir = validatePack(model);
  for (const e of ir.errors) console.error(`error studio ${e.code} ${e.path}: ${e.message}`);
  for (const w of ir.warnings) console.warn(`warning studio ${w.code} ${w.path}: ${w.message}`);
  ok = ok && ir.ok;
}
console.log(ok ? `OK ${pack.manifest.id} (${report.warnings.length} warnings)` : `FAILED (${schemaErrors.length + report.errors.length} errors)`);
process.exit(ok ? 0 : 1);
