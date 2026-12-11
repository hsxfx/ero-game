// Usage: npm run import -- <packs/<id>/studio dir> [--out <beat-sheet.json>]
import { fail, L, say } from "./out";
import { existsSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";
import { chainSourceFromFiles } from "../chain/chain";
import { importStudioSources, studioContinues } from "../import/studio-sources";
import { arg } from "./fs-pack";

function readTree(root: string, dir = root, out: Record<string, string> = {}): Record<string, string> {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) readTree(root, p, out);
    else if (name.endsWith(".json")) out[relative(root, p).split("\\").join("/")] = readFileSync(p, "utf8");
  }
  return out;
}

const dir = process.argv.slice(2).find((a) => !a.startsWith("--"));
if (!dir) fail(new Error("usage: import <studio source dir> [--out file]"), 2);
const files = readTree(dir);
const cont = studioContinues(files);
const parentDir = cont?.runtime_dir ? join(dir, cont.runtime_dir) : undefined;
const parent = parentDir && existsSync(join(parentDir, "manifest.json")) ? chainSourceFromFiles(readTree(parentDir)) : undefined;
let imported: ReturnType<typeof importStudioSources>;
try { imported = importStudioSources(files, { parent }); } catch (e) { fail(e); }
const { sheet, warnings } = imported;
for (const w of warnings) say.warn(`import: ${w}`);
const text = `${JSON.stringify(sheet, null, 2)}\n`;
const out = arg("out");
if (out) writeFileSync(out, text);
else process.stdout.write(text);
const adult = sheet.beats.reduce((a, b) => a + b.nsfw.length, 0);
console.warn(L(
  `${sheet.meta.continues?.from_pack ? `续接 ${sheet.meta.continues.from_pack} ` : ""}节拍 ${sheet.beats.length}、NPC ${sheet.npcs.length}、同伴 ${sheet.companions.length}、成人节拍 ${adult}`,
  `${sheet.meta.continues?.from_pack ? `continues=${sheet.meta.continues.from_pack} ` : ""}beats=${sheet.beats.length} npcs=${sheet.npcs.length} companions=${sheet.companions.length} adult=${adult}`,
));
