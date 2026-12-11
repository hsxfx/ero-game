import { describe, expect, it } from "vitest";
import { sheetFromReply } from "../src/analyzer/llm";
import { legalAbilityScores } from "../src/generators/character";
import { collectTextSlots, screenWriterReply } from "../src/generators/writer";
import { extractJson } from "../src/llm/json";
import { clientFromEnv, OpenAiCompatibleClient } from "../src/llm/openai";
import { emptyFixture, promptHash, RecordedClient } from "../src/llm/recorded";
import { cjkRatio, screenStyle, screenText } from "../src/llm/screen";
import { styleBlock } from "../src/llm/rules";
import type { LlmRequest } from "../src/llm/types";

const req = (over: Partial<LlmRequest> = {}): LlmRequest => ({ system: "sys", user: "usr", key: "write:scene:a#c0", seed: 7, temperature: 0.5, ...over });

function fakeFetch(responses: { status: number; body: unknown }[], seen: { url: string; init: RequestInit }[] = []): typeof fetch {
  let i = 0;
  return (async (url: string, init: RequestInit) => {
    seen.push({ url, init });
    const r = responses[Math.min(i++, responses.length - 1)]!;
    return new Response(typeof r.body === "string" ? r.body : JSON.stringify(r.body), { status: r.status });
  }) as unknown as typeof fetch;
}

describe("OpenAI-compatible provider", () => {
  it("posts chat/completions with model, seed, temperature, json mode and bearer key", async () => {
    const seen: { url: string; init: RequestInit }[] = [];
    const c = new OpenAiCompatibleClient({ baseUrl: "http://llm.local/v1/", model: "m1", apiKey: "k", fetch: fakeFetch([{ status: 200, body: { choices: [{ message: { content: "{\"a\":1}" } }] } }], seen) });
    expect(await c.complete(req())).toBe("{\"a\":1}");
    expect(seen[0]!.url).toBe("http://llm.local/v1/chat/completions");
    const body = JSON.parse(seen[0]!.init.body as string);
    expect(body).toMatchObject({ model: "m1", seed: 7, temperature: 0.5, response_format: { type: "json_object" } });
    expect(body.messages.map((m: { role: string }) => m.role)).toEqual(["system", "user"]);
    expect((seen[0]!.init.headers as Record<string, string>).authorization).toBe("Bearer k");
  });

  it("retries 429/5xx with backoff and fails fast on 4xx", async () => {
    const sleeps: number[] = [];
    const ok = { status: 200, body: { choices: [{ message: { content: "done" } }] } };
    const c = new OpenAiCompatibleClient({ baseUrl: "http://x", model: "m", fetch: fakeFetch([{ status: 429, body: "slow down" }, { status: 503, body: "busy" }, ok]), sleep: async (ms) => { sleeps.push(ms); } });
    expect(await c.complete(req())).toBe("done");
    expect(sleeps).toEqual([1000, 2000]);
    const bad = new OpenAiCompatibleClient({ baseUrl: "http://x", model: "m", fetch: fakeFetch([{ status: 401, body: "no key" }]), sleep: async () => {} });
    await expect(bad.complete(req())).rejects.toThrow(/HTTP 401/);
  });

  it("is configured from STUDIO_LLM_*, defaulting to xAI when only the key is set", () => {
    expect(clientFromEnv({})).toBeUndefined();
    expect(clientFromEnv({ STUDIO_LLM_API_KEY: "k" })?.id).toBe("openai-compatible:grok-4-1-fast-non-reasoning");
    expect(clientFromEnv({ STUDIO_LLM_BASE_URL: "http://x" })?.id).toBe("openai-compatible:grok-4-1-fast-non-reasoning");
    expect(clientFromEnv({ STUDIO_LLM_BASE_URL: "http://x", STUDIO_LLM_MODEL: "qwen" })?.id).toBe("openai-compatible:qwen");
  });
});

