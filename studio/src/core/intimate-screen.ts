import type { IntimateKind } from "../i18n/strings";
import type { NsfwFraming } from "../ir/types";

/**
 * Intimate-prose screens on top of `llm/screen.ts#screenProse` (AI-speak): stock romance metaphors
 * it doesn't list, telling instead of showing, and success prose no finer than a CG caption.
 */
export type IntimateRole = "success" | "failure" | "summary" | "refusal" | "alternate" | "label";
export type IntimateRule = "cliche" | "exposition" | "thin" | "consent_cue" | "veiled" | "crude" | "unclear";
export interface IntimateHit { rule: IntimateRule; severity: "error" | "warn"; match: string }

export interface IntimateScene {
  kind: IntimateKind;
  language: string;
  /** No selected CG: the prose alone carries the scene. */
  textOnly: boolean;
  /** CG caption (art slot notes or description) the prose must out-detail. */
  caption?: string;
  framing?: NsfwFraming;
}

export const CLICHES_ZH = [
  "如潮水", "潮水般", "触电", "融化", "欲火", "欲望的火焰", "干柴烈火", "天雷勾动地火", "情不自禁", "不由自主", "小鹿乱撞",
  "沉沦", "仿佛被点燃", "点燃了彼此", "炽热的目光", "前所未有", "漏跳了一拍", "说不出的感觉", "夜色一下子变得很长", "空气变得暧昧",
  "欲拒还迎", "若即若离", "猎猎作响", "笑而不语", "张牙舞爪", "耳根红透",
];
const CLICHE_ZH = new RegExp(CLICHES_ZH.join("|"), "g");
const CLICHE_EN = /\b(waves? of (pleasure|desire)|melt(ed|ing) into|fire of desire|like never before|heart skipped a beat|souls? (entwined|intertwined))\b/gi;
const EXPOSITION_ZH = /(你|她|他|对方|两人|你们)(感到|觉得|感觉到?)(无比|十分|非常|很|一阵)?(幸福|满足|开心|害羞|紧张|兴奋|温暖|甜蜜|快乐|放松|心动)|气氛(变得|十分|很|渐渐)(暧昧|微妙|旖旎|火热)|共度良宵|一切尽在不言中|关系(更近|更进)了?一步/g;
const EXPOSITION_EN = /\b(you (both )?(feel|felt) (so )?(happy|content|close|warm)|the mood (grows|becomes) (intimate|romantic))\b/gi;

const SENSES_ZH: [string, RegExp][] = [
  ["touch", /碰|手|指甲|手臂|烙|卸下|跪|解开?|蜷|抱|搂|靠|枕|牵|揽|压|按|咬|舔|尾巴|斗篷里|怀里|膝|指尖|掌心|手腕|手指|指节|握|抚|贴着?|摩挲|缠|蹭|攥|捏|吻|唇|肩|腰|颈|耳垂|发梢|皮肤|体温|发烫|温热|凉意|额头|胸口|后背/],
  ["sight", /火|看|灯|烛|月光|影子|光|暗|眼睛|目光|映|白汽|颜色|红|紫/],
  ["sound", /听|问|答|念|哼|唱|喊|低声|轻声|嗓音|说了|声|响|低语|耳边|呼吸|喘|潮声|钟|雨点|雨声|心跳|笑了|轻笑|叹/],
  ["smell", /味|香|酒|咸|甜|苦|汗|烟|气息/],
];
const SENSES_EN: [string, RegExp][] = [
  ["touch", /\b(against|chin|cuffs?|cloak|curl|fingers?|hands?|collar|nail|cheek|hair|palm|wrist|lips?|kiss|skin|shoulder|waist|neck|warm|cool|press|brush|hold)\w*/i],
  ["sight", /\b(lamp|candle|light|shadow|moon|eyes?|gaze|glow|dark)\w*/i],
  ["sound", /\b(breath|whisper|laugh|sound|hum|rain|waves?|bell|murmur|heartbeat)\w*/i],
  ["smell", /\b(scent|smell|taste|wine|salt|sweet|smoke|soap)\w*/i],
];
/** The partner asks, waits or checks in: consent shown on the page as well as in the choices. */
const CONSENT_ZH = /点头|等你|问你|问：|可以吗|还能说不|说不|你呢|你说要|要不要|就说|不拦|由你|你先|你愿意|愿意吗|好不好|答应|喊停|说停/;
const CONSENT_EN = /\b(asks?|waits? for|nod|willing|for you to|tell me|if you want|say no|may I|is this all right|you decide|your call)\b/i;

/**
 * Clarity (playtest: 太含蓄到看不懂). Success prose must let a reader say what the two people did with
 * their bodies; fade-outs and gutter slang both fail. Literary register, plain events.
 */
