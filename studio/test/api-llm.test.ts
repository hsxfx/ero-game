import { afterEach, describe, expect, it, vi } from "vitest";
import { GET, POST } from "../api/llm";
import { ProxyClient } from "../src/llm/proxy";

const ENV = ["STUDIO_LLM_BASE_URL", "STUDIO_LLM_MODEL", "STUDIO_LLM_API_KEY"] as const;
const saved = Object.fromEntries(ENV.map((k) => [k, process.env[k]]));
afterEach(() => {
  for (const k of ENV) if (saved[k] === undefined) delete process.env[k]; else process.env[k] = saved[k];
  vi.unstubAllGlobals();
});

const req = (body: unknown) => new Request("http://localhost/api/llm", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });

describe("api/llm (published Studio's AI route)", () => {
  it("reports not configured without STUDIO_LLM_*", async () => {
    for (const k of ENV) delete process.env[k];
    expect(await (await GET(new Request("http://localhost/api/llm"))).json()).toEqual({ configured: false });
    expect((await POST(req({ system: "s", user: "u", key: "k", seed: 1, temperature: 0.5 }))).status).toBe(503);
  });

  it("forwards to the STUDIO_LLM_* provider with the server-side key, and never returns it", async () => {
    process.env.STUDIO_LLM_BASE_URL = "https://llm.example/v1";
    process.env.STUDIO_LLM_MODEL = "m1";
    process.env.STUDIO_LLM_API_KEY = "sk-test";
    const calls: { url: string; auth?: string; body: { model: string } }[] = [];
    vi.stubGlobal("fetch", async (url: string, init: RequestInit) => {
      calls.push({ url, auth: (init.headers as Record<string, string>).authorization, body: JSON.parse(String(init.body)) });
      return Response.json({ choices: [{ message: { content: "{\"ok\":true}" } }] });
    });
    const status = await (await GET(new Request("http://localhost/api/llm"))).json();
    expect(status).toEqual({ configured: true, model: "m1" });
    const res = await POST(req({ system: "s", user: "u", key: "write:scene:x#c0", seed: 3, temperature: 0.7 }));
    const text = await res.text();
    expect(res.status).toBe(200);
    expect(JSON.parse(text)).toEqual({ reply: "{\"ok\":true}" });
    expect(text).not.toContain("sk-test");
    expect(calls[0]).toMatchObject({ url: "https://llm.example/v1/chat/completions", auth: "Bearer sk-test", body: { model: "m1" } });
  });

  it("rejects malformed and oversized requests", async () => {
    process.env.STUDIO_LLM_BASE_URL = "https://llm.example/v1";
    process.env.STUDIO_LLM_MODEL = "m1";
    expect((await POST(req({ system: 1, user: "u", key: "k" }))).status).toBe(400);
    expect((await POST(req({ system: "x".repeat(70_000), user: "u", key: "k" }))).status).toBe(400);
  });

  it("ProxyClient returns the reply and surfaces a missing configuration in Chinese", async () => {
    const ok = new ProxyClient("/api/llm", async () => Response.json({ reply: "好" }));
    expect(await ok.complete({ system: "s", user: "u", key: "k", seed: 1, temperature: 0 })).toBe("好");
    const off = new ProxyClient("/api/llm", async () => Response.json({ error: "not_configured" }, { status: 503 }));
    await expect(off.complete({ system: "s", user: "u", key: "k", seed: 1, temperature: 0 })).rejects.toThrow(/AI endpoint 503: not_configured/);
  });
});
