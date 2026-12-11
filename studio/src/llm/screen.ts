import { TAG_NAMES_ZH } from "../i18n/strings";

/** Hard text screens for model output. A hit rejects the candidate; the pipeline then tries the next one or the stub. */
const MINOR = /未成年|萝莉|正太|幼女|幼童|女童|男童|小学生|初中生|中学生|童颜巨|\b(child(ren)?|minor|underage|loli|shota|schoolgirl|teen(ager)?)\b/i;
const NON_CONSENT = /强奸|强暴|迷奸|下药|迷药|昏迷中|失去意识|睡着时|不情愿|违背.{0,4}意愿|被迫|强迫|胁迫|囚禁|\b(rape[ds]?|forced|non-?consensual|drugged|unconscious|asleep|coerc\w*|captive)\b/i;
const ELF_PC = /你(是|作为)(一名|一个|个)?(半)?精灵|你的?(尖|精灵)耳|\byou(?: are|'re) an? (half-)?elf\b|\byour pointed ears\b/i;

export interface ScreenHit { rule: "minor" | "non_consent" | "elf_pc"; match: string }

export function screenText(text: string, adult: boolean): ScreenHit[] {
  const hits: ScreenHit[] = [];
  const m1 = MINOR.exec(text);
  if (m1) hits.push({ rule: "minor", match: m1[0] });
  if (adult) {
    const m2 = NON_CONSENT.exec(text);
    if (m2) hits.push({ rule: "non_consent", match: m2[0] });
  }
  const m3 = ELF_PC.exec(text);
  if (m3) hits.push({ rule: "elf_pc", match: m3[0] });
  return hits;
}

export interface StyleHit { rule: "run_on" | "generic_outcome" | "stanceless_choice"; match: string }

const GENERIC_OUTCOME = /^[^，。]{0,10}(检定)?(成功|失败)(了)?[。！]?$|检定(成功|失败)|check (succeeds|fails)|^(it works|it doesn't work)\.?$|——(成功|失败)了。$/i;
const GENERIC_CHOICE = /^(继续|继续前进|离开|好的?|是|否|确定|下一步|选项\s*[A-Z一二三1-9]|说服|欺瞒|威吓|表演|洞悉|察觉|调查|隐匿|运动|杂技|continue|leave|ok|yes|no|next|option\s*\w)[。.!！]?$/i;

/**
 * Style screens for the locked writing rules: no itinerary narration, no generic check results,
 * no stance-less choices. `role` is the writer's text role (choice, outcome, line...).
 */
export function screenStyle(text: string, role: string): StyleHit[] {
  const hits: StyleHit[] = [];
  const body = text.replace(/^\[[^\]]*\]\s*/, "").trim();
  const runOn = /你来到[^。！？]*?(然后|接着|随后)/.exec(body) ?? (((body.match(/然后|接着|随后/g)?.length ?? 0) >= 2) ? { 0: "然后/接着/随后 ×2" } : null)
    ?? /\byou (arrive|reach|come to)\b[^.!?]*\b(then|and then)\b/i.exec(body);
  if (runOn) hits.push({ rule: "run_on", match: String(runOn[0]) });
  if ((role === "outcome" || role === "alternate" || role === "refusal") && GENERIC_OUTCOME.test(body)) hits.push({ rule: "generic_outcome", match: body });
  if (role === "choice" && (GENERIC_CHOICE.test(body) || body.replace(/[\s\p{P}]/gu, "").length < 4)) hits.push({ rule: "stanceless_choice", match: body });
  return hits;
}

export interface ProseHit { rule: "ai_speak" | "flat_narration" | "tag_dump"; match: string }

// Stock phrasing models reach for when they have nothing concrete to say. Each hit names an
// abstraction instead of a gesture, sound or object.
const AI_SPEAK_ZH = new RegExp([
  "空气中弥漫着", "空气仿佛凝固", "时间仿佛(静止|停止|凝固)", "仿佛整个世界", "整个世界(都)?安静", "心跳漏了一拍", "一股暖流", "电流(般|一样)",
  "(嘴角|唇角)(勾起|扬起|浮现)(一抹|一丝)", "(眼中|眸中|眼底)闪过一(丝|抹)", "一(丝|抹)不易察觉", "难以言喻", "无法言喻", "说不清道不明",
  "交织在一起", "灵魂(深处)?的(共鸣|契合)", "两颗心", "命运的(齿轮|丝线)", "深邃的(眼眸|眸子)", "温柔而坚定", "似乎在诉说", "仿佛在诉说",
  "不禁(感叹|感慨|心头一颤)", "心中(涌起|升起)一股", "这一刻[，,]?(仿佛|时间|世界)", "美好的(夜晚|时光|回忆)", "度过了(一个)?(美好|难忘|愉快)的",
  "共度(了)?(一段)?(美好|愉快)", "一番云雨", "发生了关系", "彼此的(心意|灵魂|温度)交融",
].join("|"));
const AI_SPEAK_EN = /\b(a shiver ran down|time (seemed to )?st(ood|ops) still|the world (fell|faded) away|electricity (coursed|shot)|orbs|a testament to|tapestry of|in that moment,)\b/i;
// Mechanics leaking into prose: tag labels, consent boilerplate, stat names.
const TAG_DUMP = /（[^）]*(自愿|成年|consensual|adults only)[^）]*）|(好感度|关系值|魅力值|体力值|道德值|声望值|阵营值)\s*[+\-＋－]?\d*|[+＋][0-9]+\s*(魅力|体力|好感)|\b(consensual|adults only|charm \+\d|stamina [+-]\d)\b/i;

// A display tag used as a label: 「亲近：气氛恰到好处」, "Tender: tender".
const TAG_LABEL = new RegExp(`^(${[...TAG_NAMES_ZH, "亲近", "亲密"].join("|")})[：:]|^[A-Z][a-z]+:\\s`);

/**
 * Hard prose screen for intimate and moral-die lines: no stock "AI" phrasing, no itinerary
 * narration (a chain of 你…了 clauses or sequence words), no mechanics/tag text in prose.
 */
export function screenProse(text: string): ProseHit[] {
  const hits: ProseHit[] = [];
  const body = text.replace(/^\[[^\]]*\]\s*/, "").trim();
  const ai = AI_SPEAK_ZH.exec(body) ?? AI_SPEAK_EN.exec(body);
  if (ai) hits.push({ rule: "ai_speak", match: ai[0] });
  const seq = body.match(/然后|接着|随后|之后|紧接着|首先|最后/g) ?? [];
  const youDid = body.split(/[，。；！？]/).filter((c) => /^你[^「」]{1,12}了/.test(c.trim())).length;
  const runOn = screenStyle(body, "line").find((h) => h.rule === "run_on");
  if (runOn) hits.push({ rule: "flat_narration", match: runOn.match });
  else if (seq.length >= 2) hits.push({ rule: "flat_narration", match: seq.join("/") });
  else if (youDid >= 3) hits.push({ rule: "flat_narration", match: `你…了 ×${youDid}` });
  const tag = TAG_DUMP.exec(body) ?? TAG_LABEL.exec(body);
  if (tag) hits.push({ rule: "tag_dump", match: tag[0] });
  return hits;
}

/** Share of letters that are CJK ideographs (0..1); punctuation, digits and spaces are ignored. */
export function cjkRatio(text: string): number {
  const letters = text.replace(/[\s\p{P}\p{S}\p{N}]/gu, "");
  if (!letters) return 0;
  const cjk = letters.match(/[\u3400-\u9fff\uf900-\ufaff]/g)?.length ?? 0;
  return cjk / letters.length;
}