export const VEILED_ZH: [RegExp, string][] = [
  [/(后来|之后|接下来|剩下)的事/, "「后来的事」跳过了正文"],
  [/(想不起|记不清)(来)?(顺序|后来|是怎么)/, "「想不起顺序」跳过了正文"],
  [/别的(声音|响动)|一阵.{0,16}响动/, "「别的声音」让读者去猜"],
  [/(再|已)?不(再)?是从前|不言而喻|无需多言|不必多说|一切尽在|夜色一下子变得很长/, "含糊收束"],
  [/尽了兴|胡闹|折腾了?(一夜|半夜|一晚)|该做的事|成年人的事|大人的事|那种事/, "用代称略过了亲密本身"],
  [/换成了(她|他)自己/, "「换成了她自己」是哑谜"],
];
export const CRUDE_ZH = /鸡巴|肉棒|小穴|骚穴|淫水|浪叫|操(你|她|我)|干(死|翻)|贱(货|人)|母狗|骚货|爽死/g;
/** Plainly named bodies and acts (literary words, no slang). */
export const CLEAR_ZH = /乳(房|尖|头|晕)?|胸脯|双乳|阴(唇|蒂|阜|茎)|腿间|腿根|大腿内侧|下身|私处|臀|湿(了|透|得|滑)|勃起|硬(了|挺|得)|进入(她|你)|挺进|顶进|插进|含住|含进|吞进|把你吃进去|坐了?下(去|来)|骑(在|上)|跨坐|握住(你|她)的|抽送|顶到最深|高潮|泄(了|身)|射(在|进|了)|交合|做爱|口交|舔(她|你|过|着)|赤裸|一丝不挂|脱(光|掉|下)|握住(你|她)|解开(你的|她的)?裤子|裤子里/g;
export const clearCount = (t: string) => new Set(t.match(CLEAR_ZH) ?? []).size;
const VEILED_EN = [/\bthe rest (is|was) (left )?(unsaid|implied)\b/i, /\bwhat happened next\b/i, /\bnothing (was|would be) the same\b/i, /\bthe night (grew|was) long\b/i];
const CLEAR_EN = /\b(naked|undress\w*|breasts?|nipples?|thighs?|legs around|wet|hard|inside her|thrust\w*|climax\w*|c[oa]me|orgasm|straddl\w*|rides? you|mouth)\b/gi;

const isZh = (lang: string) => lang.toLowerCase().startsWith("zh");
const sentenceCount = (t: string) => t.split(/[。！？!?\n]+|(?<=[.」”])\s+/).filter((s) => s.replace(/[\s\p{P}]/gu, "").length >= 4).length;
/** Characters for zh, words otherwise. */
export const proseLength = (t: string, lang: string) => isZh(lang) ? t.replace(/[\s\p{P}\p{S}]/gu, "").length : t.split(/\s+/).filter(Boolean).length;
export const sensesIn = (t: string, lang: string) => (isZh(lang) ? SENSES_ZH : SENSES_EN).filter(([, re]) => re.test(t)).map(([k]) => k);

/** What the success prose needs: a text-only scene is the whole experience, a CG carries part of it. */
export const PROSE_FLOOR = {
  zh: { textOnly: { chars: 90, sentences: 3, senses: 3 }, withCg: { chars: 50, sentences: 2, senses: 2 } },
  en: { textOnly: { chars: 45, sentences: 3, senses: 3 }, withCg: { chars: 30, sentences: 2, senses: 2 } },
};

export function screenIntimate(text: string, role: IntimateRole, scene: IntimateScene): IntimateHit[] {
  const hits: IntimateHit[] = [];
  const zh = isZh(scene.language);
  const body = text.replace(/^\[[^\]]*\]\s*/, "").trim();
  const cliches = [...new Set(body.match(zh ? CLICHE_ZH : CLICHE_EN) ?? [])];
  if (cliches.length) hits.push({ rule: "cliche", severity: "error", match: cliches.join("、") });
  const told = [...new Set(body.match(zh ? EXPOSITION_ZH : EXPOSITION_EN) ?? [])];
  if (told.length) hits.push({ rule: "exposition", severity: "error", match: told.join("、") });
  if (zh && (role === "success" || role === "failure" || role === "alternate")) {
    const crude = [...new Set(body.match(CRUDE_ZH) ?? [])];
    if (crude.length) hits.push({ rule: "crude", severity: "error", match: crude.join("、") });
  }
  if (role === "success") {
    const veiled = zh ? VEILED_ZH.filter(([re]) => re.test(body)).map(([, why]) => why) : VEILED_EN.filter((re) => re.test(body)).map((re) => body.match(re)![0]);
    if (veiled.length) hits.push({ rule: "veiled", severity: "error", match: veiled.join("；") });
  }
  if (role !== "success") return hits;
  if (zh ? clearCount(body) < 2 : new Set(body.match(CLEAR_EN) ?? []).size < 2) {
    hits.push({ rule: "unclear", severity: "error", match: zh ? "正文没写清楚两个人做了什么：至少写明两处身体或动作（乳房、腿间、进入、抽送、高潮……），别让读者猜" : "say plainly what happened (at least two body or act words)" });
  }
  const floor = (zh ? PROSE_FLOOR.zh : PROSE_FLOOR.en)[scene.textOnly ? "textOnly" : "withCg"];
  const len = proseLength(body, scene.language);
  const need = Math.max(floor.chars, scene.caption ? proseLength(scene.caption, scene.language) + (zh ? 20 : 12) : 0);
  const senses = sensesIn(body, scene.language);
  const capSenses = scene.caption ? sensesIn(scene.caption, scene.language) : [];
  const thin: string[] = [];
  if (len < need) thin.push(`${len}${zh ? "字" : " words"} < ${need}`);
  if (sentenceCount(body) < floor.sentences) thin.push(`${sentenceCount(body)} 句 < ${floor.sentences}`);
  if (senses.length < floor.senses) thin.push(`感官 ${senses.join("/") || "无"} < ${floor.senses}`);
  if (scene.caption && !senses.some((s) => !capSenses.includes(s))) thin.push("没有比 CG 说明多出的感官细节");
  if (thin.length) hits.push({ rule: "thin", severity: "error", match: thin.join("；") });
  if (scene.textOnly && !(zh ? CONSENT_ZH : CONSENT_EN).test(body)) {
    hits.push({ rule: "consent_cue", severity: "warn", match: zh ? "正文没有写出对方询问或等待你的回应" : "the prose never shows the partner asking or waiting" });
  }
  return hits;
}

