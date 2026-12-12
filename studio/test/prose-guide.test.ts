import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { CLICHES_ZH, screenIntimate } from "../src/core/intimate-screen";
import { packToFiles } from "../src/export/pack-files";
import { BANNED_ZH, EXEMPLARS_ZH, PROSE_QA_ZH, proseGuide, screenProseQa } from "../src/llm/prose-guide";
import { createLlmGenerators } from "../src/llm/registry";
import { screenProse } from "../src/llm/screen";
import type { LlmClient, LlmRequest } from "../src/llm/types";
import { runPipeline } from "../src/pipeline/run";
// @ts-expect-error plain .mjs tool without types
import { AI_SPEAK } from "../../tools/prose-qa/intimate.mjs";

const scene = { kind: "temptation", language: "zh-CN", textOnly: true } as const;
const caught = (t: string) =>
  screenProse(t).length > 0 || screenProseQa(t).length > 0 || screenIntimate(t, "failure", scene).some((h) => h.rule === "cliche" || h.rule === "exposition");

const FINE = "后台只点着一盏化妆灯，铜镜里映出绯樱还没卸的眼妆，脂粉味混着没喝完的梅子酒香。她把酒杯递到你唇边，却没松手：「想清楚了？现在还能说不。」你就着她的手喝了一口。她的指尖顺着你的下颌滑到领口，停在那里等你点头；你点了头，她便笑着用脚尖勾上了门，解开胸衣，把你的手覆上她的乳房，另一只手探进你的衣摆，握住你。";

const outline = `# 夜话
pack_id: qa_rewrite
language: zh-CN
party_size: 2

## [hook] 酒馆
@loc(断桅酒馆:tavern, interior) @companion(葳恩)
@nsfw(temptation; with=葳恩; mechanic=choice; intensity=2; framing=warm)

## [resolution] 天亮
@loc(断桅酒馆:tavern)
`;

/** Echoes every draft back, except the intimate success text, which follows `script` per call round. */
function scripted(script: Record<string, string>, calls: string[]): LlmClient {
  return {
    id: "scripted",
    async complete(req: LlmRequest) {
      calls.push(req.key);
      const round = /\/(fix\d)$/.exec(req.key)?.[1] ?? "first";
      if (!req.key.startsWith("write:nsfw_beat:")) throw new Error("not scripted");
      const drafts = JSON.parse(/TEXTS:\n(.*)/.exec(req.user)![1]!) as { path: string; draft: string }[];
      const texts: Record<string, string> = {};
      if (round === "first") for (const d of drafts) texts[d.path] = d.draft;
      if (script[round] !== undefined) texts["record.outcomes.success.text"] = script[round]!;
      return JSON.stringify({ texts });
    },
  };
}

describe("prose guide (negative guidance for model prompts)", () => {
  it("mirrors tools/prose-qa's AI-speak list", () => {
    expect(PROSE_QA_ZH.map(([re, why]) => [re.source, why])).toEqual((AI_SPEAK as [RegExp, string][]).map(([re, why]) => [re.source, why]));
  });

  it("lists only phrases the screens reject, and every intimate cliché", () => {
    const phrases = BANNED_ZH.flatMap((g) => g.phrases);
    expect(phrases.filter((p) => !caught(p))).toEqual([]);
    expect(CLICHES_ZH.filter((c) => !phrases.some((p) => p.includes(c)))).toEqual([]);
    const guide = proseGuide("zh-CN");
    expect(phrases.every((p) => guide.includes(p))).toBe(true);
  });

  it("ships exemplars whose good side passes and whose bad side is caught", () => {
    for (const e of EXEMPLARS_ZH) {
      expect(caught(e.bad)).toBe(true);
      expect(caught(e.good)).toBe(false);
      expect(proseGuide("zh-CN")).toContain(e.good);
    }
  });
});

describe("writer auto-rewrite", () => {
  it("re-prompts a failing beat with its violations and accepts the second rewrite", async () => {
    const calls: string[] = [];
    const client = scripted({ first: "她靠过来，一股暖流涌上心头。", fix1: "空气中弥漫着甜香，你们共度良宵。", fix2: FINE }, calls);
    const res = await runPipeline(analyzeOutline(outline), { seed: "1", candidates: 1, generators: createLlmGenerators(client, ["nsfw_beat"]) });
    const beat = res.pack.tables.nsfw_beats[0]!;
    expect(beat.outcomes.success.text).toBe(FINE);
    expect(calls.filter((k) => k.startsWith("write:nsfw_beat:"))).toEqual(["write:nsfw_beat:nsfw_b01_0#c0", "write:nsfw_beat:nsfw_b01_0#c0/fix1", "write:nsfw_beat:nsfw_b01_0#c0/fix2"]);
    const cand = res.trace.find((s) => s.kind === "nsfw_beat")!.candidates[0]!;
    expect(cand.valid).toBe(true);
    expect(cand.rewrites!.join("\n")).toMatch(/rewrite 1: .*ai_speak/);
    expect(cand.rewrites!.join("\n")).toMatch(/rewrite 2: .*(ai_speak|exposition|thin)/);
    const style = packToFiles(res.pack, { trace: res.trace }).style.filter((s) => s.startsWith("writer:"));
    expect(style.length).toBe(2);
    expect(style[0]).toMatch(/自动改写已修正/);
  });

  it("gives up after two rewrites, falls back to the stub and reports the leftover violations", async () => {
    const calls: string[] = [];
    const client = scripted({ first: "一股暖流。", fix1: "一股暖流。", fix2: "一股暖流。" }, calls);
    const res = await runPipeline(analyzeOutline(outline), { seed: "1", candidates: 1, generators: createLlmGenerators(client, ["nsfw_beat"]) });
    expect(calls.filter((k) => k.startsWith("write:nsfw_beat:")).length).toBe(3);
    const st = res.trace.find((s) => s.kind === "nsfw_beat")!;
    expect(st.fallback).toBe(true);
    expect(st.rejected![0]!.errors.join("\n")).toMatch(/rejected after 2 rewrite\(s\).*ai_speak/);
    expect(packToFiles(res.pack, { trace: res.trace }).style.join("\n")).toMatch(/改写后仍未通过，未采用/);
  });

  it("never rewrites a safety violation", async () => {
    const calls: string[] = [];
    const client = scripted({ first: `葳恩被迫答应了。${FINE}` }, calls);
    const res = await runPipeline(analyzeOutline(outline), { seed: "1", candidates: 1, generators: createLlmGenerators(client, ["nsfw_beat"]) });
    expect(calls.filter((k) => k.startsWith("write:nsfw_beat:"))).toEqual(["write:nsfw_beat:nsfw_b01_0#c0"]);
    expect(res.trace.find((s) => s.kind === "nsfw_beat")!.fallback).toBe(true);
  });
});
