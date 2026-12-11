// Usage: npm run import -- <packs/<id>/studio dir> [--out <beat-sheet.json>]
import { readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";
import { importStudioSources } from "../import/studio-sources";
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
if (!dir) throw new Error("usage: import <studio source dir> [--out file]");
const { sheet, warnings } = importStudioSources(readTree(dir));
for (const w of warnings) console.warn(`import: ${w}`);
const text = `${JSON.stringify(sheet, null, 2)}\n`;
const out = arg("out");
if (out) writeFileSync(out, text);
else process.stdout.write(text);
console.warn(`beats=${sheet.beats.length} npcs=${sheet.npcs.length} companions=${sheet.companions.length} adult=${sheet.beats.reduce((a, b) => a + b.nsfw.length, 0)}`);
