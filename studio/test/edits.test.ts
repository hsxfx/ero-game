import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { contentHash, isEdited } from "../src/core/edits";
import { STUDIO_DIR } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";
import { editText, exportZip, generate, importFiles, newSession, analyze, textRows, unzipText } from "../src/ui/session";

const outline = readFileSync(new URL("../evals/fixtures/zh-tags/outline.md", import.meta.url), "utf8");

describe("hand edits", () => {
  it("detects edits by content hash, ignoring key order and provenance", () => {
    const row = { id: "x", text: "原文", provenance: { generator: "stub", hash: "" } };
    row.provenance.hash = contentHash(row);
    expect(isEdited(row)).toBe(false);
    expect(isEdited({ provenance: row.provenance, text: "原文", id: "x" })).toBe(false);
    expect(isEdited({ ...row, text: "改过的" })).toBe(true);
    expect(isEdited({ id: "x", text: "原文", provenance: { edited: true } })).toBe(true);
    expect(isEdited({ id: "x", text: "原文" })).toBe(false);
  });

  it("keeps edited rows of a previous model and regenerates the rest", async () => {
    const sheet = analyzeOutline(outline);
    const first = await runPipeline(sheet, { seed: "zh-1", candidates: 1 });
    const prev = structuredClone(first.pack);
    const scene = prev.tables.scenes[1]!;
    scene.nodes[0]!.text = "手改的开场白。";
    const check = prev.tables.checks.find((c) => c.success.text)!;
    check.success.text = "手改的成功结果。";
    const again = await runPipeline(sheet, { seed: "zh-2", candidates: 1, keep: prev });
    expect(again.edits.kept.sort()).toEqual([`checks.${check.id}`, `scenes.${scene.id}`].sort());
    expect(again.pack.tables.scenes.find((s) => s.id === scene.id)!.nodes[0]!.text).toBe("手改的开场白。");
    expect(again.pack.tables.checks.find((c) => c.id === check.id)!.success.text).toBe("手改的成功结果。");
    expect(again.trace.find((t) => t.id === scene.id)!.kept).toBe(true);
    expect(again.pack.tables.scenes.find((s) => s.id === scene.id)!.provenance!.edited).toBe(true);
    expect(again.issues.ok).toBe(true);
  });

  it("reports edited rows whose beat was removed", async () => {
    const sheet = analyzeOutline(outline);
    const first = await runPipeline(sheet, { seed: "zh-1", candidates: 1 });
    const prev = structuredClone(first.pack);
    const last = [...prev.tables.scenes].reverse().find((s) => !prev.tables.beats.find((b) => b.id === s.beat_id)?.wrap)!;
    last.title = "改过的标题";
    sheet.beats = sheet.beats.filter((b) => b.id !== last.beat_id);
    const again = await runPipeline(sheet, { seed: "zh-1", candidates: 1, keep: prev });
    expect(again.edits.dropped).toContain(`scenes.${last.id}`);
  });

  it("survives generate → edit → export zip → reimport → generate in the Studio session", async () => {
    const s = newSession("zh-1");
    s.candidates = 1;
    analyze(s, outline);
    await generate(s);
    const scene = s.result!.pack.tables.scenes[0]!;
    const row = textRows(s, scene.id).find((r) => r.path.endsWith(".text") && !r.path.includes("choices"))!;
    const exp = editText(s, row.table, row.id, row.path, "雨点砸在窗纸上，像有人在外面数钱。");
    expect(exp.runtime.nodes.some((n) => n.text === "雨点砸在窗纸上，像有人在外面数钱。")).toBe(true);
    expect(textRows(s, scene.id).find((r) => r.path === row.path)!.edited).toBe(true);

    const files = unzipText(exportZip(s).bytes);
    expect(Object.keys(files).some((p) => p.endsWith(`${STUDIO_DIR}/model.json`))).toBe(true);
    const t = newSession("zh-9");
    t.candidates = 1;
    expect(importFiles(t, files).kind).toBe("studio_pack");
    const regenerated = await generate(t);
    expect(regenerated.runtime.nodes.some((n) => n.text === "雨点砸在窗纸上，像有人在外面数钱。")).toBe(true);
    expect(t.result!.edits.kept).toContain(`scenes.${scene.id}`);
  });
});
