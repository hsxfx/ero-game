import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { readChainSource } from "../src/cli/fs-pack";
import { RecordedClient } from "../src/llm/recorded";
import { createLlmGenerators } from "../src/llm/registry";
import { runPipeline } from "../src/pipeline/run";

// Live Grok run of the 30-minute dogfood (grok-4-1-fast-non-reasoning, recorded before the novelty
// scorer). Candidate c0 often handed the stub draft back verbatim and used to win on score.
const dir = new URL("../evals/live/grok-30m-run1/", import.meta.url).pathname;

describe("live Grok replay: 30-minute dogfood, run 1", () => {
  it("picks rewritten candidates over near-copies of the stub draft", async () => {
    const sheet = analyzeOutline(readFileSync(`${dir}outline.md`, "utf8"), { chain: readChainSource(new URL("../../packs/ch03_saltmist_harbor", import.meta.url).pathname)! });
    const client = new RecordedClient(JSON.parse(readFileSync(`${dir}recording.json`, "utf8")), { mode: "rehash" });
    const res = await runPipeline(sheet, {
      seed: "1", candidates: 3, generators: createLlmGenerators(client),
      candidatesByKind: { scene: 3, nsfw_beat: 3, art_slot: 1, encounter: 1, creature: 1 },
    });
    const slot = (key: string) => res.trace.find((s) => s.key === key)!;

    // Wherever a valid candidate rewrote more of its draft, the chosen one is no worse.
    for (const s of res.trace) {
      const valid = s.candidates.filter((c) => c.valid && c.scores.novelty !== undefined);
      if (valid.length < 2 || s.fallback) continue;
      const best = Math.max(...valid.map((c) => c.scores.novelty!));
      expect([s.key, s.candidates[s.chosen]!.scores.novelty]).toEqual([s.key, best]);
    }
    // Wrap scenes always use the stub (PACA-94 contract); they have no writer draft_copy / novelty.
    const wrapBeat = res.pack.tables.beats.find((b) => b.wrap);
    const wrapSlot = res.trace.find((s) => s.kind === "scene" && s.beat_id === wrapBeat?.id);
    expect(wrapSlot?.generator).toMatch(/stub/);
    // c2 rewrote sc_b03 at recording time. Pick the best rewritten candidate.
    const b03 = slot("scene:sc_b03");
    expect(b03.candidates[b03.chosen]!.scores.novelty).toBe(Math.max(...b03.candidates.filter((c) => c.valid).map((c) => c.scores.novelty ?? 0)));
    expect(slot("scene:sc_b01").chosen).not.toBe(0);
    expect(slot("branch:br_b01_0_evil").chosen).not.toBe(0);

    // The recorded intimate outcomes are one sentence each: all three fail the text-only floor.
    const nsfw = slot("nsfw_beat:nsfw_b03_0");
    expect(nsfw.fallback).toBe(true);
    expect(nsfw.rejected!.map((c) => c.errors.join(" "))).toEqual(nsfw.rejected!.map(() => expect.stringMatching(/intimate thin/)));
  }, 60_000);
});
