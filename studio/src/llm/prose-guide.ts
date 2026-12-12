import { CLICHES_ZH } from "../core/intimate-screen";

/**
 * Negative guidance for model prompts, plus the screen for tools/prose-qa/intimate.mjs's AI-speak
 * list. The phrases are the ones the screens reject (llm/screen.ts#screenProse,
 * core/intimate-screen.ts, tools/prose-qa); test/prose-guide.test.ts keeps them in sync.
 */

/** tools/prose-qa/intimate.mjs#AI_SPEAK, same patterns and reasons. */
export const PROSE_QA_ZH: [RegExp, string][] = [
  [/仿佛有?一股电流|电流般|过电一般/, "「电流」套话"],
  [/心跳漏了?一拍|心脏漏跳/, "「心跳漏一拍」套话"],
  [/空气中弥漫着|空气(仿佛|似乎)?凝固/, "「空气弥漫/凝固」套话"],
  [/难以言喻|无法言喻|无法用言语|言语无法形容/, "「难以言喻」是在回避描写"],
  [/灵魂(深处|交融|契合|共鸣)|彼此的灵魂/, "「灵魂」抽象化"],
  [/交织在一起|融为一体|合二为一/, "「交织/融为一体」套话"],
  [/时间(仿佛|似乎)?(静止|停止|凝固)|这一刻.{0,6}(永恒|静止)/, "「时间静止」套话"],
  [/身体深处(涌起|升起)|一股暖流|心中(涌起|泛起)一[阵股]/, "「涌起一股」套话"],
  [/情不自禁地|不由自主地|不由得/, "「情不自禁」替代了具体动作"],
  [/嘴角(勾起|扬起|上扬)一抹|一抹(弧度|笑意|红晕)/, "「一抹」网文腔"],
  [/眼中闪烁着|眸中|眸子里/, "「眼中闪烁」网文腔"],
  [/致命的(诱惑|吸引)|欲望的火焰|炙热的目光|无尽的(渴望|欲望)/, "堆砌的大词"],
  [/前所未有的(感觉|快感|体验)|极致的(快感|欢愉)|一波又一波|浪潮般/, "空泛的强度词"],
  [/温柔而坚定|既.{1,6}又.{1,6}的(感觉|情绪)/, "「温柔而坚定」式对仗套话"],
];

export interface ProseQaHit { rule: "prose_qa"; match: string; why: string }

export function screenProseQa(text: string): ProseQaHit[] {
  const out: ProseQaHit[] = [];
  for (const [re, why] of PROSE_QA_ZH) {
    const m = re.exec(text);
    if (m) out.push({ rule: "prose_qa", match: m[0], why });
  }
  return out;
}

/** Banned phrasing as the model should read it: grouped, concrete examples, no regex. */
export const BANNED_ZH: { group: string; phrases: string[] }[] = [
  { group: "空泛比喻", phrases: ["仿佛一股电流", "电流般", "如潮水", "潮水般", "浪潮般", "一波又一波", "融化", "触电", "欲火", "欲望的火焰", "干柴烈火", "天雷勾动地火", "仿佛被点燃", "点燃了彼此"] },
  { group: "网文腔", phrases: ["空气中弥漫着", "空气仿佛凝固", "时间仿佛静止", "这一刻仿佛永恒", "心跳漏了一拍", "漏跳了一拍", "嘴角勾起一抹", "一抹红晕", "眼中闪过一丝", "眼中闪烁着", "眸中", "深邃的眼眸", "温柔而坚定", "似乎在诉说"] },
  { group: "抽象大词", phrases: ["灵魂深处", "灵魂的共鸣", "两颗心", "命运的齿轮", "交织在一起", "融为一体", "合二为一", "致命的诱惑", "炽热的目光", "无尽的渴望", "前所未有的感觉", "极致的快感", "难以言喻", "无法用言语形容", "说不出的感觉"] },
  { group: "用感受代替动作", phrases: ["情不自禁地", "不由自主地", "不由得", "小鹿乱撞", "沉沦", "一股暖流", "心中涌起一股", "不禁感叹"] },
  { group: "总结式交代", phrases: ["你感到很幸福", "气氛变得暧昧", "空气变得暧昧", "共度良宵", "度过了美好的夜晚", "美好的时光", "一番云雨", "发生了关系", "一切尽在不言中", "夜色一下子变得很长", "关系更进一步"] },
  { group: "含蓄到看不懂", phrases: ["后来的事", "想不起顺序", "尽了兴", "胡闹", "一夜过去", "这件事就这样", "那种事", "心照不宣地关上"] },
];

