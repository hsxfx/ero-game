import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { buildCampaign, chainCheck, regenerateChapter } from "../src/campaign/build";
import { budgets, partition, planCampaign, splitChapterMarkers } from "../src/campaign/plan";
import { estimateSheet } from "../src/core/playtime";
import { createLlmGenerators } from "../src/llm/registry";
import { StubLlmClient, STUB_LLM_KINDS } from "../src/llm/stub";
import { validateRuntimePack } from "../src/runtime/validate";

const outline = readFileSync(new URL("../evals/campaigns/zh-2h/outline.md", import.meta.url), "utf8");

describe("campaign planning", () => {
  it("splits beats into contiguous, balanced chapters and budgets that sum to the total", () => {
    expect(partition([1, 1, 1, 1, 1, 1, 1, 1], 4, 2)).toEqual([[0, 1], [2, 3], [4, 5], [6, 7]]);
    expect(partition([10, 1, 1, 1, 1, 10], 2, 1).flat()).toEqual([0, 1, 2, 3, 4, 5]);
    const b = budgets([10, 20, 30], 180, 30);
    expect(b.reduce((s, x) => s + x, 0)).toBe(180);
    expect(b.every((x) => x >= 30 && x % 5 === 0)).toBe(true);
    expect(b[2]).toBeGreaterThan(b[0]!);
  });

  it("honours # chapter markers after the title", () => {
    const src = "# Saga\n\n# 第一章 出发\n## [intro] A\nx\n## [hook] B\ny\n# 第二章 归来\n## [climax] C\n@fight(easy: bandit)\n## [resolution] D\nz\n";
    const { starts } = splitChapterMarkers(src);
    expect(starts.map((s) => s.beat)).toEqual([0, 2]);
    const plan = planCampaign(src, { total: 60 });
    expect(plan.chapters.map((c) => c.beat_ids.length)).toEqual([2, 2]);
    expect(plan.chapters.map((c) => c.title)).toEqual(["第一章 出发", "第二章 归来"]);
  });

  it("plans a 2h outline as 4 chapters with acts, budgets and every thread kind", () => {
    const plan = planCampaign(outline, { total: 120, chapterMin: 30 });
    expect(plan.chapters).toHaveLength(4);
    expect(plan.chapters.map((c) => c.act)).toEqual([1, 2, 2, 3]);
    expect(plan.chapters.reduce((s, c) => s + c.budget, 0)).toBe(120);
    for (const c of plan.chapters) {
      expect(c.sheet.meta.playtime_minutes).toBe(c.budget);
      expect(c.sheet.meta.pack_id).toBe(`zh_border_night_ch0${c.index + 1}`);
      expect(estimateSheet(c.sheet).minutes).toBeGreaterThan(0);
    }
    expect(new Set(plan.threads.map((t) => t.kind))).toEqual(new Set(["romance", "rival", "reward", "shop", "pivot"]));
    const rival = plan.threads.find((t) => t.kind === "rival")!;
    expect(rival.subject).toBe("kassel");
    expect(rival.stages.map((s) => s.chapter)).toEqual([0, 1, 2, 3]);
    // The finale reads the previous rival flag; pivots gate the next chapter's opening on the group flag.
    expect(rival.stages[3]!.gate).toEqual({ flag: "rival_kassel_3" });
    const pivot = plan.threads.find((t) => t.kind === "pivot")!;
    expect(pivot.stages[1]!.gate).toEqual({ flag: "bg_b03_0", eq: "br_b03_0_heroic" });
    const romance = plan.threads.find((t) => t.kind === "romance")!;
    expect(romance.stages.map((s) => s.flag)).toEqual(["arc_lyria_1", "arc_lyria_2", "arc_lyria_3"]);
    // Later intimate beats with the partner wait for the previous stage.
    const later = plan.chapters[1]!.sheet.beats.flatMap((b) => b.nsfw).find((n) => n.with.includes("lyria"))!;
    expect(later.requires).toEqual({ flag: "arc_lyria_1" });
  });
});

describe("campaign build", () => {
  it("chains every chapter, keeps carryover, and regenerates one chapter without breaking the chain", async () => {
    const plan = planCampaign(outline, { total: 120, chapterMin: 30 });
    const client = new StubLlmClient();
    const opts = { seed: "t", candidates: 1, generators: createLlmGenerators(client, STUB_LLM_KINDS) };
    const build = await buildCampaign(plan, opts);
    expect(client.calls.length).toBeGreaterThan(0);
    expect(build.chain).toEqual({ ok: true, errors: [] });
    for (const c of build.chapters) {
      expect(validateRuntimePack(c.export.runtime).errors).toEqual([]);
      expect(c.export.playtime.minutes).toBeGreaterThanOrEqual(plan.chapters[c.index]!.budget);
      expect(c.export.runtime.shops?.length).toBeGreaterThan(0);
    }
    const [ch1, ch2] = build.chapters;
    expect(ch2!.export.runtime.manifest.start?.carry?.from_pack).toBe(ch1!.export.runtime.manifest.id);
    expect(ch2!.export.runtime.manifest.start?.party).toEqual(["lyria"]);
    expect(ch2!.export.runtime.manifest.start?.carry?.flags).toEqual(expect.arrayContaining(["bg_b03_0", "arc_lyria_1", "rival_kassel_1"]));
    // A pivot choice writes its group flag so the next chapter can read it.
    const commit = ch1!.export.runtime.nodes.flatMap((n) => n.choices ?? []).find((c) => c.exclusive === "bg_b03_0")!;
    expect(commit.effects).toContainEqual({ kind: "flag", flag: "bg_b03_0", value: commit.id });

    const r = await regenerateChapter(plan, build, 1, "t-other", opts);
    expect(r.chapters[0]!.digest).toBe(build.chapters[0]!.digest);
    expect(r.changed).toContain(1);
    expect(r.chain.ok).toBe(true);

    // A chapter that stops continuing its predecessor is caught.
    const broken = structuredClone(build.chapters.map((c) => ({ index: c.index, seed: c.seed, digest: c.digest, export: { runtime: c.export.runtime } })));
    delete broken[2]!.export.runtime.manifest.start!.carry;
    expect(chainCheck(plan, broken).errors).toContain("chapter 3: does not continue zh_border_night_ch02");
  });
});
