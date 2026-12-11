import type { LlmClient, LlmRequest } from "./types";

/** On-disk recording: one reply per call key, plus the hash of the prompt it answered. */
export interface LlmFixture {
  format: "ero-studio.llm-fixture/1";
  model?: string;
  entries: Record<string, { prompt_sha256: string; reply: string }>;
}

export function emptyFixture(model?: string): LlmFixture {
  return { format: "ero-studio.llm-fixture/1", ...(model ? { model } : {}), entries: {} };
}

export async function promptHash(req: Pick<LlmRequest, "system" | "user">): Promise<string> {
  const buf = await globalThis.crypto.subtle.digest("SHA-256", new TextEncoder().encode(`${req.system}\n\n${req.user}`));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export interface RecordedOptions {
  /**
   * replay: answer from the fixture only. record: call `inner` and store the reply (existing keys
   * are re-recorded). rehash: replay, but stamp the current prompt hash (after a deliberate prompt change).
   */
  mode: "replay" | "record" | "rehash";
  inner?: LlmClient;
  /** Replay fails when a prompt no longer matches its recording, instead of reporting drift. */
  strict?: boolean;
}

/**
 * Deterministic provider for tests and CI. Replays recorded replies by call key; a missing
 * key is an error (the generator then falls back to its stub), so CI never needs network.
 */
export class RecordedClient implements LlmClient {
  readonly id: string;
  readonly misses: string[] = [];
  readonly drift: string[] = [];
  readonly calls: string[] = [];

  constructor(readonly fixture: LlmFixture, private readonly o: RecordedOptions = { mode: "replay" }) {
    this.id = `recorded:${fixture.model ?? "fixture"}`;
    if (o.mode === "record" && !o.inner) throw new Error("record mode needs an inner client");
  }

  async complete(req: LlmRequest): Promise<string> {
    this.calls.push(req.key);
    const hash = await promptHash(req);
    if (this.o.mode === "record") {
      const reply = await this.o.inner!.complete(req);
      this.fixture.entries[req.key] = { prompt_sha256: hash, reply };
      return reply;
    }
    const hit = this.fixture.entries[req.key];
    if (!hit) {
      this.misses.push(req.key);
      throw new Error(`no recorded reply for ${req.key}`);
    }
    if (this.o.mode === "rehash") hit.prompt_sha256 = hash;
    else if (hit.prompt_sha256 !== hash) {
      this.drift.push(req.key);
      if (this.o.strict) throw new Error(`prompt drift for ${req.key}; re-record the fixture`);
    }
    return hit.reply;
  }
}
