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
});