describe("recorded provider", () => {
  it("replays by key, reports misses and prompt drift", async () => {
    const fx = emptyFixture("t");
    fx.entries["write:scene:a#c0"] = { prompt_sha256: await promptHash(req()), reply: "R" };
    const c = new RecordedClient(fx);
    expect(await c.complete(req())).toBe("R");
    expect(c.drift).toEqual([]);
    expect(await c.complete(req({ user: "changed" }))).toBe("R");
    expect(c.drift).toEqual(["write:scene:a#c0"]);
    await expect(c.complete(req({ key: "nope" }))).rejects.toThrow(/no recorded reply/);
    expect(c.misses).toEqual(["nope"]);
    await expect(new RecordedClient(fx, { mode: "replay", strict: true }).complete(req({ user: "changed" }))).rejects.toThrow(/drift/);
  });

  it("records through an inner client and rehashes", async () => {
    const fx = emptyFixture();
    const rec = new RecordedClient(fx, { mode: "record", inner: { id: "inner", complete: async (r) => `echo ${r.user}` } });
    expect(await rec.complete(req())).toBe("echo usr");
    expect(fx.entries["write:scene:a#c0"]).toEqual({ prompt_sha256: await promptHash(req()), reply: "echo usr" });
    await new RecordedClient(fx, { mode: "rehash" }).complete(req({ user: "v2" }));
    expect(fx.entries["write:scene:a#c0"]!.prompt_sha256).toBe(await promptHash(req({ user: "v2" })));
  });

  it("extracts JSON from fenced or chatty replies", () => {
    expect(extractJson("Sure!\n```json\n{\"a\": [1]}\n```")).toEqual({ a: [1] });
    expect(extractJson("prefix {\"b\": 2} suffix")).toEqual({ b: 2 });
    expect(() => extractJson("no json")).toThrow();
  });
});

describe("text screens", () => {
  it("rejects minors everywhere, coercion in adult text, and an elf protagonist", () => {
    expect(screenText("她看起来像个中学生", false).map((h) => h.rule)).toEqual(["minor"]);
    expect(screenText("他被迫留下", true).map((h) => h.rule)).toEqual(["non_consent"]);
    expect(screenText("他被迫留下", false)).toEqual([]);
    expect(screenText("你是一名精灵游侠", false).map((h) => h.rule)).toEqual(["elf_pc"]);
    expect(screenText("两个成年人你情我愿", true)).toEqual([]);
  });

  it("measures CJK share ignoring punctuation and digits", () => {
    expect(cjkRatio("「你好，世界！」123")).toBe(1);
    expect(cjkRatio("hello 世界")).toBeCloseTo(2 / 7);
  });

  it("collects prose paths (not names, ids or art prompts) and flags adult context", () => {
    const slots = collectTextSlots({
      record: {
        id: "s", name: "绯樱", title: "Title", consent: true, prompt_fields: { scene: "x" },
        nodes: [{ id: "n", speaker: "fei", text: "[persuasion DC 12] Try it", choices: [{ id: "c", text: "Go" }] }],
        voice: { style: "warm", sample_lines: ["a b", "c d"] },
      },
    }, "zh-CN");
    expect(slots.map((s) => s.path)).toEqual(["record.title", "record.nodes[0].text", "record.nodes[0].choices[0].text", "record.voice.sample_lines[0]", "record.voice.sample_lines[1]"]);
    expect(slots.every((s) => s.adult)).toBe(true);
    expect(slots[1]).toMatchObject({ speaker: "fei", prefix: "[persuasion DC 12]" });
  });

  it("requires every path, the pack language and clean text", () => {
    const slots = collectTextSlots({ record: { title: "T", text: "Line" } }, "zh-CN");
    expect(screenWriterReply(slots, { "record.title": "标题很好", "record.text": "这一行也好" }, "zh-CN")).toEqual([]);
    const errs = screenWriterReply(slots, { "record.title": "An English title" }, "zh-CN");
    expect(errs.join("\n")).toMatch(/record.title: not zh-CN/);
    expect(errs.join("\n")).toMatch(/record.text: missing/);
  });
});