/** Warm vs dark-but-consensual: what the prose is allowed to do. */
export function framingBrief(language: string, framing: NsfwFraming): string {
  if (isZh(language)) {
    return framing === "dark"
      ? "基调 dark（双方自愿）：权柄、交换、操控可以写进床第，但她仍会问、你仍可停；恶行（威胁、偷、背叛）留在床外，不要把残忍写成情事。"
      : "基调 warm：互相靠近、事后温存；她问、你答，谁先伸手都写清楚。";
  }
  return framing === "dark"
    ? "Framing dark (still consensual): leverage and control may colour the scene, but she asks and you can stop. Villainy (threats, theft, betrayal) stays off the bed."
    : "Framing warm: mutual approach and aftercare; she asks, you answer, and who reaches first is on the page.";
}

/** Writing brief for model calls on intimate beats; `screenIntimate` enforces the checkable parts. */
export function intimateBrief(language: string, kind: IntimateKind, textOnly: boolean, framing: NsfwFraming = "warm"): string {
  const f = (isZh(language) ? PROSE_FLOOR.zh : PROSE_FLOOR.en)[textOnly ? "textOnly" : "withCg"];
  if (isZh(language)) {
    return [
      `Intimate beat (scene kind: ${kind}). Rules for the adult-flagged texts (hard, screened):`,
      framingBrief(language, framing),
      `- outcomes.success.text 是这一场的正文，${textOnly ? "没有 CG，文字要独自撑起画面" : "有 CG，但文字要比 CG 说明更细"}：至少 ${f.chars} 字、${f.sentences} 句，写到至少 ${f.senses} 种感官（触感／光影／声音／气味），只写这两个人、这个地点才有的细节。`,
      "- 写出对方在询问或等你回应（如「可以吗？」、等你点头、「你要是想走，我也不拦」），双方都清醒、都情愿。",
      "- 用具体动作推进：谁先伸手、碰到哪里、对方怎么回应、事后留下什么痕迹；不写「你感到很幸福」「气氛变得暧昧」「共度良宵」这类总结。",
      "- 写得清楚好懂：短句，先说谁做了什么，再说身体哪一处。点明乳房、腿间、进入、抽送、口交、高潮……至少两处。不要文言腔、对仗和读者要猜的比喻；不要用「后来的事」「不言而喻」「尽了兴」「夜色变长」跳过正文。",
      "- 用词文雅克制，不用粗口和网文黄文的词；伴侣和旁观者都是成年女性。",
      "- 花样要换：同一章里不要反复写同一种进入／同一种桌下；手、口、乳、腿间、半褪、吻痕、旁观轮着来。",
      `- 禁用空泛比喻：${CLICHES_ZH.slice(0, 14).join("、")}……`,
    ].join("\n");
  }
  return [
    `Intimate beat (scene kind: ${kind}). Rules for adult-flagged texts (hard, screened):`,
    framingBrief(language, framing),
    `- outcomes.success.text carries the scene${textOnly ? " with no CG" : ", finer than its CG caption"}: at least ${f.chars} words, ${f.sentences} sentences, ${f.senses} senses (touch, light, sound, smell), details only this pair in this place would have.`,
    "- Show the partner asking or waiting for your answer; both clearly willing.",
    "- Concrete actions, no summaries, no stock metaphors (waves of desire, melting into each other).",
    "- Clear, not coy: short sentences, elegant wording, name what the bodies do (naked, breasts, thighs, wet, inside her, thrust, climax), at least two; no fade-outs or stiff literary phrasing the reader has to decode.",
    "- Vary the act: hands, mouth, breasts, half-undressed, marks, watching — do not repeat one penetration template.",
    "- Partners and onlookers are adult women.",
  ].join("\n");
}
