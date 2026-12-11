import { LlmError, type LlmClient, type LlmRequest } from "./types";

/**
 * Offline stand-in for a model: answers writer calls by handing every draft back (and rewrite rounds
 * with the previous text), so the whole LLM writer path — prompt, JSON reply, screens, fallbacks —
 * runs deterministically in tests and evals. Other calls (character sheets, outline analysis) fail
 * like an unreachable model, so those slots fall back to the rules generators.
 */
export class StubLlmClient implements LlmClient {
  readonly id = "stub-llm";
  readonly calls: string[] = [];

  async complete(req: LlmRequest): Promise<string> {
    this.calls.push(req.key);
    if (req.schema_ref !== "writer-texts") throw new LlmError(`stub-llm: no canned reply for ${req.schema_ref ?? req.key}`);
    const fix = /REWRITE ROUND \d+[^\n]*\n(\[.*\])\n/s.exec(req.user);
    if (fix) {
      const items = JSON.parse(fix[1]!) as { path: string; previous: string }[];
      return JSON.stringify({ texts: Object.fromEntries(items.map((i) => [i.path, i.previous])) });
    }
    const m = /TEXTS:\n(\[.*\])/s.exec(req.user);
    if (!m) throw new LlmError("stub-llm: writer prompt has no text list");
    const slots = JSON.parse(m[1]!.split("\n")[0]!) as { path: string; draft: string }[];
    return JSON.stringify({ texts: Object.fromEntries(slots.map((s) => [s.path, s.draft])) });
  }
}

/** Slot kinds the stub writer covers: every prose slot; cast stays with the rules generators. */
export const STUB_LLM_KINDS = ["location", "branch", "check", "nsfw_beat", "scene"] as const;
