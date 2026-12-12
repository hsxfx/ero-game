import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { packToFiles } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";
import { validateRuntimeFiles, validateRuntimePack } from "../src/runtime/validate";
import type { RuntimePack } from "../src/runtime/types";

async function build() {
  const outline = readFileSync(new URL("../evals/fixtures/ch1-elven-border-tavern/outline.md", import.meta.url), "utf8");
  const res = await runPipeline(analyzeOutline(outline), { seed: "test-compile", candidates: 1 });
  return packToFiles(res.pack);
}

describe("runtime compile", () => {
  it("exports a pack that passes packs/schema and the validator port", async () => {
    const exp = await build();
    expect(exp.report.errors).toEqual([]);
    const docs = Object.fromEntries(Object.entries(exp.files).filter(([p]) => p.endsWith(".json") && !p.startsWith("_studio/")).map(([p, t]) => [p, JSON.parse(t)]));
    expect(validateRuntimeFiles(docs)).toEqual([]);
  });

  it("emits wrap_node and wrap on the chapter-end node", async () => {
    const { runtime } = await build();
    const wrapNode = runtime.chapters[0]?.wrap_node;
    expect(wrapNode).toBeTruthy();
    const ends = runtime.nodes.filter((n) => n.type === "end");
    expect(ends.length).toBeGreaterThan(0);
    expect(ends.some((n) => n.id === wrapNode)).toBe(true);
    for (const n of ends) {
      expect(n.wrap?.recap).toBeTruthy();
      expect(n.wrap?.handoff).toBeTruthy();
      expect((n.wrap?.closed?.length ?? 0) + (n.wrap?.continuing?.length ?? 0)).toBeGreaterThan(0);
    }
  });

  it("rejects an end node that drops wrap", async () => {
    const { runtime } = await build();
    const broken: RuntimePack = structuredClone(runtime);
    const node = broken.nodes.find((n) => n.type === "end")!;
    delete node.wrap;
    expect(validateRuntimePack(broken).errors.some((e) => e.includes("wrap"))).toBe(true);
  });

  it("keeps accept / refuse-with-consequences / alternate on every intimate node", async () => {
    const { runtime } = await build();
    const intimate = runtime.nodes.filter((n) => n.type === "intimate");
    expect(intimate.length).toBeGreaterThan(0);
    for (const n of intimate) {
      expect(n.consent).toBe(true);
      const roles = (n.choices ?? []).map((c) => c.role);
      expect(roles).toContain("accept");
      expect(roles).toContain("alternate");
      const refuse = n.choices!.find((c) => c.role === "refuse")!;
      expect(refuse.effects?.some((e) => e.kind !== "journal")).toBe(true);
      expect(n.choices!.every((c) => !c.hidden_if_locked)).toBe(true);
    }
  });

  it("rejects an intimate node that drops the refuse option", async () => {
    const { runtime } = await build();
    const broken: RuntimePack = structuredClone(runtime);
    const node = broken.nodes.find((n) => n.type === "intimate")!;
    node.choices = node.choices!.filter((c) => c.role !== "refuse");
    expect(validateRuntimePack(broken).errors.some((e) => e.includes("refuse"))).toBe(true);
    expect(validateRuntimeFiles({ "nodes.json": { nodes: broken.nodes } }).length).toBeGreaterThan(0);
  });

  it("compiles boss phases, legendary actions and terrain into the runtime encounter", async () => {
    const outline = readFileSync(new URL("../evals/fixtures/ch1-elven-border-tavern/outline.md", import.meta.url), "utf8");
    const res = await runPipeline(analyzeOutline(outline), { seed: "test-compile", candidates: 1 });
    const enc = res.pack.tables.encounters[0]!;
    const boss = res.pack.tables.bestiary.find((c) => c.id === enc.enemies[0]!.creature_id)!;
    enc.terrain_features = [{ id: "brazier", kind: "fire", name: { zh: "翻倒的火盆" }, active: false, damage: "1d6", damage_type: "fire", save: "dex", dc: 12 }];
    enc.boss = {
      creature_id: boss.id,
      intro_bark: { zh: "来吧！" },
      phases: [{ id: "rage", at_hp_fraction: 0.5, bark: { zh: "你们惹火我了！" }, effects: [{ kind: "hazard", hazard: "brazier" }, { kind: "legendary", per_round: 1 }] }],
      legendary: { per_round: 0, actions: [{ id: "swipe", name: { zh: "横扫" }, cost: 1, attack: boss.attacks[0]!.id }] },
    };
    const exp = packToFiles(res.pack);
    expect(exp.report.errors).toEqual([]);
    const out = exp.runtime.encounters.find((e) => e.id === enc.id)!;
    expect(out.boss?.ref).toBe(boss.id);
    expect(out.boss?.phases?.[0]?.bark).toBe("你们惹火我了！");
    expect(out.terrain?.[0]).toMatchObject({ kind: "fire", name: "翻倒的火盆", active: false });
    const docs = Object.fromEntries(Object.entries(exp.files).filter(([p]) => p.endsWith(".json") && !p.startsWith("_studio/")).map(([p, t]) => [p, JSON.parse(t)]));
    expect(validateRuntimeFiles(docs)).toEqual([]);
    const broken: RuntimePack = structuredClone(exp.runtime);
    const b = broken.encounters.find((e) => e.id === enc.id)!.boss!;
    b.phases![0]!.bark = "";
    b.legendary!.actions[0]!.attack = "no_such_attack";
    const errs = validateRuntimePack(broken).errors.join("\n");
    expect(errs).toContain("every phase needs a bark");
    expect(errs).toContain("attack no_such_attack");
  });
});
