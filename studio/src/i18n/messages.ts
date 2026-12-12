/**
 * Language of the Studio's own UI and CLI output (not of the pack being written). zh-CN by default;
 * English through `--lang en`, `STUDIO_LANG=en` or `?lang=en` in the web UI.
 *
 * Generators, validators and reports keep their messages as stable English text (tests, recordings and
 * eval snapshots match on it). `localize` turns a message into Chinese where it is shown: prefix rules
 * first ("error runtime", "qa:", "studio <code>"), then whole-message templates, then a "path: message"
 * split that keeps the path and translates the rest. test/ui-i18n.test.ts fails on any template left in
 * English.
 */
export type UiLang = "zh-CN" | "en";

let current: UiLang = "zh-CN";

export function setUiLang(lang: string | undefined): UiLang {
  current = lang && /^en/i.test(lang) ? "en" : "zh-CN";
  return current;
}
export const uiLang = (): UiLang => current;

/** Literal UI/CLI text with its English counterpart. */
export const L = (zh: string, en: string): string => (current === "en" ? en : zh);

/** Rule names the screens and QA report, as a reader understands them. */
export const RULE_ZH: Record<string, string> = {
  ai_speak: "AI 套话", prose_qa: "AI 套话", flat_narration: "流水账", tag_dump: "正文露出数值或标签", run_on: "流水句",
  generic_outcome: "空泛结果", stanceless_choice: "选项没有立场", thin: "正文太薄", cliche: "空泛比喻", exposition: "总结式交代",
  consent_cue: "正文缺少征询", veiled: "含糊带过", crude: "粗口", unclear: "没写清楚", clear: "动作写不清", male_partner: "男性恋爱对象", name_repeat: "名字重复", success_template: "正文模板重复", templated_exit: "退出选项模板化",
  alternate_mismatch: "替代选项与场景不符", minor: "疑似未成年", non_consent: "非自愿内容", elf_pc: "主角写成了精灵",
  missing: "缺少文本", chars: "超出长度",
};

const DIFF_ZH: Record<string, string> = { tutorial: "教学", easy: "简单", medium: "中等", hard: "困难", deadly: "致命", trivial: "过易" };
export const zhDiff = (d: string) => DIFF_ZH[d] ?? d;
const zhRule = (r: string) => (RULE_ZH[r] ? `${RULE_ZH[r]}（${r}）` : r);

type Rule = [RegExp, (m: RegExpMatchArray) => string];
const r = (re: RegExp, f: (m: RegExpMatchArray) => string): Rule => [re, f];

