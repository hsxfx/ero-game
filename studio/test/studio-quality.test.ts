import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { balanceErrors, balanceReport, rebalanceEncounters } from "../src/export/balance";
import { intimateQa } from "../src/export/intimate-qa";
import { packToFiles } from "../src/export/pack-files";
import { compileRuntimePack } from "../src/runtime/compile";
import { screenProse } from "../src/llm/screen";
import { runPipeline } from "../src/pipeline/run";
import type { Pack } from "../src/ir/types";

const zhOutline = readFileSync(new URL("../evals/fixtures/zh-tags/outline.md", import.meta.url), "utf8");
const enOutline = readFileSync(new URL("../evals/fixtures/ch1-elven-border-tavern/outline.md", import.meta.url), "utf8");
const build = async (outline: string, seed: string) => (await runPipeline(analyzeOutline(outline), { seed, candidates: 1 })).pack;
const clone = (p: Pack): Pack => JSON.parse(JSON.stringify(p));

describe("prose screen for intimate and moral-die lines", () => {
  it("flags AI-speak, itinerary narration and tag dumps", () => {
    const rules = (t: string) => screenProse(t).map((h) => h.rule);
    expect(rules("她的嘴角勾起一抹笑意，空气中弥漫着暧昧。")).toContain("ai_speak");
    expect(rules("你们度过了一个美好的夜晚。")).toContain("ai_speak");
    expect(rules("你来到后台，然后倒了酒，接着吻了她。")).toContain("flat_narration");
    expect(rules("你倒了酒，你喝了一口，你吻了她。")).toContain("flat_narration");
    expect(rules("亲近：两人靠在一起。")).toContain("tag_dump");
    expect(rules("她点头（双方自愿；仅限成年人）。")).toContain("tag_dump");
    expect(rules("好感度+2，你们更亲近了。")).toContain("tag_dump");
  });

  it("passes concrete lines, quoted speech and choice colons", () => {
    for (const t of ["葳恩把酒杯推回你面前：「今晚不行。」", "告诉葳恩：账本我替她烧了。", "换个筹码：拿那份地图去谈。", "雨后半夜才停，她蜷在你肩上睡着了。"]) {
      expect(screenProse(t)).toEqual([]);
    }
  });
});

describe("zh stub variety", () => {
  it("writes scene-aware moral prompts and never repeats an adult or moral line", async () => {
    const pack = await build(zhOutline, "zh-1");
    const prompts = pack.tables.scenes.flatMap((s) => s.nodes.filter((n) => n.kind === "moral").map((n) => n.text as string));
    expect(prompts.length).toBeGreaterThan(0);
    expect(prompts.every((t) => !!t && t !== "你的心更偏向哪一边？")).toBe(true);
    expect(new Set(prompts).size).toBe(prompts.length);
    expect(intimateQa(pack)).toEqual([]);
  });

  it("varies check outcomes across a pack", async () => {
    const pack = await build(zhOutline, "zh-2");
    const outcomes = pack.tables.checks.flatMap((c) => [c.success.text, c.failure.text]).filter((t): t is string => typeof t === "string");
    expect(outcomes.length).toBeGreaterThanOrEqual(6);
    expect(new Set(outcomes).size).toBe(outcomes.length);
  });

  it("only offers business talk as the alternate on deal-type beats", async () => {
    const pack = await build(zhOutline, "zh-1");
    for (const n of pack.tables.nsfw_beats) {
      const business = /生意|价码|契约|交易/.test(String(n.alternate.label));
      if (business) expect(n.tags.some((t) => ["leverage", "power_play", "bargain", "contract"].includes(t))).toBe(true);
    }
  });
});

describe("intimate QA gate", () => {
  it("rejects templated and mismatched refuse/alternate exits and blocks a zh export", async () => {
    const pack = clone(await build(zhOutline, "zh-1"));
    const [a, b] = pack.tables.nsfw_beats;
    expect(a && b).toBeTruthy();
    a!.refusal.label = "婉拒";
    b!.refusal.label = "婉拒";
    a!.tags = ["seduction"];
    a!.alternate.label = "只谈生意，不谈别的";
    const qa = intimateQa(pack);
    expect(qa.some((e) => e.includes("templated_exit ×2"))).toBe(true);
    expect(qa.some((e) => e.includes("templated_exit: \"婉拒\""))).toBe(true);
    expect(qa.some((e) => e.includes("alternate_mismatch"))).toBe(true);
    const exp = packToFiles(pack);
    expect(exp.report.ok).toBe(false);
    expect(exp.report.errors.some((e) => e.includes("templated_exit"))).toBe(true);
  });

  it("rejects AI-speak written into an adult outcome", async () => {
    const pack = clone(await build(zhOutline, "zh-1"));
    pack.tables.nsfw_beats[0]!.outcomes.success.text = "空气中弥漫着暧昧的气息，你们度过了美好的一夜。";
    expect(intimateQa(pack).some((e) => e.includes("ai_speak"))).toBe(true);
  });
});

describe("balance gate", () => {
  it("keeps every generated encounter inside its difficulty band", async () => {
    for (const [outline, seed] of [[zhOutline, "zh-1"], [enOutline, "ch1-1"]] as const) {
      const pack = await build(outline, seed);
      const exp = packToFiles(pack);
      expect(balanceErrors(exp.balance)).toEqual([]);
      expect(exp.balance.length).toBe(pack.tables.encounters.length);
      for (const e of pack.tables.encounters) expect(e.budget.simulated_win).toBeGreaterThan(0);
    }
  });

  it("fails an export whose encounter the party cannot win, and rebalances it", async () => {
    const pack = clone(await build(enOutline, "ch1-1"));
    const enc = pack.tables.encounters.find((e) => !e.tutorial)!;
    enc.enemies = enc.enemies.map((e) => ({ ...e, count: 8 }));
    const before = packToFiles(pack);
    expect(before.report.ok).toBe(false);
    expect(before.report.errors.some((e) => e.startsWith(`balance: ${enc.id}`))).toBe(true);
    const notes = rebalanceEncounters(pack);
    expect(notes.get(enc.id)).toMatch(/→/);
    expect(balanceErrors(balanceReport(pack, compileRuntimePack(pack).pack))).toEqual([]);
  });

  it("fails a hard fight that is a walkover", async () => {
    const pack = clone(await build(enOutline, "ch1-1"));
    const enc = pack.tables.encounters.find((e) => !e.tutorial)!;
    enc.difficulty = "hard";
    enc.enemies = [{ ...enc.enemies[0]!, count: 1 }];
    const stat = balanceReport(pack, compileRuntimePack(pack).pack).find((s) => s.encounter === enc.id)!;
    expect(stat.fails.join()).toMatch(/walkover/);
  });
});