/** Bad → good pairs; the good side is the target register (specific, sensory, the partner asks). */
export const EXEMPLARS_ZH: { bad: string; good: string }[] = [
  {
    bad: "她靠近你，空气中弥漫着暧昧的气息，一股电流传遍你的全身，你们度过了美好的夜晚。",
    good: "她把油灯拧暗了一格，灯芯噼啪响了一声。「手给我。」她把你的手按在腰侧系带上：「你点头，我就不停。」你点了头。她解开银链，把薄纱褪到脚踝，抬起一条腿勾住你的腰，扶着你一点一点进入她。铃铛随着你每一次挺进响一下。",
  },
  {
    bad: "她的眼中闪烁着温柔而坚定的光芒，你情不自禁地吻了上去，仿佛时间都静止了。后来的事，你想不起顺序。",
    good: "雨点敲着窗棂。她用指节碰了碰你的下巴，问你冷不冷；你说不冷，她就把半湿的斗篷甩到椅背上，跨坐上来，腿间已经湿了，自己坐下去把你吃进去，凉凉的鼻尖还抵着你的颈侧。",
  },
  {
    bad: "你们心照不宣，一切尽在不言中，关系更进一步。一夜过去，尽了兴。",
    good: "她高潮时没有叫，只把指甲扣进你的后背，整个人绷紧、发抖，再软下来；你又抽送了几下，射在她体内。天快亮时她先醒了，赤脚去倒水，把杯沿递到你唇边：「下回轮到你倒。」",
  },
];

const EN_BANNED = ["waves of pleasure", "electricity coursed", "time stood still", "melting into each other", "the world fell away", "souls entwined", "a shiver ran down", "heart skipped a beat", "orbs", "tapestry of", "you both felt so happy"];

/** System-prompt block: what not to write, how to write it instead, and a few exemplars. */
export function proseGuide(language: string): string {
  if (!language.toLowerCase().startsWith("zh")) {
    return [
      "Banned phrasing (screened; a hit sends the line back for a rewrite):",
      `- ${EN_BANNED.join("; ")}.`,
      "- Replace each with a gesture, a sound, a smell or an object that only this pair in this place would have.",
    ].join("\n");
  }
  return [
    "禁用套话（会被逐句筛查，命中就退回重写）：",
    ...BANNED_ZH.map((g) => `- ${g.group}：${g.phrases.join("、")}`),
    "- 也不要用「然后……然后」「你来到……接着」写流水账，不要写「检定成功」这类空结果。",
    "改写方法：把抽象词换成这两个人、这个地点才有的动作、声音、气味或物件；感受由动作带出来，不要直接说出来。",
    "示例（差 → 好）：",
    ...EXEMPLARS_ZH.map((e) => `- 差：${e.bad}\n  好：${e.good}`),
  ].join("\n");
}

/** One-line fix instruction for a screen rule, used when a reply is sent back for a rewrite. */
export function fixHint(rule: string, language: string): string {
  const zh = language.toLowerCase().startsWith("zh");
  const hints: Record<string, [string, string]> = {
    ai_speak: ["删掉套话，换成具体动作、声音或物件", "replace the stock phrase with a concrete gesture, sound or object"],
    prose_qa: ["删掉套话，换成具体动作、声音或物件", "replace the stock phrase with a concrete gesture, sound or object"],
    flat_narration: ["不要按时间顺序罗列动作，挑一个瞬间写细", "don't list actions in order; pick one moment and render it"],
    tag_dump: ["正文里不要出现数值或标签", "no stats or tags in prose"],
    run_on: ["拆掉「你来到……然后」式流水句", "break up the itinerary sentence"],
    generic_outcome: ["写清楚具体后果，不写「成功/失败」", "state the concrete consequence, not success/failure"],
    stanceless_choice: ["选项以动词开头并带立场", "start the choice with a verb and give it a stance"],
    cliche: [`删掉空泛比喻（${CLICHES_ZH.slice(0, 4).join("、")}……），写具体的触感或声音`, "cut the stock metaphor; write a specific touch or sound"],
    exposition: ["不要总结感受或关系，用动作和对白呈现", "don't summarise feelings; show them through action and dialogue"],
    veiled: ["别含糊跳过：直接写清两个人的身体做了什么（乳房、腿间、进入、抽送、高潮……）", "no fade-out: say plainly what the bodies did"],
    unclear: ["写清楚：至少点明两处身体或动作（乳房、腿间、进入、抽送、高潮……），别让读者猜", "be clear: name at least two bodies or acts"],
    clear: ["写清楚：至少点明两处身体或动作（乳房、腿间、进入、抽送、高潮……），别让读者猜", "be clear: name at least two bodies or acts"],
    crude: ["换成文雅的说法，不用粗口和网文黄文词", "replace slang with literary wording"],
    thin: ["正文太薄：加长，写到更多感官（触感／光影／声音／气味），并写出对方询问或等你回应", "too thin: longer, more senses, show the partner asking"],
    missing: ["补上这一条", "write this text"],
    chars: ["缩短到限制以内", "shorten it to the limit"],
    "not zh": ["全部用简体中文", "write it in the target language"],
  };
  const key = Object.keys(hints).find((k) => rule.startsWith(k));
  return key ? hints[key]![zh ? 0 : 1] : zh ? "按规则改写" : "rewrite to the rules";
}
