// Usage: npm run eval            — compare every fixture with evals/expected/<name>.json
//        npm run eval:update     — rewrite the expected snapshots
import { localize } from "../i18n/messages";
import { fail, L } from "./out";
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { canonicalJson } from "../export/pack-files";
import { evaluateFixture, snapshotOf, type Fixture } from "../eval/harness";
import { campaignSnapshot, evaluateCampaign, type CampaignFixture } from "../eval/campaign";

const ROOT = new URL("../../evals/", import.meta.url).pathname;

export function loadFixtures(root = ROOT): Fixture[] {
  return readdirSync(join(root, "fixtures")).sort().map((name) => {
    const dir = join(root, "fixtures", name);
    const config = JSON.parse(readFileSync(join(dir, "config.json"), "utf8"));
    return {
      name,
      outline: readFileSync(join(dir, "outline.md"), "utf8"),
      config,
      ...(config.llm ? { llm: JSON.parse(readFileSync(join(dir, config.llm.fixture), "utf8")) } : {}),
    };
  });
}

export function loadCampaigns(root = ROOT): CampaignFixture[] {
  const base = join(root, "campaigns");
  if (!existsSync(base)) return [];
  return readdirSync(base).sort().map((name) => ({
    name,
    outline: readFileSync(join(base, name, "outline.md"), "utf8"),
    config: JSON.parse(readFileSync(join(base, name, "config.json"), "utf8")),
  }));
}

async function main() {
  const update = process.argv.includes("--update");
  let failed = 0;
  for (const fx of loadFixtures()) {
    const report = await evaluateFixture(fx);
    const snap = canonicalJson(snapshotOf(report));
    const path = join(ROOT, "expected", `${fx.name}.json`);
    const bad = report.primary.invariants.filter((i) => !i.ok);
    const det = report.deterministic && report.alt_same_shape && report.alt_differs;
    let status = "ok";
    if (update) writeFileSync(path, snap);
    else if (!existsSync(path)) status = L("缺少快照（请运行 eval:update）", "missing snapshot (run eval:update)");
    else if (readFileSync(path, "utf8") !== snap) status = L("快照不一致", "snapshot drift");
    if (bad.length || !det || status !== "ok") failed++;
    console.log(L(`${fx.name}：摘要=${report.primary.digest} ${status === "ok" ? "通过" : status}${det ? "" : " 结果不确定"}`, `${fx.name}: digest=${report.primary.digest} ${status}${det ? "" : " DETERMINISM-FAIL"}`));
    for (const i of bad) console.log(`  ✗ ${i.name}${i.detail ? `${L("：", ": ")}${localize(i.detail)}` : ""}`);
  }
  for (const fx of loadCampaigns()) {
    const report = await evaluateCampaign(fx);
    const snap = canonicalJson(campaignSnapshot(report));
    const path = join(ROOT, "expected", `campaign-${fx.name}.json`);
    const bad = report.invariants.filter((i) => !i.ok);
    let status = "ok";
    if (update) writeFileSync(path, snap);
    else if (!existsSync(path)) status = L("缺少快照（请运行 eval:update）", "missing snapshot (run eval:update)");
    else if (readFileSync(path, "utf8") !== snap) status = L("快照不一致", "snapshot drift");
    if (bad.length || !report.deterministic || status !== "ok") failed++;
    console.log(L(`战役 ${fx.name}：${report.plan.chapters.length} 章 摘要=${report.digests.join(",")} ${status === "ok" ? "通过" : status}${report.deterministic ? "" : " 结果不确定"}`, `campaign ${fx.name}: ${report.plan.chapters.length} chapters digests=${report.digests.join(",")} ${status}${report.deterministic ? "" : " DETERMINISM-FAIL"}`));
    for (const i of bad) console.log(`  ✗ ${i.name}${i.detail ? `${L("：", ": ")}${localize(i.detail)}` : ""}`);
  }
  if (failed) {
    console.error(L(`${failed} 个评测用例未通过`, `${failed} fixture(s) failed`));
    process.exit(1);
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main().catch((e) => fail(e));
}
