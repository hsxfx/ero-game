import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { estimatePack, estimateSheet, parseMinutes, scaleSheet } from "../src/core/playtime";
import { packToFiles } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";

const outline = `# 短篇
pack_id: pt_short
language: zh-CN
时长: 45分钟

## [intro] 渡口
@loc(灰烬渡口:ford, exterior) @npc(船夫:ferryman, human, ferryman, age=50)
@check(persuasion medium, label=替船夫说句公道话)

## [hook] 税站
@loc(关税站:toll, interior, in=ford) @npc(税吏:taxman, human, tax_collector, age=40)
@fight(medium, bandit x2)

## [resolution] 天亮
@loc(灰烬渡口:ford)
`;

describe("playtime scale", () => {
  it("parses durations in minutes", () => {
    expect(parseMinutes("30")).toBe(30);
    expect(parseMinutes("45m")).toBe(45);
    expect(parseMinutes("1h")).toBe(60);
    expect(parseMinutes("1.5小时")).toBe(90);
    expect(parseMinutes("1h30m")).toBe(90);
    expect(parseMinutes("30分钟")).toBe(30);
    expect(parseMinutes("soon")).toBeUndefined();
  });

  it("reads the target from front matter and expands the outline to reach it", () => {
    const sheet = analyzeOutline(outline);
    expect(sheet.meta.playtime_minutes).toBe(45);
    const before = estimateSheet(sheet).minutes;
    expect(before).toBeLessThan(45);
    const r = scaleSheet(sheet, 45);
    expect(r.after).toBeGreaterThanOrEqual(45);
    // The author's beats keep their order; side quests are optional and set in the outline's own places.
    expect(r.sheet.beats.filter((b) => !b.id.startsWith("side_")).map((b) => b.id)).toEqual(sheet.beats.map((b) => b.id));
    const sides = r.sheet.beats.filter((b) => b.id.startsWith("side_"));
    expect(sides.length).toBeGreaterThan(0);
    for (const s of sides) {
      expect(s.optional).toBe(true);
      expect(s.nsfw).toEqual([]);
      expect(sheet.locations.map((l) => l.id)).toContain(s.location_ids[0]);
    }
    expect(r.added.some((a) => a.startsWith("支线"))).toBe(true);
    expect(sheet.beats.some((b) => b.id.startsWith("side_"))).toBe(false);
  });

  it("generates a pack that meets the target, and the export gate fails one that doesn't", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "1", candidates: 1 });
    expect(res.scale?.after).toBeGreaterThanOrEqual(45);
    expect(res.pack.manifest.playtime?.target_minutes).toBe(45);
    const exp = packToFiles(res.pack);
    expect(exp.playtime.minutes).toBeGreaterThanOrEqual(45);
    expect(exp.report.errors.filter((e) => e.startsWith("playtime"))).toEqual([]);
    expect(estimatePack(res.pack).minutes).toBe(exp.playtime.minutes);

    const short = structuredClone(res.pack);
    short.manifest.playtime = { target_minutes: 600 };
    const bad = packToFiles(short);
    expect(bad.report.ok).toBe(false);
    expect(bad.report.errors.find((e) => e.startsWith("playtime"))).toMatch(/低于目标 600 分钟/);
  });
});