/** Whole-message templates (after any prefix is removed). Order matters: specific before general. */
const TEMPLATES: Rule[] = [
  // ---- female-only romance and intimate clarity ----
  r(/^Beat "(.+)": @nsfw partner "(.+)" is a man; intimate scenes are female-only, partner dropped\.$/, (m) => `节拍「${m[1]}」：@nsfw 伴侣「${m[2]}」是男性；亲密场景只限女性，已去掉该伴侣。`),
  r(/^Beat "(.+)": @spice observer "(.+)" is a man; intimate scenes are female-only, observer dropped\.$/, (m) => `节拍「${m[1]}」：@spice 旁观者「${m[2]}」是男性；亲密场景只限女性，已去掉该旁观者。`),
  r(/^"(.+)" is a man; intimate beats are female-only$/, (m) => `「${m[1]}」是男性；亲密场景只限女性`),
  r(/^can't tell whether "(.+)" is a woman; set pronouns "she\/her"$/, (m) => `无法判断「${m[1]}」是否为女性；请把人称代词字段设为 "she/her"`),
  r(/^observer "(.+)" is a man; only women knowingly watch an intimate scene$/, (m) => `旁观者「${m[1]}」是男性；只有女性可以知情旁观亲密场景`),
  r(/^(.+): participant (.+) is a man; intimate scenes are female-only$/, (m) => `${m[1]}：参与者 ${m[2]} 是男性；亲密场景只限女性`),
  r(/^"(.+)" is a man; party companions must be beautiful girls$/, (m) => `「${m[1]}」是男性；队伍同伴必须是美少女`),
  r(/^"(.+)" needs pronouns "she\/her"; party companions must be beautiful girls$/, (m) => `「${m[1]}」需要人称代词 "she/her"；队伍同伴必须是美少女`),
  r(/^Companion "(.+)" is a man; party companions must be beautiful girls\.$/, (m) => `同伴「${m[1]}」是男性；队伍同伴必须是美少女。`),
  r(/^party companions must be beautiful girls \(sex female\)$/, () => "队伍同伴必须是美少女（性别为女性）"),
  r(/^say plainly what happened \(at least two body or act words\)$/, () => "请直接写清发生了什么（至少两个身体或动作词）"),
  r(/^正文没写清楚两个人做了什么：至少写明两处身体或动作（乳房、腿间、进入、抽送、高潮……），别让读者猜$/, () => "正文没写清楚两个人做了什么：至少写明两处身体或动作（乳房、腿间、进入、抽送、高潮……），别让读者猜"),
  // ---- runtime validator (pack_validator.gd port) ----
  r(/^unsupported schema_version (.+)$/, (m) => `不支持的 schema_version ${m[1]}`),
  r(/^adult_only must be true$/, () => "adult_only 必须为 true"),
  r(/^invalid die (.+)$/, (m) => `骰子写法无效：${m[1]}`),
  r(/^duplicate id '(.+)'$/, (m) => `id 重复：'${m[1]}'`),
  r(/^moral table must be a non-empty array of bands$/, () => "道德表必须是非空的区间数组"),
  r(/^band min > max$/, () => "区间下限大于上限"),
  r(/^kind must be one of (.+)$/, (m) => `kind 只能是 ${m[1]}`),
  r(/^all characters must be adults \(age >= 18\)$/, () => "所有角色都必须是成年人（年龄 ≥ 18）"),
  r(/^PC ancestry must be human or tiefling_bloodline$/, () => "主角血统只能是 human 或 tiefling_bloodline"),
  r(/^PC appearance must be 'human'$/, () => "主角外貌必须是 'human'"),
  r(/^missing ability (.+)$/, (m) => `缺少属性 ${m[1]}`),
  r(/^ability (.+) out of range$/, (m) => `属性 ${m[1]} 超出范围`),
  r(/^hp must be > 0$/, () => "hp 必须大于 0"),
  r(/^unknown skill (.+)$/, (m) => `未知技能 ${m[1]}`),
  r(/^unknown faction (.+)$/, (m) => `未知阵营 ${m[1]}`),
  r(/^values axis (.+) unknown$/, (m) => `未知价值轴 ${m[1]}`),
  r(/^attack (.+) missing damage$/, (m) => `攻击 ${m[1]} 缺少伤害`),
  r(/^pack needs at least one kind=pc$/, () => "内容包至少需要一个 kind=pc 的角色"),
  r(/^unknown character (.+)$/, (m) => `未知角色 ${m[1]}`),
  r(/^(.+) is not a companion$/, (m) => `${m[1]} 不是同伴`),
  r(/^unknown item (.+)$/, (m) => `未知物品 ${m[1]}`),
  r(/^unknown chapter (.+)$/, (m) => `未知章节 ${m[1]}`),
  r(/^next (.+) missing$/, (m) => `下一节点 ${m[1]} 不存在`),
  r(/^unknown alignment axis (.+)$/, (m) => `未知阵营轴 ${m[1]}`),
  r(/^(\w+) needs group$/, (m) => `${m[1]} 需要 group`),
  r(/^unknown npc (.+)$/, (m) => `未知 NPC ${m[1]}`),
  r(/^seen node (.+) missing$/, (m) => `seen 引用的节点 ${m[1]} 不存在`),
  r(/^exclusive effect needs group$/, () => "exclusive 效果需要 group"),
  r(/^modifier needs key$/, () => "modifier 需要 key"),
  r(/^moral axis (.+) unknown$/, (m) => `未知道德轴 ${m[1]}`),
  r(/^moral die (.+) invalid$/, (m) => `道德骰写法无效：${m[1]}`),
  r(/^unknown moral table (.+)$/, (m) => `未知道德表 ${m[1]}`),
  r(/^moral branch (.+) must be heroic\/grey\/evil$/, (m) => `道德分支 ${m[1]} 只能是 heroic/grey/evil`),
  r(/^exclusive choices need an id$/, () => "互斥选项需要 id"),
  r(/^check target (.+) unknown$/, (m) => `检定对象 ${m[1]} 不存在`),
  r(/^choice needs text$/, () => "选项缺少文本"),
  r(/^unknown type (.+)$/, (m) => `未知节点类型 ${m[1]}`),
  r(/^speaker (.+) is not a pack character$/, (m) => `说话人 ${m[1]} 不是本包角色`),
  r(/^encounter (.*) missing$/, (m) => `遭遇 ${m[1]} 不存在`),
  r(/^shop (.*) missing$/, (m) => `商店 ${m[1]} 不存在`),
  r(/^keeper (.+) is not a pack character$/, (m) => `店主 ${m[1]} 不是本包角色`),
  r(/^stock item (.+) missing$/, (m) => `货品 ${m[1]} 不存在`),
  r(/^stock lists (.+) twice$/, (m) => `货品 ${m[1]} 重复列出`),
  r(/^needs a name$/, () => "缺少名称"),
  r(/^moral nodes need moral_branches$/, () => "道德节点需要 moral_branches"),
  r(/^intimate nodes must declare consent: true$/, () => "亲密节点必须声明 consent: true"),
  r(/^intimate nodes need >= 2 participants$/, () => "亲密节点至少需要 2 名参与者"),
  r(/^unknown participant (.+)$/, (m) => `未知参与者 ${m[1]}`),
  r(/^participant (.+) must be an adult character$/, (m) => `参与者 ${m[1]} 必须是成年角色`),
  r(/^intimate nodes need play-style tags$/, () => "亲密节点需要玩法标签"),
  r(/^intimate nodes need choices$/, () => "亲密节点需要选项"),
  r(/^intimate nodes need an accept choice \(role: accept\)$/, () => "亲密节点需要一个接受选项（role: accept）"),
  r(/^intimate nodes need a refuse choice with consequences \(role: refuse \+ effects\)$/, () => "亲密节点需要一个带后果的拒绝选项（role: refuse + effects）"),
  r(/^intimate nodes need a non-sexual alternate choice \(role: alternate\)$/, () => "亲密节点需要一个非性向的替代选项（role: alternate）"),
  r(/^intimate-node choices need a role \(accept \| refuse \| alternate\)$/, () => "亲密节点的选项都需要 role（accept / refuse / alternate）"),
  r(/^intimate choices must stay visible \(no hidden_if_locked\)$/, () => "亲密选项必须始终可见（不能 hidden_if_locked）"),
  r(/^refuse is always available \(no requires, check or moral roll\)$/, () => "拒绝选项必须随时可选（不能有条件、检定或道德骰）"),
  r(/^refuse must not route into an intimate node$/, () => "拒绝选项不能跳进亲密节点"),
  r(/^intimate nodes must apply at least one numeric effect$/, () => "亲密节点至少要有一个数值效果"),
  r(/^dead end \(no next\/choices\) — returns to chapter hub$/, () => "死路（没有下一节点或选项），会回到章节据点"),
  r(/^end nodes need a wrap \(recap, closed\/continuing beats, handoff\)$/, () => "结束节点需要收束（回顾、已了结/未完待续、下一程）"),
  r(/^(?:.+\.)?wrap\.recap is empty$/, () => "收束缺少回顾"),
  r(/^(?:.+\.)?wrap\.handoff is empty$/, () => "收束缺少下一程"),
  r(/^(?:.+\.)?wrap needs at least one closed or continuing beat$/, () => "收束至少要有一条已了结或未完待续"),
  r(/^wrap\.closed needs status \(resolved \| failed \| abandoned\)$/, () => "已了结的线需要状态（已了结 / 失败 / 放弃）"),
  r(/^beat needs id$/, () => "条目缺少 id"),
  r(/^beat needs summary$/, () => "条目缺少摘要"),
  r(/^end node missing wrap; synthesized a hub handoff so the chapter does not hard-cut$/, () => "结束节点没有收束；已补上一程据点交接，避免章节硬切"),
  r(/^wrap_node (.+) missing$/, (m) => `wrap_node ${m[1]} 不存在`),
  r(/^wrap_node (.+) must be a type=end node$/, (m) => `wrap_node ${m[1]} 必须是 type=end 节点`),
  r(/^dead end \(no next\/choices\) — returns to map$/, () => "死路（没有下一节点或选项），会回到章节据点"),
  r(/^monster (.+) missing$/, (m) => `怪物 ${m[1]} 不存在`),
  r(/^entry_node (.+) missing$/, (m) => `入口节点 ${m[1]} 不存在`),
  r(/^node (.+) missing$/, (m) => `节点 ${m[1]} 不存在`),
  r(/^unreachable from the chapter entry or any hotspot$/, () => "从章节入口或任何热点都到不了"),
  r(/^(.+) type (.+) is not loaded by the runtime \((.+)\)$/, (m) => `${m[1]} 的类型 ${m[2]} 运行时不会加载（支持：${m[3]}）`),
  r(/^'(.+)' is not a slot id \(<subject>\.<type>\[\.<variant>\]\)$/, (m) => `'${m[1]}' 不是美术槽 id（<subject>.<type>[.<variant>]）`),
  r(/^art slot (.+) not declared in art_slots\.json$/, (m) => `美术槽 ${m[1]} 未在 art_slots.json 中声明`),
  r(/^terrain needs a unique id$/, () => "地形需要唯一的 id"),
  r(/^terrain kind must be one of (.+)$/, (m) => `地形 kind 只能是 ${m[1]}`),
  r(/^terrain needs a name$/, () => "地形缺少名称"),
  r(/^save must be an ability$/, () => "save 必须是一项属性"),
  r(/^boss ref (.+) is not in the roster$/, (m) => `首领 ${m[1]} 不在敌方名单里`),
  r(/^every phase needs a bark$/, () => "每个阶段都需要一句台词（bark）"),
  r(/^set exactly one of at_hp_fraction or at_round$/, () => "at_hp_fraction 与 at_round 必须且只能设一个"),
  r(/^effect kind (.*) unknown$/, (m) => `未知的阶段效果 kind：${m[1]}`),
  r(/^summon ref (.*) missing$/, (m) => `召唤对象 ${m[1]} 不存在`),
  r(/^hazard (.*) is not in terrain$/, (m) => `危险地形 ${m[1]} 不在 terrain 里`),
  r(/^action needs a name$/, () => "动作缺少名称"),
  r(/^attack (.+) is not in (.+)'s stat block$/, (m) => `攻击 ${m[1]} 不在 ${m[2]} 的数据卡里`),
  r(/^action needs attack, save, kind \(heal\/withdraw\) or hazard$/, () => "动作需要 attack、save、kind（heal/withdraw）或 hazard 之一"),
  // ---- JSON Schema (ajv) ----
  r(/^must have required property '(.+)'$/, (m) => `缺少必填字段 '${m[1]}'`),
  r(/^must NOT have additional properties$/, () => "含有不允许的额外字段"),
  r(/^must be equal to one of the allowed values(?: \((.+)\))?$/, (m) => `取值必须是允许值之一${m[1] ? `：「${m[1]}」` : ""}`),
  r(/^must be equal to constant$/, () => "必须等于固定值"),
  r(/^must be (string|number|integer|boolean|object|array|null)$/, (m) => `类型必须是 ${m[1]}`),
  r(/^must be (>=|<=|>|<) (.+)$/, (m) => `必须 ${m[1]} ${m[2]}`),
  r(/^must NOT have fewer than (\d+) (items|characters|properties)$/, (m) => `至少需要 ${m[1]} 个${m[2] === "items" ? "元素" : m[2] === "characters" ? "字符" : "字段"}`),
  r(/^must NOT have more than (\d+) (items|characters|properties)$/, (m) => `最多 ${m[1]} 个${m[2] === "items" ? "元素" : m[2] === "characters" ? "字符" : "字段"}`),
  r(/^must match pattern "(.+)"$/, (m) => `格式必须匹配 "${m[1]}"`),
  r(/^must match format "(.+)"$/, (m) => `格式必须是 ${m[1]}`),
  r(/^must match exactly one schema in oneOf$/, () => "必须恰好符合一种结构"),
  r(/^must NOT have duplicate items.*$/, () => "含有重复元素"),
  r(/^invalid$/, () => "无效"),
  // ---- Studio validator (ir/validate.ts) ----
  r(/^art slot "(.+)" not declared; runtime will use a placeholder$/, (m) => `美术槽 "${m[1]}" 未声明，运行时会用占位图`),
  r(/^beat order values are not unique$/, () => "节拍顺序值有重复"),
  r(/^no scene effect recruits this companion$/, () => "没有任何场景效果招募这名同伴"),
  r(/^declared (\w+) but adjusted XP (\d+) is (\w+) for party (\d+)×L(\d+)$/, (m) => `标为${zhDiff(m[1]!)}，但调整后经验 ${m[2]} 对 ${m[4]} 人 ${m[5]} 级队伍来说是${zhDiff(m[3]!)}`),
  r(/^slot id should be <subject>\.<type>\[\.<variant>\] \(expected "(.+)"\)$/, (m) => `美术槽 id 应为 <subject>.<type>[.<variant>]（应为 "${m[1]}"）`),
  r(/^file name should be (.+)$/, (m) => `文件名应为 ${m[1]}`),
  r(/^no effect commits this branch$/, () => "没有任何效果会进入这条分支"),
  r(/^no decision offers both a heroic and an evil branch$/, () => "没有任何抉择同时提供善与恶两条分支"),
  r(/^pack has no moral branches$/, () => "内容包没有道德分支"),
  r(/^dark beat should be gated by a branch or path condition$/, () => "暗黑节拍应当由分支或路线条件解锁"),
  r(/^no row handles a (\w+) roll$/, (m) => `没有处理 ${m[1]} 骰果的行`),
  r(/^(\w+) row should move alignment or reputation$/, (m) => `${m[1]} 行应当改变阵营或声望`),
  r(/^node not reachable from entry$/, () => "从入口到不了这个节点"),
  r(/^flag "(.+)" is never set in this pack and is not carried from a previous chapter; this gate never opens$/, (m) => `旗标 "${m[1]}" 本包从未设置，也没有从上一章继承；这道门永远打不开`),
  r(/^pack has no encounter$/, () => "内容包没有遭遇战"),
  r(/^pack has no recruitable companion$/, () => "内容包没有可招募的同伴"),
  r(/^pack has no adult beat$/, () => "内容包没有成人节拍"),
  r(/^scene has no trigger and nothing jumps to it$/, () => "场景没有触发条件，也没有任何地方跳转过来"),
  // ---- analyzer ----
  r(/^requires: "(.+)" is not a flag condition \(flag, !flag, flag=value, flag!=value, party:id\); ignored$/, (m) => `requires: "${m[1]}" 不是旗标条件（flag、!flag、flag=value、flag!=value、party:id），已忽略`),
  r(/^Beat "(.+?)": (.+)$/, (m) => `节拍「${m[1]}」：${localizeBody(m[2]!)}`),
  r(/^Beat "(.+)" is a recruit beat but names no @companion\.$/, (m) => `节拍「${m[1]}」是招募节拍，但没有写 @companion。`),
  r(/^@check without skill\/ability; generator will choose\.$/, () => "@check 没写技能或属性，由生成器决定。"),
  r(/^@nsfw dropped: consent="(.+)" is not supported; every adult beat is consensual \(consent: true\)\.$/, (m) => `已删除 @nsfw：不支持 consent="${m[1]}"，所有成人节拍都必须双方自愿（consent: true）。`),
  r(/^@nsfw tags removed \(non-consensual content is not supported\): (.+)\.$/, (m) => `已删除 @nsfw 标签（不支持非自愿内容）：${m[1]}。`),
  r(/^@nsfw mechanic "rounds" is not supported by the runtime; using "check"\.$/, () => "运行时不支持 @nsfw 机制 \"rounds\"，改用 \"check\"。"),
  r(/^@spice: unknown module "(.+)" ignored; use (.+)\.$/, (m) => `@spice：未知模块 "${m[1]}"，已忽略；可用：${m[2]}。`),
  r(/^@spice dropped: name at least one module kind first, e\.g\. (.+)\.$/, (m) => `已删除 @spice：请先写至少一个模块类型，例如 ${m[1]}。`),
  r(/^@spice uses a single check; mechanic "(.+)" ignored\.$/, (m) => `@spice 只用一次检定，已忽略机制 "${m[1]}"。`),
  r(/^@spice\(exhibition\) needs observers=… naming the adults who agree to watch; nobody else ever sees more than a shadow\.$/, () => "@spice(exhibition) 需要 observers=… 写明同意观看的成年人；其他人最多只看到影子。"),
  r(/^All @spice modules use the same first kind \((.+)\); mix (.+)\.$/, (m) => `所有 @spice 模块都用同一种类（${m[1]}）；请混用 ${m[2]}。`),
  r(/^Optional spice is sparse: attach @spice to more talk beats, or name a female partner so auto-spice can\.$/, () => "可选加料太少：请在更多对话节拍上写 @spice，或写明女性伴侣以便自动加料。"),
  r(/^@branch option "(.+)" needs a heroic:\/evil:\/neutral: prefix\.$/, (m) => `@branch 选项 "${m[1]}" 需要 heroic:/evil:/neutral: 前缀。`),
  // ---- campaign (campaign/plan.ts, campaign/build.ts) ----
  r(/^campaign: the outline has (\d+) beat\(s\); a campaign needs at least two$/, (m) => `战役：大纲只有 ${m[1]} 个节拍，至少需要两个`),
  r(/^campaign: (\d+) chapters asked but the outline has only (\d+) beats; using (\d+)$/, (m) => `战役：要求 ${m[1]} 章，但大纲只有 ${m[2]} 个节拍，改为 ${m[3]} 章`),
  r(/^campaign: (\d+) chapters × (\d+) min exceed the (\d+) min total; each chapter still gets (\d+) min$/, (m) => `战役：${m[1]} 章 × ${m[2]} 分钟超过总时长 ${m[3]} 分钟；每章仍按 ${m[4]} 分钟生成`),
  r(/^campaign: no chapter (\d+)$/, (m) => `战役：没有第 ${m[1]} 章`),
  r(/^chapter (\d+): the first chapter must not continue another pack$/, (m) => `第 ${m[1]} 章：第一章不能接续其他内容包`),
  r(/^chapter (\d+): does not continue (.+)$/, (m) => `第 ${m[1]} 章：没有接续 ${m[2]}`),
  r(/^chapter (\d+): continues (.+), expected (.+)$/, (m) => `第 ${m[1]} 章：接续的是 ${m[2]}，应为 ${m[3]}`),
  r(/^chapter (\d+): carries flag (.+) that (.+) never declares$/, (m) => `第 ${m[1]} 章：继承的旗标 ${m[2]} 在 ${m[3]} 里没有声明`),
  r(/^chapter (\d+): carried character (.+) is missing from the pack$/, (m) => `第 ${m[1]} 章：继承的角色 ${m[2]} 不在包里`),
  r(/^chapter (\d+): party member (.+) is missing from the pack$/, (m) => `第 ${m[1]} 章：队伍成员 ${m[2]} 不在包里`),
  r(/^chapter (\d+): companion (.+) from chapter (\d+) was dropped$/, (m) => `第 ${m[1]} 章：第 ${m[3]} 章的同伴 ${m[2]} 被丢掉了`),
  r(/^thread (.+): chapter (\d+) reads (.+) that no earlier chapter sets$/, (m) => `线索 ${m[1]}：第 ${m[2]} 章读取的 ${m[3]} 没有任何前章设置`),
  r(/^thread (.+): chapter (\d+) reads (.+) but does not carry it$/, (m) => `线索 ${m[1]}：第 ${m[2]} 章读取 ${m[3]}，却没有继承它`),
  r(/^stub-llm: no canned reply for (.+)$/, (m) => `离线模型桩：没有 ${m[1]} 的预设回复`),
  r(/^stub-llm: writer prompt has no text list$/, () => "离线模型桩：写作提示词里没有文本列表"),
  r(/^@(shop|reward) item "(.+)" is not in the item catalog \((.+)\); ignored\.$/, (m) => `@${m[1]} 的物品 "${m[2]}" 不在物品目录里（${m[3]}），已忽略。`),
  r(/^@branch needs at least two options; ignored\.$/, () => "@branch 至少需要两个选项，已忽略。"),
  r(/^@branch should offer both a heroic and an evil option\.$/, () => "@branch 应当同时提供善与恶两个选项。"),
  r(/^Unknown character "(.+)" in @nsfw\(with=…\); declare it with @npc\/@companion first\.$/, (m) => `@nsfw(with=…) 里的角色 "${m[1]}" 未知；请先用 @npc 或 @companion 声明。`),
  r(/^(.+): removed author notes (.+) from the summary \(player text must be (.+)\)$/, (m) => `${m[1]}：已从梗概中删除作者备注 ${m[2]}（玩家可见文本必须是 ${m[3]}）`),
  r(/^(.+): removed author notes (.+) \(player text must be (.+)\)$/, (m) => `${m[1]}：已删除作者备注 ${m[2]}（玩家可见文本必须是 ${m[3]}）`),
  r(/^unknown tag @(\w+)\(…\) ignored\.$/, (m) => `未知标签 @${m[1]}(…)，已忽略。`),
  r(/^no @loc; created default location "(.+)"\.$/, (m) => `没有 @loc，已创建默认地点 "${m[1]}"。`),
  r(/^Outline produced no beats\.$/, () => "大纲没有产生任何节拍。"),
  r(/^No @fight in outline; Runtime minimum needs at least one encounter\.$/, () => "大纲里没有 @fight；运行时至少需要一场遭遇战。"),
  r(/^No @nsfw beat in outline; chapter goal expects at least one adult side line with stat effects\.$/, () => "大纲里没有 @nsfw 节拍；章节目标至少需要一条带数值效果的成人支线。"),
  r(/^No @companion declared; chapter goal expects a recruitable companion\.$/, () => "没有声明 @companion；章节目标需要一名可招募的同伴。"),
  r(/^No @branch with both heroic and evil options; the design expects mutually exclusive moral paths\.$/, () => "没有同时含善恶选项的 @branch；设计要求互斥的道德路线。"),
  r(/^continues: (.+) was not loaded; carried characters and flags are missing$/, (m) => `continues：没有载入 ${m[1]}，继承的角色和旗标缺失`),
  r(/^continues: previous pack (.+) was not loaded; carried companions and flags are missing$/, (m) => `continues：没有载入上一章 ${m[1]}，继承的同伴和旗标缺失`),
  r(/^(.+): adult-beat tags removed \(non-consensual content is not supported\): (.+)\.$/, (m) => `${m[1]}：已删除成人节拍标签（不支持非自愿内容）：${m[2]}。`),
  r(/^(.+): age (\d+) raised to 18 \(all characters are adults\)\.$/, (m) => `${m[1]}：年龄 ${m[2]} 已提高到 18（所有角色都是成年人）。`),
  r(/^(.+): unknown (\w+) "(.*)" dropped\.$/, (m) => `${m[1]}：未知的 ${m[2]} "${m[3]}"，已删除。`),
  r(/^analyzer reply has no beats$/, () => "模型分析结果里没有节拍"),
  r(/^analyzer reply has no locations$/, () => "模型分析结果里没有地点"),
  // ---- chaining / import ----
  r(/^previous chapter: manifest\.json not found$/, () => "上一章：找不到 manifest.json"),
  r(/^continues: (.+) has no character "(.+)"$/, (m) => `continues：${m[1]} 里没有角色 "${m[2]}"`),
  r(/^continues: (.+) does not declare flag "(.+)" in start\.flags; carried with default false$/, (m) => `continues：${m[1]} 的 start.flags 没有声明旗标 "${m[2]}"，按默认值 false 继承`),
  r(/^continues: party member "(.+)" is not a carried companion$/, (m) => `continues：队伍成员 "${m[1]}" 不是继承的同伴`),
  r(/^continues: "(.+)" \((.+)\) shares a name with carried (.+); kept as a new character$/, (m) => `continues："${m[1]}"（${m[2]}）与继承角色 ${m[3]} 同名，按新角色保留`),
  r(/^(.+): not valid JSON \((.+)\)$/, (m) => `${m[1]}：不是有效的 JSON（${m[2]}）`),
  r(/^not a studio source tree: manifest\.json and beats\.json are required$/, () => "不是 studio 源目录：需要 manifest.json 和 beats.json"),
  r(/^scene (.+) has no beat; skipped$/, (m) => `场景 ${m[1]} 没有所属节拍，已跳过`),
  r(/^(\w+) beat attached to (.+) \((.+)\)$/, (m) => `${m[1]} 节拍挂到了 ${m[2]}（${m[3]}）`),
  r(/^kind "(.+)" mapped to "side"$/, (m) => `类型 "${m[1]}" 改为 "side"`),
  r(/^tags removed \(non-consensual content is not supported\): (.+)$/, (m) => `已删除标签（不支持非自愿内容）：${m[1]}`),
  r(/^review tags (.+): the partner must knowingly and freely agree to the sex itself$/, (m) => `请复核标签 ${m[1]}：对方必须清楚且自愿地同意发生关系`),
  r(/^age (.+); every character must be an adult$/, (m) => `年龄 ${m[1] === "missing" ? "缺失" : m[1]}；所有角色都必须是成年人`),
  r(/^Nothing to import: expected an outline, a beat sheet, a Studio pack \(_studio\/\) or a studio\/ source tree$/, () => "没有可导入的内容：需要大纲、节拍表、Studio 导出包（_studio/）或 studio/ 源目录"),
  r(/^generated packs need a wrap beat \(resolution with wrap: true\) so the chapter does not cut off mid-thread$/, () => "生成的内容包需要一节收束节拍（resolution 且 wrap: true），避免章节在线头中途切断"),
  r(/^outline continues (.+) but the parent pack was not loaded; characters and flags were not carried$/, (m) => `大纲继承 ${m[1]}，但没有载入上一章，角色和旗标没有带过来`),
  r(/^continues (.+) but carried no characters$/, (m) => `继承 ${m[1]} 却没有带上任何角色`),
  r(/^carried character (.+) is missing from the pack$/, (m) => `继承角色 ${m[1]} 不在内容包里`),
  r(/^party member (.+) is not a carried companion$/, (m) => `队伍成员 ${m[1]} 不是继承的同伴`),
  r(/^(\S+) participants male_partner: (.+)$/, (m) => `${m[1]} 对象是男性（${m[2]}）；恋爱与情事仅限成年女性`),
  // ---- compile notes ----
  r(/^encounter on_flee is not supported by the runtime; fleeing is handled by combat rules$/, () => "运行时不支持遭遇的 on_flee，逃跑由战斗规则处理"),
  r(/^switch nodes compile to dialogue nodes whose single visible choice is picked by requirements \(hidden_if_locked\)$/, () => "switch 节点编译为对话节点，由条件选出唯一可见的选项（hidden_if_locked）"),
  r(/^contest checks compile to a fixed DC check \(the runtime has no opposed rolls outside combat\)$/, () => "对抗检定编译为固定难度检定（运行时在战斗外没有对抗骰）"),
  r(/^conditional advantage on checks is not supported; grant it with a modifier effect instead$/, () => "不支持检定的条件优势，请改用 modifier 效果"),
  r(/^critical check outcomes are folded into success\/failure$/, () => "检定的大成功/大失败并入成功/失败"),
  r(/^check stat_bonus \(charm\) is applied by the runtime's social-check rules, not per check$/, () => "检定的 stat_bonus（魅惑）由运行时的社交检定规则统一结算，不按单个检定"),
  r(/^conditional moral-die weight shifts are not supported; use moral modifiers \(key moral \/ moral\.<axis>\) instead$/, () => "不支持按条件调整道德骰权重，请改用道德修正（key moral / moral.<axis>）"),
  r(/^alignment_bias: false is not supported; the runtime always adds alignment \/ 25$/, () => "不支持 alignment_bias: false，运行时总会加上 阵营值 / 25"),
  r(/^stat "(.+)" has no runtime equivalent and was dropped$/, (m) => `属性 "${m[1]}" 在运行时没有对应项，已删除`),
  r(/^modifier key "(.+)" has no runtime equivalent and was dropped$/, (m) => `修正 key "${m[1]}" 在运行时没有对应项，已删除`),
  r(/^flag mode "add" is not supported; the value is set instead$/, () => "不支持旗标 add 模式，改为直接赋值"),
  r(/^numeric flag comparisons are not supported; use stats, relationships or reputation$/, () => "不支持旗标的数值比较，请改用属性、关系或声望"),
  r(/^(\d+) art slot\(s\) of reserved types \((.+)\) kept in (.+) until the runtime loads them$/, (m) => `${m[1]} 个预留类型（${m[2]}）的美术槽暂存在 ${m[3]}，等运行时支持后再加载`),
  // ---- balance ----
  r(/^(\S+) \((\w+), party (.+)\) (.+)$/, (m) => `${m[1]}（${zhDiff(m[2]!)}，队伍 ${m[3]}）${m[4]!.split("; ").map(winBand).join("；")}`),
  r(/^(.+) → (.+) enemies(?:, declared (\w+)(?: \(no mix fits (\w+)\))?)?; simulated win (.+)$/, (m) => `敌人数 ${m[1]} → ${m[2]}${m[3] ? `，标为${zhDiff(m[3])}${m[4] ? `（没有组合能达到${zhDiff(m[4])}）` : ""}` : ""}；模拟胜率 ${m[5]}`),
  r(/^author enemy counts raised to reach the requested difficulty$/, () => "已提高作者写的敌人数，以达到要求的难度"),
  r(/^no enemy mix fits (\w+) for (\d+)×L(\d+); declared (\w+)$/, (m) => `${m[2]} 人 ${m[3]} 级队伍找不到符合${zhDiff(m[1]!)}的敌人组合，标为${zhDiff(m[4]!)}`),
  r(/^dropped (.+) to fit budget$/, (m) => `为符合预算删除了 ${m[1]}`),
  // ---- QA / style / writer ----
  r(/^repeated adult\/moral line ×(\d+): "(.+)" \((.+)\)$/, (m) => `成人/道德台词重复 ×${m[1]}：「${m[2]}」（${m[3]}）`),
  r(/^(\S+) templated_exit: "(.+)" has no stance beyond the partner's name$/, (m) => `${m[1]} ${zhRule("templated_exit")}：「${m[2]}」除了对象名字没有任何立场`),
  r(/^(\S+) alternate_mismatch: "(.+)" talks business on a (\w+) beat \((.+)\)$/, (m) => `${m[1]} ${zhRule("alternate_mismatch")}：「${m[2]}」在 ${m[3]} 场景里谈生意（${m[4]}）`),
  r(/^templated_exit ×(\d+): (\w+) "(.+)" \((.+)\)$/, (m) => `${zhRule("templated_exit")} ×${m[1]}：${m[2]}「${m[3]}」（${m[4]}）`),
  r(/^cross-chapter repeat of (\S+?)(?: ×(\d+))?: "(.*)"$/, (m) => `与 ${m[1]} 跨章重复${m[2] ? ` ×${m[2]}` : ""}：「${m[3]}」`),
  r(/^opener echoes (\S+): "(.*)" ~ "(.*)"$/, (m) => `开场句与 ${m[1]} 雷同：「${m[2]}」≈「${m[3]}」`),
  r(/^beat shapes repeat (\S+): (\d+) beats in a row from beat (\d+) play like its beats (\d+)–(\d+) \((.*)\)$/, (m) => `节拍结构与 ${m[1]} 重复：从第 ${m[3]} 个节拍起连续 ${m[2]} 个，与它的第 ${m[4]}–${m[5]} 个节拍玩法相同（${m[6]}）`),
  r(/^repeated ×(\d+): "(.+)" \((.+)\)$/, (m) => `重复 ×${m[1]}：「${m[2]}」（${m[3]}）`),
  r(/^writer reply rejected(?: after (\d+) rewrite\(s\))?(?: \(rewrite (\d+) failed: (.+?)\))?: (.+)$/, (m) => `模型回复未通过${m[1] ? `（已改写 ${m[1]} 轮）` : ""}${m[2] ? `（第 ${m[2]} 轮改写失败：${localizeBody(m[3]!)}）` : ""}：${m[4]!.split("; ").map(localizeBody).join("；")}`),
  r(/^character reply rejected: (.+)$/, (m) => `角色回复未通过：${m[1]!.split("; ").map(localizeBody).join("；")}`),
  r(/^generator threw: (.+)$/, (m) => `生成器出错：${localizeBody(m[1]!)}`),
  r(/^rewrite (\d+): (.+)$/, (m) => `第 ${m[1]} 轮改写：${m[2]!.split("; ").map(localizeBody).join("；")}`),
  r(/^(\S+) 自动改写已修正 — (.+)$/s, (m) => `${m[1]} 自动改写已修正 — ${localizeBody(m[2]!)}`),
  r(/^(\S+) 改写后仍未通过，未采用 — (.+)$/s, (m) => `${m[1]} 改写后仍未通过，未采用 — ${localizeBody(m[2]!)}`),
  r(/^has English (.+): "(.*)"$/, (m) => `含有英文 ${m[1]}：「${m[2]}」`),
  // ---- LLM ----
  r(/^no JSON object in reply$/, () => "模型回复里没有 JSON 对象"),
  r(/^HTTP (\d+): (.*)$/, (m) => `HTTP ${m[1]}：${m[2]}`),
  r(/^AI endpoint (\d+): (.*)$/, (m) => `AI 接口 ${m[1]}：${m[2] === "no response" ? "无响应" : m[2] === "not_configured" ? "服务器未配置 STUDIO_LLM_*" : m[2]}`),
  r(/^empty completion$/, () => "模型返回了空内容"),
  r(/^no recorded reply for (.+)$/, (m) => `录制文件里没有 ${m[1]} 的回复`),
  r(/^record mode needs an inner client$/, () => "录制模式需要真实的模型客户端"),
  r(/^prompt drift for (.+); re-record the fixture$/, (m) => `${m[1]} 的提示词已变化，请重新录制`),
  r(/^ENOENT: no such file or directory, \w+ '(.+)'$/, (m) => `找不到文件或目录 '${m[1]}'`),
  r(/^schema not found: (.+)$/, (m) => `找不到 schema：${m[1]}`),
  r(/^Rng\.pick on empty list$/, () => "内部错误：从空列表里抽取"),
  // ---- session / CLI errors ----
  r(/^generate the pack first$/, () => "请先生成内容包"),
  r(/^unknown (\w+)\.(.+)$/, (m) => `找不到 ${m[1]}.${m[2]}`),
  r(/^bad path (.+)$/, (m) => `路径无效：${m[1]}`),
  r(/^analyze an outline first$/, () => "请先分析大纲"),
  r(/^unknown beat (.+)$/, (m) => `找不到节拍 ${m[1]}`),
  r(/^(.+) not found$/, (m) => `找不到 ${m[1]}`),
  r(/^--outline <file> or --sheet <beat-sheet\.json> required$/, () => "需要 --outline <文件> 或 --sheet <节拍表.json>"),
  r(/^--llm env needs STUDIO_LLM_API_KEY .*$/, () => "--llm env 需要 STUDIO_LLM_API_KEY（地址和模型默认用 xAI Grok；可用 STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL 覆盖）"),
  r(/^set STUDIO_LLM_API_KEY .*$/, () => "请设置 STUDIO_LLM_API_KEY（地址和模型默认用 xAI Grok；可用 STUDIO_LLM_BASE_URL / STUDIO_LLM_MODEL 覆盖）"),
  r(/^--playtime (.+): expected minutes such as 30, 45m, 1h, 1小时, or off$/, (m) => `--playtime ${m[1]}：请写分钟数，例如 30、45m、1h、1小时，或 off`),
  r(/^usage: (.+)$/, (m) => `用法：${m[1]}`),
  r(/^(.+)\/config\.json has no "llm" section$/, (m) => `${m[1]}/config.json 没有 "llm" 配置段`),
  // ---- screen hits: "path rule: match" (QA) and "path: rule (match)" (writer) ----
  r(/^(\S+) (\w+): (.*)$/s, (m) => (RULE_ZH[m[2]!] ? `${m[1]} ${zhRule(m[2]!)}：${localizeBody(m[3]!)}` : m[0]!)),
  r(/^(\S+): not (\S+) \((\d+)% CJK\)$/, (m) => `${m[1]}：不是 ${m[2]}（中文占 ${m[3]}%）`),
  r(/^(\S+): (?:intimate )?(\w+)(?: \((.*)\))?$/s, (m) => (RULE_ZH[m[2]!] ? `${m[1]}：${zhRule(m[2]!)}${m[3] ? `（${m[3].replace(/^(\d+) > (\d+)$/, "$1 字 > $2")}）` : ""}` : m[0]!)),
];

function winBand(f: string): string {
  const m = /^win (\S+) ([<>]) (\S+?)(?:: a walkover, not (\w+))?$/.exec(f);
  if (!m) return f;
  return `胜率 ${m[1]} ${m[2]} ${m[3]}${m[4] ? `：一边倒，不像${zhDiff(m[4])}` : ""}`;
}

/** Leading tags: each is translated and the rest of the message goes on through the rules. */
const PREFIXES: [RegExp, (m: RegExpMatchArray) => string][] = [
  [/^error /, () => "错误 "],
  [/^warning:? /, () => "警告 "],
  [/^runtime /, () => "运行时 "],
  [/^schema(?:: | (?=\S+: ))/, () => "结构 "],
  [/^studio (\w+) /, (m) => `Studio ${m[1]} `],
  [/^analyzer: /, () => "分析："],
  [/^compile: /, () => "编译："],
  [/^import: /, () => "导入："],
  [/^qa: /, () => "质检："],
  [/^style: /, () => "文风："],
  [/^writer: /, () => "模型改写："],
  [/^balance: /, () => "战斗平衡："],
  [/^language: (\S+) /, (m) => `语言：${m[1]} `],
  [/^playtime: /, () => "游玩时长："],
  [/^carryover: /, () => "继承："],
];

function localizeBody(msg: string): string {
  for (const [re, f] of TEMPLATES) {
    const m = msg.match(re);
    if (m) return f(m);
  }
  const path = /^([\w.[\]#:/<>|-]+(?: [\w.[\]#:/-]+)?): (.+)$/s.exec(msg);
  if (path) {
    const rest = localizeBody(path[2]!);
    if (rest !== path[2]) return `${path[1]}：${rest}`;
  }
  return msg;
}

/** A Studio message in the UI language (unchanged in English). */
export function localize(msg: string, lang: UiLang = current): string {
  if (lang === "en") return msg;
  let head = "";
  let rest = msg;
  for (let again = true; again;) {
    again = false;
    for (const [re, f] of PREFIXES) {
      const m = rest.match(re);
      if (m) {
        head += f(m);
        rest = rest.slice(m[0].length);
        again = true;
        break;
      }
    }
  }
  return head + localizeBody(rest);
}

/**
 * Latin words left in a localized message that are not identifiers: the check behind
 * test/ui-i18n.test.ts. Ids, paths, keys, flags and code-like tokens are allowed.
 */
export function untranslatedWords(text: string): string[] {
  const stripped = text
    .replace(/「[^」]*」|"[^"]*"|'[^']*'|`[^`]*`/g, " ")
    .replace(/https?:\/\/\S+/g, " ")
    .replace(/ero-game|\b[a-z]{2}-[A-Z]{2}\b/g, " ")
    .replace(/^((?:错误|警告|运行时|结构) )*Studio \w+ /, " ")
    .replace(/[\w.[\]#/<>|-]+(?=：)/g, " ")
    .replace(/[\w-]*[._/:<>#[\]=@$\d][\w.\-/:<>#[\]=@$]*/g, " ");
  return (stripped.match(/[A-Za-z]{2,}/g) ?? []).filter((w) => !ALLOWED_WORDS.has(w) && !RULE_ZH[w]);
}

/** Acronyms, product names and code keywords that stay as written in Chinese text. */
const ALLOWED_WORDS = new Set([
  "DC", "CG", "NPC", "JSON", "Studio", "AI", "HTTP", "LLM", "XP", "CJK", "Grok", "xAI", "id", "zip", "md", "json", "schema", "fixture", "seed", "min", "max", "off",
  // fields, keywords and enum values of the pack and outline formats
  "role", "accept", "refuse", "alternate", "heroic", "evil", "neutral", "grey", "human", "true", "false", "group", "key", "kind", "pc", "hp",
  "flag", "value", "party", "with", "observers", "exhibition", "discreet", "observed", "fondle", "oral", "mark", "clothes", "quest_tease", "mid_task", "switch", "modifier", "exclusive", "seen", "add", "moral", "axis",
  "effects", "manifest", "characters", "continues", "studio", "check", "dialogue", "side",
  "wrap", "meet", "party", "climax", "storybook", "wrap_node", "recap", "closed", "continuing", "handoff", "resolved", "failed", "abandoned",
  "terrain", "save", "bark", "attack", "hazard", "heal", "withdraw",
  "object", "string", "number", "integer", "boolean", "array", "null",
]);
