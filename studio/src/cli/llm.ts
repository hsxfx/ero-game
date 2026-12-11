// Usage: npm run llm -- <record|rehash|requests> --fixture evals/fixtures/<name>
//   record    call the provider from STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL / STUDIO_LLM_API_KEY and
//             rewrite the fixture's recording (only the primary seed; CI replays it offline)
//   rehash    keep the recorded replies, refresh their prompt hashes after a deliberate prompt change
//   requests  write <fixture>/requests.json: every prompt the run would send (for review or hand-authoring)
import { localize } from "../i18n/messages";
import { fail, L } from "./out";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { evaluateFixture, runFixture, type Fixture } from "../eval/harness";
import { clientFromEnv } from "../llm/openai";
import { emptyFixture, RecordedClient, type LlmFixture } from "../llm/recorded";
import type { LlmClient, LlmRequest } from "../llm/types";
import { arg } from "./fs-pack";

async function main() {
  const mode = process.argv[2];
  const dir = arg("fixture");
  if (!dir || !["record", "rehash", "requests"].includes(mode ?? "")) throw new Error("usage: npm run llm -- <record|rehash|requests> --fixture <dir>");
  const config = JSON.parse(readFileSync(join(dir, "config.json"), "utf8"));
  if (!config.llm) throw new Error(`${dir}/config.json has no "llm" section`);
  const fixturePath = join(dir, config.llm.fixture);
  let recording: LlmFixture;
  try { recording = JSON.parse(readFileSync(fixturePath, "utf8")); } catch { recording = emptyFixture(); }
  const fx: Fixture = { name: dir, outline: readFileSync(join(dir, "outline.md"), "utf8"), config, llm: recording };

  let client: RecordedClient;
  const requests: LlmRequest[] = [];
  if (mode === "record") {
    const inner = clientFromEnv(process.env);
    if (!inner) throw new Error("set STUDIO_LLM_API_KEY (endpoint and model default to xAI; override with STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL)");
    recording = { ...emptyFixture(inner.id), entries: {} };
    fx.llm = recording;
    client = new RecordedClient(recording, { mode: "record", inner });
  } else if (mode === "rehash") {
    client = new RecordedClient(recording, { mode: "rehash" });
  } else {
    const dump: LlmClient = {
      id: "requests",
      async complete(req) {
        requests.push(req);
        const hit = recording.entries[req.key];
        if (!hit) throw new Error(`no recorded reply for ${req.key}`);
        return hit.reply;
      },
    };
    client = new RecordedClient(emptyFixture(), { mode: "record", inner: dump });
  }
  const summary = await runFixture(fx, config.seed, {}, true, client);
  if (mode === "requests") {
    writeFileSync(join(dir, "requests.json"), `${JSON.stringify(requests.map((r) => ({ key: r.key, system: r.system, user: r.user })), null, 2)}\n`);
    console.log(L(`${requests.length} 条请求 → ${join(dir, "requests.json")}`, `${requests.length} requests → ${join(dir, "requests.json")}`));
    return;
  }
  writeFileSync(fixturePath, `${JSON.stringify(recording, null, 2)}\n`);
  console.log(L(`${mode === "record" ? "录制" : "重算哈希"}：${Object.keys(recording.entries).length} 条 → ${fixturePath}`, `${mode}: ${Object.keys(recording.entries).length} entries → ${fixturePath}`));
  const report = await evaluateFixture({ ...fx, llm: recording });
  for (const i of report.primary.invariants.filter((x) => !x.ok)) console.log(`  ✗ ${i.name}${i.detail ? `${L("：", ": ")}${localize(i.detail)}` : ""}`);
  console.log(L(`摘要=${summary.digest} 未通过=${report.primary.stats.llm?.rejected.join(",") || "无"}`, `digest=${summary.digest} rejected=${report.primary.stats.llm?.rejected.join(",") || "none"}`));
}

main().catch((e) => fail(e));
