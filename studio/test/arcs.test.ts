import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { ARCS_SCHEMA, buildArcBoard } from "../src/core/arcs";
import { ensureWrapBeat } from "../src/core/wrap";
import { STUDIO_DIR, packToFiles } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";
import { layoutArcBoard, parseArcsSidecar } from "../src/ui/arcs";

const FIX = join(__dirname, "../evals/fixtures");

describe("character-arc board (ero-studio.arcs/1)", () => {
  it("lays out crossings and overlaps from the sidecar contract", () => {
    const sheet = analyzeOutline(`# Crossing
pack_id: arc_board_cross
## [intro] Dock
@npc(Hal:hal, human, age=32) and @npc(Wren:wren, human, age=28) share the dock.
## [side] Wren alone
@npc(Wren:wren) waits.
## [resolution] Close
Done.
`);
    const view = layoutArcBoard(sheet);
    expect(view.board.schema).toBe(ARCS_SCHEMA);
    expect(view.board.arcs.map((a) => a.subject).sort()).toEqual(["hal", "wren"]);
    const dock = view.columns.find((c) => c.title === "Dock");
    expect(dock?.crossing).toBe(true);
    expect(dock?.subjects.sort()).toEqual(["hal", "wren"]);
    const overlap = view.board.overlaps.find((o) => (o.a === "hal" && o.b === "wren") || (o.a === "wren" && o.b === "hal"));
    expect(overlap?.share).toBeGreaterThanOrEqual(1);
    expect(overlap?.beat_ids).toContain(dock!.beat_id);
    expect(view.columns.some((c) => c.wrap)).toBe(true);
    const wren = view.rows.find((r) => r.arc.subject === "wren")!;
    expect(wren.cells.filter((c) => c.hit).length).toBeGreaterThanOrEqual(2);
    expect(wren.cells.some((c) => c.cross)).toBe(true);
  });

  it("reads the generated _studio/arcs.json sidecar", async () => {
    const outline = readFileSync(join(FIX, "zh-tags/outline.md"), "utf8");
    const sheet = analyzeOutline(outline);
    const res = await runPipeline(sheet, { seed: "arcs-ui-1", candidates: 1 });
    const sidecar = parseArcsSidecar(packToFiles(res.pack).files[`${STUDIO_DIR}/arcs.json`]);
    expect(sidecar?.schema).toBe(ARCS_SCHEMA);
    expect(sidecar?.arcs.length).toBeGreaterThan(0);
    const view = layoutArcBoard(sheet, sidecar);
    expect(view.board.arcs.map((a) => a.id).sort()).toEqual(sidecar!.arcs.map((a) => a.id).sort());
    expect(view.board.crossings).toEqual(sidecar!.crossings);
    expect(view.board.overlaps).toEqual(sidecar!.overlaps);
    expect(buildArcBoard(ensureWrapBeat(sheet)).schema).toBe(ARCS_SCHEMA);
  });
});
