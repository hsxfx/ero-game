import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline, cleanAuthorNote, tightenCjk } from "../src/analyzer/outline";
import { foreignText, foreignWords } from "../src/export/language-gate";
import { packToFiles } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";

const zhOutline = readFileSync(new URL("../evals/fixtures/zh-tags/outline.md", import.meta.url), "utf8");

describe("zh-CN language gate", () => {
  it("rejects any Latin word except dice notation", () => {
    expect(foreignText("恢复 2d4+2 点生命值，掷 d20。")).toBe(false);
    expect(foreignText("[说服·难度12] 好言相劝")).toBe(false);
    expect(foreignWords("antagonist。在边境税吏回来之前")).toEqual(["antagonist"]);
    expect(foreignText("英雄线（hero_lantern_restored / hero_pyrrhic）：荆幕镇给了你一封推荐信")).toBe(true);
    expect(foreignText("恢复生命值（SRD 5.1）。")).toBe(true);
  });
});

describe("author notes in zh outlines", () => {
  it("drops ids, localizes DC and reports what it removed", () => {
    const removed: string[] = [];
    expect(cleanAuthorNote("英雄线（hero_lantern_restored / hero_pyrrhic）：须被欺瞒（DC14），另有分波 variant。", (w) => removed.push(w)))
      .toBe("英雄线：须被欺瞒（难度14），另有分波。");
    expect(removed[0]).toContain("hero_lantern_restored");
    expect(removed[0]).toContain("variant");
  });

  it("removes ASCII spaces next to Chinese text", () => {
    expect(tightenCjk("在 渡口税馆 ，黑布会的执事")).toBe("在渡口税馆，黑布会的执事");
  });
});

describe("stub prose follows the locked writing rules", () => {
  it("builds a zh pack with no style warnings, no echoed choices and no English", async () => {
    const res = await runPipeline(analyzeOutline(zhOutline), { seed: "zh-1", candidates: 1 });
    const exp = packToFiles(res.pack);
    expect(exp.report.errors).toEqual([]);
    expect(exp.style).toEqual([]);
    for (const c of res.pack.tables.checks) {
      const label = typeof c.label === "string" ? c.label : "";
      if (label && typeof c.success.text === "string") expect(c.success.text).not.toContain(label);
    }
    const hubs = res.pack.tables.scenes.map((s) => s.nodes.find((n) => n.id === "hub")?.text);
    expect(new Set(hubs).size).toBe(hubs.length);
  });
});
