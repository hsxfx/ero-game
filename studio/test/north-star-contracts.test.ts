import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { buildArcBoard } from "../src/core/arcs";
import { ensureWrapBeat } from "../src/core/wrap";
import { carryoverErrors } from "../src/export/carryover";
import { intimateProseQa } from "../src/export/intimate-qa";
import { packToFiles } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";

const outline = readFileSync(new URL("../evals/fixtures/zh-tags/outline.md", import.meta.url), "utf8");

describe("character-arc board (PACA-95 contract)", () => {
  it("derives arcs, crossings and overlaps from the sheet and writes _studio/arcs.json", async () => {
    const sheet = analyzeOutline(outline);
    const board = buildArcBoard(sheet);
    expect(board.schema).toBe("ero-studio.arcs/1");
    expect(board.arcs.length).toBeGreaterThan(0);
    const named = sheet.beats.filter((b) => b.npc_ids.length + b.companion_ids.length >= 2);
    expect(board.crossings.length).toBeGreaterThanOrEqual(named.length ? 1 : 0);
    const res = await runPipeline(sheet, { seed: "arcs-1", candidates: 1 });
    const exp = packToFiles(res.pack);
    const arcs = JSON.parse(exp.files["_studio/arcs.json"]!);
    expect(arcs.arcs.length).toBeGreaterThan(0);
    expect(arcs.crossings.every((c: { subjects: string[] }) => c.subjects.length >= 2)).toBe(true);
  });
});

describe("chapter wrap beat (PACA-94 contract)", () => {
  it("injects a wrap beat when the outline has none, and compiles wrap_node to an end node", async () => {
    const bare = `# 无收束
pack_id: no_wrap
language: zh-CN
party_size: 2

## [intro] 开场
@loc(断桅酒馆:tavern, interior) @npc(葳恩:wren, human, sailor, age=24)

## [hook] 钩子
@loc(断桅酒馆:tavern)
`;
    const sheet = ensureWrapBeat(analyzeOutline(bare));
    expect(sheet.beats.some((b) => b.wrap && b.kind === "resolution")).toBe(true);
    const res = await runPipeline(analyzeOutline(bare), { seed: "wrap-1", candidates: 1 });
    expect(res.pack.tables.beats.some((b) => b.wrap)).toBe(true);
    const exp = packToFiles(res.pack);
    const wrapNode = exp.runtime.chapters[0]?.wrap_node;
    expect(wrapNode).toBeTruthy();
    const node = exp.runtime.nodes.find((n) => n.id === wrapNode);
    expect(node?.type).toBe("end");
    expect(node?.text).toMatch(/你/);
  });

  it("marks an existing resolution as wrap instead of duplicating it", () => {
    const withRes = `# 有收束
pack_id: has_wrap
language: zh-CN

## [intro] 开场
@loc(断桅酒馆:tavern, interior) @npc(葳恩:wren, human, sailor, age=24)

## [resolution] 天亮
@loc(断桅酒馆:tavern)
`;
    const sheet = analyzeOutline(withRes);
    expect(sheet.beats.filter((b) => b.wrap).length).toBe(1);
    const again = ensureWrapBeat(sheet);
    expect(again.beats.filter((b) => b.wrap).length).toBe(1);
    expect(again.beats.filter((b) => b.kind === "resolution").length).toBe(sheet.beats.filter((b) => b.kind === "resolution").length);
  });
});

describe("storybook intros (storybook-log-ui contract)", () => {
  it("emits protagonist-POV stage intros on characters and _studio/storybook.json", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "sb-1", candidates: 1 });
    const exp = packToFiles(res.pack);
    const book = JSON.parse(exp.files["_studio/storybook.json"]!);
    expect(book.schema).toBe("ero-studio.storybook/1");
    expect(book.pov).toBe("pc");
    expect(book.entries.length).toBeGreaterThan(0);
    for (const e of book.entries) {
      expect(e.pov).toBe("pc");
      expect(e.intros.some((i: { stage: string }) => i.stage === "meet")).toBe(true);
      expect(e.intros.some((i: { stage: string }) => i.stage === "wrap")).toBe(true);
      expect(e.intros.every((i: { text: string }) => /你/.test(i.text))).toBe(true);
    }
    const withBook = exp.runtime.characters.filter((c) => c.kind === "npc" || c.kind === "companion");
    expect(withBook.some((c) => (c.storybook?.length ?? 0) > 0)).toBe(true);
    expect(withBook.every((c) => !c.storybook || c.storybook.every((s) => /你/.test(s.text)))).toBe(true);
  });
});

describe("carryover and female-only intimate QA", () => {
  it("fails export when continues names a parent that was not loaded", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "co-1", candidates: 1 });
    res.pack.manifest.continues = {
      from_pack: "", source: "../ch_missing", characters: [], flags: [], party: [], inherited: [],
    };
    expect(carryoverErrors(res.pack).some((e) => e.includes("parent pack was not loaded"))).toBe(true);
    expect(packToFiles(res.pack).report.ok).toBe(false);
  });

  it("flags a male-pronoun intimate partner", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "mp-1", candidates: 1 });
    const pack = structuredClone(res.pack);
    const n = pack.tables.nsfw_beats[0];
    if (!n) return;
    const who = pack.tables.npcs.find((c) => n.participants.includes(c.id)) ?? pack.tables.companions.find((c) => n.participants.includes(c.id));
    if (!who) return;
    who.pronouns = "he/him";
    expect(intimateProseQa(pack).errors.some((e) => e.includes("male_partner"))).toBe(true);
  });
});
