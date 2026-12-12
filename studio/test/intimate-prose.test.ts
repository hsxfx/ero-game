import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { screenIntimate, type IntimateScene } from "../src/core/intimate-screen";
import { intimateProseQa, intimateQa } from "../src/export/intimate-qa";
import { packToFiles } from "../src/export/pack-files";
import { collectTextSlots, screenWriterReply } from "../src/generators/writer";
import { runPipeline } from "../src/pipeline/run";

const textOnly: IntimateScene = { kind: "temptation", language: "zh-CN", textOnly: true };
const rules = (t: string, role: Parameters<typeof screenIntimate>[1], scene = textOnly) =>
  screenIntimate(t, role, scene).filter((h) => h.severity === "error").map((h) => h.rule);

const FINE = "后台只点着一盏化妆灯，铜镜里映出绯樱还没卸的眼妆，脂粉味混着没喝完的梅子酒香。她把酒杯递到你唇边，却没松手：「想清楚了？现在还能说不。」你就着她的手喝了一口。她的指尖顺着你的下颌滑到领口，停在那里等你点头；你点了头，她便笑着用脚尖勾上了门，解开胸衣，把你的手覆上她的乳房，另一只手探进你的衣摆，握住你。";

const outline = `# 夜话
pack_id: qa_nights
language: zh-CN
party_size: 2

## [hook] 酒馆
@loc(断桅酒馆:tavern, interior) @companion(葳恩)
@nsfw(temptation; with=葳恩; mechanic=choice; intensity=2; framing=warm)

## [twist] 船坞
@loc(旧船坞:dock, exterior, in=tavern) @npc(妮克丝:nyx, tiefling, broker, age=30)
@nsfw(bargain; with=妮克丝; mechanic=choice; intensity=2; framing=dark)

## [resolution] 天亮
@loc(断桅酒馆:tavern)
`;

describe("intimate-prose QA additions", () => {
  it("fails thin, caption-level prose and passes a scene written out in full", () => {
    expect(rules("绯樱笑着靠近，主动吻上你的唇。烛火摇曳，你们心照不宣地关上了后台的门。", "success")).toEqual(["unclear", "thin"]);
    expect(screenIntimate(FINE, "success", textOnly)).toEqual([]);
  });

  it("needs text-only prose to out-detail a CG caption, and less when the CG is shown", () => {
    const withCg: IntimateScene = { ...textOnly, textOnly: false, caption: "葳恩与主角在潮线边，她裹着主角的斗篷，海水没过膝盖。" };
    const mid = "海水没过膝盖，葳恩裹着你的斗篷，指尖冰凉地扣住你的手腕。她问你冷不冷，你摇头，她就把额头抵在你肩上，低低地笑出了声，解开衣带，赤裸的乳房贴上你的胸口。";
    expect(rules(mid, "success", withCg)).toEqual([]);
    expect(rules(mid, "success")).toEqual(["thin"]);
    expect(rules(withCg.caption!, "success", withCg)).toEqual(expect.arrayContaining(["thin"]));
  });

  it("flags stock metaphors and telling instead of showing", () => {
    expect(rules(`${FINE}她的吻如潮水般涌来，你情不自禁。`, "success")).toContain("cliche");
    expect(rules("她的吻像触电。", "failure")).toEqual(["cliche"]);
    expect(rules(`${FINE}那一夜你们共度良宵。`, "success")).toContain("exposition");
  });

  it("screens model replies for intimate beats, so a hollow candidate falls back", () => {
    const record = { consent: true, outcomes: { success: { text: "draft" } } };
    const slots = collectTextSlots({ record }, "zh-CN");
    expect(screenWriterReply(slots, { "record.outcomes.success.text": FINE }, "zh-CN", { intimate: textOnly })).toEqual([]);
    const bad = screenWriterReply(slots, { "record.outcomes.success.text": "她吻了你，气氛变得暧昧。" }, "zh-CN", { intimate: textOnly });
    expect(bad.join("\n")).toMatch(/intimate thin/);
    expect(bad.join("\n")).toMatch(/intimate exposition/);
  });

  it("fails coy fade-outs, vague success and gutter slang, and passes plain literary wording", () => {
    expect(rules(`${FINE}后来的事，谁也没再提起。`, "success")).toContain("veiled");
    expect(rules(`${FINE}这一夜你们尽了兴。`, "success")).toContain("veiled");
    const coy = FINE.replace("解开胸衣，把你的手覆上她的乳房", "关上了门");
    expect(rules(coy, "success")).toContain("unclear");
    expect(rules(`${FINE}她的小穴已经湿透。`, "success")).toContain("crude");
    expect(rules(FINE, "success")).toEqual([]);
  });

  it("passes stub output and blocks the zh export when two beats share one template", async () => {
    const res = await runPipeline(analyzeOutline(outline), { seed: "1", candidates: 1 });
    expect(res.pack.tables.nsfw_beats.length).toBe(2);
    expect(intimateQa(res.pack)).toEqual([]);
    expect(intimateProseQa(res.pack).errors).toEqual([]);

    const copied = structuredClone(res.pack);
    const [a, b] = copied.tables.nsfw_beats;
    b!.outcomes.success.text = a!.outcomes.success.text;
    const exp = packToFiles(copied);
    expect(exp.report.ok).toBe(false);
    expect(exp.report.errors.join("\n")).toMatch(/success_template/);
  });
});
