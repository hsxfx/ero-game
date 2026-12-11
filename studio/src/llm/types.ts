/** Minimal chat-completion client. Providers live behind this; Studio never imports SDKs directly. */
export interface LlmClient {
  readonly id: string;
  complete(req: LlmRequest): Promise<string>;
}

export interface LlmRequest {
  system: string;
  user: string;
  /** Stable call id (`<purpose>:<slot key>#<candidate>`). Recorded fixtures are keyed by it. */
  key: string;
  /** JSON Schema `$id#/$defs/<def>` (or a short description) the reply must satisfy. */
  schema_ref?: string;
  /** Deterministic seed derived from the slot RNG; providers that support seeding pass it on. */
  seed: number;
  temperature: number;
  max_tokens?: number;
}

export class LlmError extends Error {
  constructor(message: string, readonly retryable = false) {
    super(message);
  }
}