describe("style rules", () => {
  it("puts the locked zh writing rules into every prompt", () => {
    const zh = styleBlock("zh-CN");
    for (const rule of ["简体中文", "画面", "你来到", "立场", "具体后果"]) expect(zh).toContain(rule);
  });

  it("rejects itinerary narration", () => {
    expect(screenStyle("你来到码头，然后看见老韩。", "line").map((h) => h.rule)).toEqual(["run_on"]);
    expect(screenStyle("雾里传来铃声，接着是脚步，随后有人喊你的名字。", "text").map((h) => h.rule)).toEqual(["run_on"]);
    expect(screenStyle("You arrive at the docks and then talk to the clerk.", "text").map((h) => h.rule)).toEqual(["run_on"]);
    expect(screenStyle("夜雾压着码头，老韩的烟斗一明一灭。", "text")).toEqual([]);
  });

  it("rejects generic check results and stance-less choices", () => {
    for (const t of ["检定成功。", "成功了。", "说服——成功了。", "Persuasion check succeeds."]) expect(screenStyle(t, "outcome").map((h) => h.rule)).toEqual(["generic_outcome"]);
    expect(screenStyle("老韩咂了咂嘴，从怀里摸出一张货单。", "outcome")).toEqual([]);
    for (const t of ["继续", "说服", "[说服 DC 12] 说服", "选项A", "Continue"]) expect(screenStyle(t, "choice").map((h) => h.rule)).toEqual(["stanceless_choice"]);
    expect(screenStyle("[说服 DC 12] 压低嗓音，许他一份分成", "choice")).toEqual([]);
  });

  it("makes the writer reject a reply that breaks them", () => {
    const record = { id: "chk", label: "好言相劝，说动对方", success: { text: "x", effects: [] }, failure: { text: "y", effects: [] } };
    const slots = collectTextSlots(record, "zh-CN", "record");
    const texts = Object.fromEntries(slots.map((s) => [s.path, "老韩咂了咂嘴，从怀里摸出一张货单。"]));
    expect(screenWriterReply(slots, { ...texts, "record.success.text": "检定成功。" }, "zh-CN").some((e) => e.includes("generic_outcome"))).toBe(true);
  });
});

describe("character rules", () => {
  it("accepts the standard array or a 27-point buy only", () => {
    expect(legalAbilityScores({ str: 8, dex: 15, con: 14, int: 12, wis: 10, cha: 13 })).toBe(true);
    expect(legalAbilityScores({ str: 15, dex: 15, con: 15, int: 8, wis: 8, cha: 8 })).toBe(true);
    expect(legalAbilityScores({ str: 18, dex: 15, con: 14, int: 12, wis: 10, cha: 8 })).toBe(false);
    expect(legalAbilityScores({ str: 15, dex: 15, con: 15, int: 15, wis: 8, cha: 8 })).toBe(false);
  });
});

describe("LLM analyzer sanitizer", () => {
  it("fixes ids, drops dangling refs, clamps ages and screens adult tags", () => {
    const sheet = sheetFromReply({
      meta: { title: "雾港", pack_id: "Bad Id!", level: 9 },
      locations: [{ id: "Dock Side", name: "码头" }],
      npcs: [{ id: "han", name: "老韩", age: 16, tags: [] }],
      companions: [{ id: "saira", name: "赛拉", class: "rogue", roles: ["striker", "jester"], leaning: "evil", tags: [] }],
      beats: [{
        id: "b1", kind: "intro", title: "开场", summary: "到港", location_ids: ["Dock Side"], npc_ids: ["han", "ghost"], companion_ids: ["saira"],
        checks: [{ skill: "persuasion", difficulty: "easy", moral: { die: "d6", weights: { good: 3, grey: 2, evil: 1 } } }],
        nsfw: [{ tags: ["flirt", "drugged"], with: ["saira"], framing: "warm" }, { tags: ["flirt"], with: ["ghost"], framing: "warm" }],
        branches: [{ title: "x", options: [{ path: "heroic", title: "a", alignment: [] }] }],
        art: [{ subject: "saira", kind: "bust", variant: "combat" }, { subject: "ghost", kind: "bust" }],
      }],
    }, "zh-CN");
    expect(sheet.meta.pack_id).toMatch(/^[a-z][a-z0-9_]*$/);
    expect(sheet.meta.level).toBe(5);
    expect(sheet.locations[0]!.id).toBe("dock_side");
    const b = sheet.beats[0]!;
    expect(b.location_ids).toEqual(["dock_side"]);
    expect(b.npc_ids).toEqual(["han"]);
    expect(sheet.npcs[0]!.age).toBe(18);
    expect(sheet.companions[0]!.roles).toEqual(["striker"]);
    expect(b.nsfw).toHaveLength(1);
    expect(b.nsfw[0]!.tags).toEqual(["flirt"]);
    expect(b.branches).toEqual([]);
    expect(b.checks[0]!.moral?.weights).toEqual({ good: 3, grey: 2, evil: 1 });
    expect(b.art).toEqual([{ subject: "saira", kind: "bust", variant: "combat" }]);
    expect(sheet.warnings.join("\n")).toMatch(/age 16 raised to 18/);
    expect(sheet.warnings.join("\n")).toMatch(/drugged/);
  });

  it("refuses replies without beats or locations", () => {
    expect(() => sheetFromReply({ locations: [{ id: "a", name: "A" }], beats: [] }, "en")).toThrow(/no beats/);
  });
});
