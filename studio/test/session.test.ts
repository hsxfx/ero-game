import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { describe, expect, it } from "vitest";
import { exportZip, generate, importFiles, intimateRows, moveBeat, newSession, analyze, updateBeat, unzipText } from "../src/ui/session";

const fixture = readFileSync(new URL("../evals/fixtures/ch1-elven-border-tavern/outline.md", import.meta.url), "utf8");

function tree(root: string, dir = root, out: Record<string, string> = {}) {
  for (const n of readdirSync(dir)) {
    const p = join(dir, n);
    if (statSync(p).isDirectory()) tree(root, p, out);
    else if (n.endsWith(".json")) out[relative(root, p)] = readFileSync(p, "utf8");
  }
  return out;
}

describe("studio session", () => {
  it("analyzes, edits, generates and round-trips through the exported zip", async () => {
    const s = newSession("ui-test");
    s.candidates = 1;
    const sheet = analyze(s, fixture);
    const first = sheet.beats[0]!;
    updateBeat(s, first.id, { title: "Edited arrival" });
    moveBeat(s, sheet.beats[2]!.id, -1);
    const exp = await generate(s);
    expect(s.stale).toBe(false);
    expect(exp.report.errors).toEqual([]);
    expect(intimateRows(exp.runtime).every((r) => r.ok)).toBe(true);

    const { bytes } = exportZip(s);
    const reopened = newSession();
    expect(importFiles(reopened, unzipText(bytes)).kind).toBe("studio_pack");
    expect(reopened.sheet!.beats[0]!.title).toBe("Edited arrival");
    expect(reopened.existingArt?.slots.length).toBeGreaterThan(0);
  });

  it("screens non-consensual tags out of an imported beat sheet", () => {
    const s = newSession();
    const sheet = { beats: [{ id: "b1", nsfw: [{ tags: ["captive", "bath"], with: ["x"] }] }] };
    importFiles(s, { "sheet.json": JSON.stringify(sheet) });
    expect(s.sheet!.beats[0]!.nsfw[0]!.tags).toEqual(["bath"]);
    expect(s.sheet!.warnings.some((w) => w.includes("captive"))).toBe(true);
  });

  it("imports a hand-authored packs/<id>/studio source tree and builds a valid pack from it", async () => {
    const files = tree(new URL("../../packs/ch01_elven_border_tavern/studio", import.meta.url).pathname);
    const s = newSession("ch01");
    s.candidates = 1;
    expect(importFiles(s, files).kind).toBe("studio_sources");
    expect(s.sheet!.meta.pack_id).toBe("ch01_elven_border_tavern");
    expect(s.sheet!.beats.length).toBeGreaterThanOrEqual(10);
    expect(s.sheet!.beats.some((b) => b.nsfw.length > 0)).toBe(true);
    expect(s.sheet!.beats.some((b) => b.branches.length > 0)).toBe(true);
    const exp = await generate(s);
    expect(exp.report.errors).toEqual([]);
  });
});
