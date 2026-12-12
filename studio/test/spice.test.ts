import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { pickSpiceKinds } from "../src/analyzer/spice";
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
    const sheet = analyzeOutline("# T\n## [intro] A\n@loc(Dock:dock) @npc(Mira:mira, age=30)\n@spice(露出+xyzzy; with=Mira)\n");
    expect(sheet.warnings.join("\n")).toMatch(/unknown module "xyzzy"/);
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
      expect(entry.text).not.toMatch(/^〔附加/);
      expect(entry.text.length).toBeGreaterThan(6);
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

  it("parses fondle/oral/mark/clothes aliases", () => {
    const sheet = analyzeOutline("# T\n## [hook] A\n@loc(Dock:dock) @npc(Mira:mira, age=30)\n@spice(爱抚+口; with=Mira)\n");
    expect(sheet.beats[0]!.nsfw[0]!.module!.kinds).toEqual(["fondle", "oral"]);
  });

  it("auto-attaches varied spice to talk beats that name a woman and have no adult beat", () => {
    const sheet = analyzeOutline(`# T
## [intro] Dock
@loc(Dock:dock) @companion(葳恩:wren, age=23)
## [hook] Cabin
@loc(Cabin:cabin, interior) @npc(Mira:mira, age=30)
@check(insight easy)
## [side] Hold talk
@loc(Hold:hold, interior) @npc(Mira)
@check(persuasion medium)
## [climax] Fight
@loc(Hold:hold, dungeon) @fight(easy: thug)
`);
    const spice = sheet.beats.flatMap((b) => b.nsfw.filter((n) => n.module));
    expect(spice.length).toBeGreaterThanOrEqual(2);
    const firsts = spice.map((n) => n.module!.kinds[0]);
    expect(new Set(firsts).size).toBe(firsts.length);
    expect(spice.every((n) => n.module!.carries.length === 0)).toBe(true);
  });

  it("rotates unused kinds instead of repeating one pattern", () => {
    const used = new Set<string>();
    const a = pickSpiceKinds(used, { observers: 0, hasCheck: true });
    for (const k of a) used.add(k);
    const b = pickSpiceKinds(used, { observers: 1, hasCheck: false });
    expect(a[0]).not.toBe(b[0]);
  });
});
