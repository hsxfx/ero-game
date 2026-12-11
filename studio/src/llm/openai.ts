import { LlmError, type LlmClient, type LlmRequest } from "./types";

export interface OpenAiCompatibleOptions {
  /** e.g. https://api.openai.com/v1, http://localhost:11434/v1 (Ollama), any /chat/completions server. */
  baseUrl: string;
  model: string;
  apiKey?: string;
  /** Ask for `response_format: {type: "json_object"}` (default true; disable for servers that reject it). */
  jsonMode?: boolean;
  timeoutMs?: number;
  retries?: number;
  fetch?: typeof fetch;
  sleep?: (ms: number) => Promise<void>;
}

export class OpenAiCompatibleClient implements LlmClient {
  readonly id: string;
  constructor(private readonly o: OpenAiCompatibleOptions) {
    this.id = `openai-compatible:${o.model}`;
  }

  async complete(req: LlmRequest): Promise<string> {
    const f = this.o.fetch ?? fetch;
    const sleep = this.o.sleep ?? ((ms: number) => new Promise((r) => setTimeout(r, ms)));
    const body = {
      model: this.o.model,
      messages: [{ role: "system", content: req.system }, { role: "user", content: req.user }],
      temperature: req.temperature,
      seed: req.seed,
      ...(req.max_tokens ? { max_tokens: req.max_tokens } : {}),
      ...(this.o.jsonMode === false ? {} : { response_format: { type: "json_object" } }),
    };
    const retries = this.o.retries ?? 3;
    for (let attempt = 0; ; attempt++) {
      try {
        return await this.once(f, body);
      } catch (e) {
        const err = e instanceof LlmError ? e : new LlmError((e as Error).message, true);
        if (!err.retryable || attempt >= retries) throw err;
        await sleep(1000 * 2 ** attempt);
      }
    }
  }

  private async once(f: typeof fetch, body: unknown): Promise<string> {
    const ctl = new AbortController();
    const timer = setTimeout(() => ctl.abort(), this.o.timeoutMs ?? 120_000);
    try {
      const res = await f(`${this.o.baseUrl.replace(/\/+$/, "")}/chat/completions`, {
        method: "POST",
        headers: { "content-type": "application/json", ...(this.o.apiKey ? { authorization: `Bearer ${this.o.apiKey}` } : {}) },
        body: JSON.stringify(body),
        signal: ctl.signal,
      });
      if (!res.ok) {
        const detail = (await res.text()).slice(0, 300);
        throw new LlmError(`HTTP ${res.status}: ${detail}`, res.status === 429 || res.status >= 500);
      }
      const json = (await res.json()) as { choices?: { message?: { content?: string } }[] };
      const content = json.choices?.[0]?.message?.content;
      if (typeof content !== "string" || !content.trim()) throw new LlmError("empty completion", true);
      return content;
    } finally {
      clearTimeout(timer);
    }
  }
}

/**
 * Provider from environment variables (Studio reads no others):
 *   STUDIO_LLM_API_KEY   bearer token; the only secret
 *   STUDIO_LLM_BASE_URL  OpenAI-compatible endpoint (default: xAI, DEFAULT_LLM_BASE_URL)
 *   STUDIO_LLM_MODEL     model name (default: DEFAULT_LLM_MODEL)
 *   STUDIO_LLM_JSON_MODE "0" to omit response_format
 * With the default endpoint a key is required; a custom endpoint (a local server) may run without one.
 */
export const DEFAULT_LLM_BASE_URL = "https://api.x.ai/v1";
export const DEFAULT_LLM_MODEL = "grok-4-1-fast-non-reasoning";

export function clientFromEnv(env: Record<string, string | undefined>, fetchImpl?: typeof fetch): OpenAiCompatibleClient | undefined {
  const baseUrl = env.STUDIO_LLM_BASE_URL?.trim() || DEFAULT_LLM_BASE_URL;
  const model = env.STUDIO_LLM_MODEL?.trim() || DEFAULT_LLM_MODEL;
  if (!env.STUDIO_LLM_API_KEY && !env.STUDIO_LLM_BASE_URL?.trim()) return undefined;
  return new OpenAiCompatibleClient({
    baseUrl, model, apiKey: env.STUDIO_LLM_API_KEY, jsonMode: env.STUDIO_LLM_JSON_MODE !== "0", ...(fetchImpl ? { fetch: fetchImpl } : {}),
  });
}
