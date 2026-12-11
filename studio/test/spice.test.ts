import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { packToFiles } from "../src/export/pack-files";
import { validatePack } from "../src/ir/validate";
import { runPipeline } from "../src/pipeline/run";

const outline = readFileSync(new URL("../evals/fixtures/spice-modules/outline.md", import.meta.url), "utf8");

describe("@spice intimate modules (docs/intimate-modules.md)", () => {
  it("parses kinds, zh aliases, observers and carried flags", () => {
    const sheet = analyzeOutline(outline);
    const [ford, dinner] = sheet.beats;
    expect(ford!.nsfw[0]).toMatchObject({ with: ["wren"], mechanic: "check", module: { kinds: ["discreet", "quest_tease"], observers: [], carries: ["spotted_lookouts"] } });
    expect(dinner!.nsfw[0]!.module).toEqual({ kinds: ["mid_task", "observed"], observers: ["vessa"], carries: ["knows_ship_hold"] });
    expect(ford!.flags).toContain("spotted_lookouts");
  });

  it("warns on exhibition without observers and on unknown kinds", () => {
    const sheet = analyzeOutline("# T\n## [intro] A\n@loc(Dock:dock) @npc(Mira:mira, age=30)\n@spice(露出+groping; with=Mira)\n");
    expect(sheet.warnings.join("\n")).toMatch(/unknown module "groping"/);
    expect(sheet.warnings.join("\n")).toMatch(/exhibition\) needs observers/);
  });

  it("adds a badged side choice beside the main beat; every route sets the carried flag and returns to the hub", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "spice-test", candidates: 1 });
    const { runtime, report } = packToFiles(res.pack);
    expect(report.errors).toEqual([]);
    const intimate = runtime.nodes.filter((n) => n.type === "intimate");
    expect(intimate).toHaveLength(2);
    for (const n of intimate) {
      expect(n.tags).toContain("mod_side");
      expect(n.choices!.map((c) => c.role).sort()).toEqual(["accept", "alternate", "refuse"]);
      const hub = runtime.nodes.find((h) => h.choices?.some((c) => c.next === n.id || c.next?.endsWith(`:${n.id}`)));
      expect(hub).toBeDefined();
      const entry = hub!.choices!.find((c) => c.next === n.id || c.next?.endsWith(`:${n.id}`))!;
      expect(entry.text).toMatch(/^〔附加·/);
      expect(hub!.choices!.length).toBeGreaterThan(1);
      for (const c of n.choices!) {
        const flagSet = (fx: { kind?: string; flag?: string }[] | undefined) => (fx ?? []).some((e) => e.kind === "flag");
        expect(flagSet(c.effects) || (flagSet(c.on_success?.effects) && flagSet(c.on_failure?.effects))).toBe(true);
      }
    }
  });

  it("validate rejects a module route that drops the carried flag", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "spice-test", candidates: 1 });
    const pack = structuredClone(res.pack);
    const nb = pack.tables.nsfw_beats.find((n) => n.module?.carries.length)!;
    nb.refusal.effects = nb.refusal.effects.filter((e) => e.op !== "flag");
    expect(validatePack(pack).errors.some((i) => i.code === "module_carries")).toBe(true);
  });
});
