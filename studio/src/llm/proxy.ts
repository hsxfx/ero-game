import { LlmError, type LlmClient, type LlmRequest } from "./types";

/** Browser-side client for the published Studio: the app's own `api/llm` route holds the provider key. */
export class ProxyClient implements LlmClient {
  readonly id = "studio-proxy";
  constructor(private readonly url = "./api/llm", private readonly fetchImpl: typeof fetch = (...a) => fetch(...a)) {}

  async complete(req: LlmRequest): Promise<string> {
    for (let attempt = 0; ; attempt++) {
      const res = await this.fetchImpl(this.url, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(req) });
      const body = (await res.json().catch(() => ({}))) as { reply?: string; error?: string; retryable?: boolean };
      if (res.ok && typeof body.reply === "string") return body.reply;
      const retryable = res.status === 429 || res.status === 503 && body.error !== "not_configured" || !!body.retryable;
      if (!retryable || attempt >= 2) throw new LlmError(`AI endpoint ${res.status}: ${body.error ?? "no response"}`, retryable);
      await new Promise((r) => setTimeout(r, 1500 * 2 ** attempt));
    }
  }
}

/** Whether the app's server has STUDIO_LLM_* set. Undefined when there is no server (static preview, local file). */
export async function proxyStatus(url = "./api/llm"): Promise<{ configured: boolean; model?: string } | undefined> {
  try {
    const res = await fetch(url, { headers: { accept: "application/json" } });
    if (!res.ok || !(res.headers.get("content-type") ?? "").includes("json")) return undefined;
    return (await res.json()) as { configured: boolean; model?: string };
  } catch {
    return undefined;
  }
}
