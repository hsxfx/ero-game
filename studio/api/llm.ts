import { requireIdentity } from "../cursor/identity";
import { clientFromEnv } from "../src/llm/openai";
import { LlmError, type LlmRequest } from "../src/llm/types";

/**
 * Studio's AI writer behind the published app. The provider is configured only on the server through
 * STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL / STUDIO_LLM_API_KEY; the browser never sees the key or the endpoint.
 */

const MAX_PROMPT_CHARS = 60_000;
const MAX_TOKENS = 4_000;
/** Calls per viewer per hour: one generate is roughly one call per slot candidate. */
const HOURLY_LIMIT = 800;
const usage = new Map<string, { hour: number; n: number }>();

const json = (status: number, body: unknown) =>
  Response.json(body, { status, headers: { "cache-control": "private, no-store" } });

export async function GET(request: Request): Promise<Response> {
  const viewer = await requireIdentity(request);
  if (viewer instanceof Response) return viewer;
  const client = clientFromEnv(process.env);
  return json(200, client ? { configured: true, model: client.id.replace(/^openai-compatible:/, "") } : { configured: false });
}

export async function POST(request: Request): Promise<Response> {
  const viewer = await requireIdentity(request);
  if (viewer instanceof Response) return viewer;
  const client = clientFromEnv(process.env);
  if (!client) return json(503, { error: "not_configured" });

  const hour = Math.floor(Date.now() / 3_600_000);
  const u = usage.get(viewer.sub);
  const n = u && u.hour === hour ? u.n + 1 : 1;
  if (n > HOURLY_LIMIT) return json(429, { error: "rate_limited" });
  usage.set(viewer.sub, { hour, n });

  let body: Partial<LlmRequest>;
  try {
    body = (await request.json()) as Partial<LlmRequest>;
  } catch {
    return json(400, { error: "bad_json" });
  }
  const { system, user, key } = body;
  if (typeof system !== "string" || typeof user !== "string" || typeof key !== "string" || system.length + user.length > MAX_PROMPT_CHARS || key.length > 200) {
    return json(400, { error: "bad_request" });
  }
  const req: LlmRequest = {
    system, user, key,
    seed: Number.isFinite(body.seed) ? Number(body.seed) : 0,
    temperature: Math.min(2, Math.max(0, Number(body.temperature ?? 0.8))),
    ...(body.max_tokens ? { max_tokens: Math.min(MAX_TOKENS, Math.max(1, Number(body.max_tokens))) } : {}),
  };
  try {
    return json(200, { reply: await client.complete(req) });
  } catch (e) {
    const retryable = e instanceof LlmError && e.retryable;
    return json(retryable ? 503 : 502, { error: "provider_error", retryable });
  }
}
