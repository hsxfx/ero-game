import type { Skill } from "../ir/types";

/** Studio's default pack language (locked: Simplified Chinese). */
export const DEFAULT_LANGUAGE = "zh-CN";

export const isZh = (lang: string): boolean => lang.toLowerCase().startsWith("zh");

/**
 * Every player-facing string the stub generators and the runtime compiler emit. Generators must
 * take text from here (never inline English), so a zh-CN pack contains no English framework text.
 */
export interface Strings {
  pcName: string;
  pcBio: string;
  you: string;
  hubPrompt(loc: string): string;
  moveOn: string;
  faceFight: string;
  greetFallback(name: string): string;
  recruitAsk(name: string): string;
  recruitLines: string[];
  outroMore: string;
  outroDone: string;
  chapterRests: string;
  fightWon: string;
  fightLostTutorial: string;
  fightLost: string;
  checkTag(skill: string, dc: number, moral: boolean): string;
  /** Check results always name concrete consequences, never "check succeeds". */
  checkOk(label: string, consequences: string[]): string;
  checkFail(label: string, consequences: string[]): string;
  /** Default check choice: an action with a stance, built from the skill. */
  skillAction(skill: string): string;
  fx: {
    xp: string; gold(n: number): string; relUp(name: string): string; relDown(name: string): string;
    stat(stat: string, delta: number, faction?: string): string; modifier(label: string, key: string, delta: number): string; join: string; none: string;
    /** Used when no effect names a social or stat change, so the result still says what shifted. */
    edge(ok: boolean, label: string): string;
  };
  itWorks: string;
  itFails: string;
  rattled: string;
  afterglow: string;
  flustered: string;
  leverage: string;
  skill(s: Skill | string): string;
  ability(a: string): string;
  tutorialPrefix: string;
  and: string;
  exitTo(name: string): string;
  branchSummary(title: string, path: string): string;
  reactPos(name: string): string;
  reactNeg(name: string): string;
  nsfwTitle(tag: string, who: string): string;
  nsfwSummary(flavour: string, dark: boolean): string;
  nsfwSuccess(who: string): string;
  nsfwFailure(who: string): string;
  refuseWarm: { label(who: string): string; text(who: string): string };
  refuseDark: { label(who: string): string; text(who: string): string };
  altWarm: { label(who: string): string; ok(who: string): string; fail: string };
  altDark: { label(who: string): string; ok: string; fail(who: string): string };
  approach(tag: string, flavour: string): string;
  tag(tag: string): string;
  flavour(tag: string): string;
  checkMoral: { good: string; grey: string; evil: string; failGood: string; failGrey: string; failEvil: string };
  warmMoral: { good: string; grey: string; evil: string };
  darkMoral: { good: string; grey: string; evil: string };
  // compiler fallbacks
  combat: string;
  moralPrompt: string;
  moralRoll: string;
  chapterEnds: string;
  continue: string;
  refuse: string;
  leavesParty(name: string): string;
  secret(s: string): string;
  role(r: string): string;
  motivations: string[];
  secrets: string[];
  voiceLines: Record<string, string[]>;
  banter: { combat_start: string[]; low_hp: string[]; victory: string[]; nsfw_after: string[] };
  locationDescriptions: Record<string, string[]>;
  creature(key: string, fallback: string): string;
  attack(id: string, fallback: string): string;
  item: Record<string, { name: string; description: string }>;
  feature: Record<string, string>;
}

const SKILL_ZH: Record<string, string> = {
  acrobatics: "杂技", animal_handling: "驯兽", arcana: "奥秘", athletics: "运动", deception: "欺瞒", history: "历史",
  insight: "洞悉", intimidation: "威吓", investigation: "调查", medicine: "医疗", nature: "自然", perception: "察觉",
  performance: "表演", persuasion: "说服", religion: "宗教", sleight_of_hand: "巧手", stealth: "隐匿", survival: "求生",
};
const SKILL_ACTION_ZH: Record<string, string> = {
  persuasion: "好言相劝，说动对方", deception: "面不改色地编个说法", intimidation: "沉下脸来，逼对方让步", performance: "亮出看家本事，镇住全场",
  insight: "不动声色地察言观色", perception: "眯起眼，细看周遭动静", investigation: "翻查线索，找出破绽", stealth: "压低身形，悄悄摸过去",
  athletics: "咬紧牙关，硬闯过去", acrobatics: "身形一晃，抢先一步", sleight_of_hand: "趁人不备，顺手牵羊", survival: "循着痕迹追下去",
  medicine: "蹲下身，替伤者处理伤口", arcana: "辨认这股魔力的来历", history: "回想这段旧事的来龙去脉", nature: "从草木鸟兽里找答案",
  religion: "借神祇之名说话", animal_handling: "伸出手，安抚那头牲口",
};
const ABILITY_ZH: Record<string, string> = { str: "力量", dex: "敏捷", con: "体质", int: "智力", wis: "感知", cha: "魅力" };

const TAG_ZH: Record<string, [string, string]> = {
  seduction: ["引诱", "一场眼神与承诺交织的慢游戏"],
  dance: ["共舞", "在众人面前贴身而热烈的一支舞"],
  wager: ["赌约", "赌注远不止钱币的一场打赌"],
  massage: ["按摩", "用熟练的双手揉开紧绷的肌肉"],
  bath: ["共浴", "在蒸汽氤氲的温泉里一同浸泡"],
  endurance: ["较劲", "比谁先认输的一场较量"],
  tease: ["撩拨", "若即若离、欲拒还迎的游戏"],
  drinking: ["斗酒", "输了要受罚的拼酒游戏"],
  roleplay: ["角色扮演", "在私密幻想里各演一角"],
  bondage: ["束缚", "事先谈妥、以信任为前提的丝带游戏"],
  dominance: ["支配", "约定好规则的主导权之争"],
  stealth_tryst: ["幽会", "绝不能被人听见的秘密幽会"],
  bargain: ["交易", "以一个人情换一个人情，条件由你开"],
  manipulation: ["操纵", "把一个心甘情愿的伴侣引向你的目的"],
  corruption: ["堕落", "睁着眼睛把一个有原则的人哄进放纵"],
  power_play: ["权力游戏", "一场约定好的命令与臣服，赌注是真的"],
  leverage: ["把柄", "用欢愉换来秘密与人情"],
  temptation: ["诱惑", "一个对方想接受却不该接受的提议"],
  flirt: ["调情", "你来我往的轻松调情"],
  performance: ["表演", "一场只献给你的表演"],
};

const ROLE_ZH: Record<string, string> = {
  tavern_keeper: "酒馆老板", bard: "吟游诗人", informant: "线人", smuggler: "走私客", guard_captain: "卫队长",
  herbalist: "草药师", dancer: "舞者", merchant: "商人", priestess: "女祭司", mercenary: "佣兵",
};

const CREATURE_ZH: Record<string, string> = {
  giant_rat: "地窖巨鼠", bandit: "拦路匪徒", thug: "收税打手", wolf: "边境野狼", cultist: "灰烬信徒",
  guard: "贪腐守卫", scout: "荆林斥候", bandit_captain: "匪帮头目", goblin: "泥沼哥布林",
};
const ATTACK_ZH: Record<string, string> = {
  bite: "啃咬", scimitar: "弯刀", light_crossbow: "轻弩", mace: "钉锤", spear: "长矛", shortsword: "短剑", longbow: "长弓",
  dagger: "匕首", shortbow: "短弓", greataxe: "巨斧", rapier: "刺剑", quarterstaff: "长棍", longsword: "长剑",
  unarmed_strike: "徒手打击", fire_bolt: "火焰箭", eldritch_blast: "魔能爆",
};

export const ZH: Strings = {
  pcName: "旅人",
  pcBio: "玩家角色：一名成年人类（或外表与人类无异的提夫林血脉）。可在开局时改名。",
  you: "你",
  hubPrompt: (loc) => `在${loc}，你打算怎么做？`,
  moveOn: "暂且作罢，先去别处看看。",
  faceFight: "拔出武器，迎上前去。",
  greetFallback: (name) => `${name}上下打量着你。`,
  recruitAsk: (name) => `开口邀请${name}与你同行。`,
  recruitLines: ["行吧，总得有人看着你别送命。", "我正等你开口呢。", "带路吧，后背交给我。"],
  outroMore: "你整理好心绪，今夜还有许多事要做。",
  outroDone: "这条线索暂且告一段落。",
  chapterRests: "故事的这一章，暂且停在这里。",
  fightWon: "最后一个敌人倒下，四周终于安静下来。",
  fightLostTutorial: "你在治疗师的手中醒来——这一仗输了，但命还在。",
  fightLost: "你醒过来，浑身是伤，颜面扫地。",
  checkTag: (skill, dc, moral) => `[${SKILL_ZH[skill] ?? ABILITY_ZH[skill] ?? skill} DC ${dc}${moral ? " + 道德骰" : ""}]`,
  checkOk: (label, c) => `${label}，奏效了：${c.length ? c.join("，") : "局面朝你倾斜"}。`,
  checkFail: (label, c) => `${label}，却落了空：${c.length ? c.join("，") : "对方没给你第二次机会"}。`,
  skillAction: (s) => SKILL_ACTION_ZH[s] ?? `凭${SKILL_ZH[s] ?? ABILITY_ZH[s] ?? s}硬闯一把`,
  fx: {
    xp: "你从中长了见识",
    gold: (n) => (n >= 0 ? `钱袋里多了${n}枚金币` : `你赔进去${-n}枚金币`),
    relUp: (name) => `${name}看你的眼神暖了几分`,
    relDown: (name) => `${name}对你冷淡下来`,
    stat: (stat, d, faction) => {
      if (stat === "charm") return d > 0 ? "你的风采更惹人注目" : "你的魅力打了折扣";
      if (stat === "stamina") return d > 0 ? "你缓过一口气" : "你累得够呛";
      if (stat === "good_evil") return d > 0 ? "你的良知站稳了脚跟" : "你离良善又远了一步";
      if (stat === "law_chaos") return d > 0 ? "你更守规矩了" : "你把规矩踩在脚下";
      if (faction) return d > 0 ? `${faction}对你刮目相看` : `${faction}记下了你这一笔`;
      return d > 0 ? "你占了上风" : "你吃了点亏";
    },
    modifier: (label, key, d) => `「${label}」让你接下来的${SKILL_ZH[key.split(":")[1] ?? ""] ?? ABILITY_ZH[key.split(":")[1] ?? ""] ?? "行动"}${d > 0 ? "更顺手" : "更吃力"}`,
    join: "，",
    none: "",
    edge: (ok, label) => (ok ? `对方的防备松动了，「${label}」替你抢到了先机` : `对方看穿了你的意图，局面一下子僵住`),
  },
  itWorks: "成功了。",
  itFails: "没能成功。",
  rattled: "心神不宁",
  afterglow: "余韵",
  flustered: "面红耳赤",
  leverage: "把柄在手",
  skill: (s) => SKILL_ZH[s] ?? s,
  ability: (a) => ABILITY_ZH[a] ?? a,
  tutorialPrefix: "教学战：",
  and: "与",
  exitTo: (name) => `前往${name}`,
  branchSummary: (title, path) => `${title}（${path === "heroic" ? "善之路" : path === "evil" ? "恶之路" : "中立之路"}）`,
  reactPos: (name) => `${name}点点头：「换我也会这么做。」`,
  reactNeg: (name) => `${name}皱起眉：「这笔账我记下了。」`,
  nsfwTitle: (tag, who) => `与${who}${TAG_ZH[tag]?.[0] ?? "共度良宵"}`,
  nsfwSummary: (flavour, dark) => `${flavour}（${dark ? "双方自愿，但道德上灰暗" : "双方自愿"}；仅限成年人）。`,
  nsfwSuccess: (who) => `你与${who}之间的气氛顺理成章地升温。`,
  nsfwFailure: (who) => `${who}还没被打动，这次婉拒了你。`,
  refuseWarm: { label: (who) => `今晚不了——温柔地婉拒${who}`, text: (who) => `${who}笑得有些落寞，你们之间似乎冷了几分。` },
  refuseDark: { label: (who) => `回绝${who}`, text: (who) => `你转身拒绝了这笔交易。${who}不会忘记这份冷落，想促成此事的人也不会。` },
  altWarm: { label: (who) => `只和${who}喝一杯，聊聊天`, ok: (who) => `一个时辰的闲谈，你对${who}的了解胜过旁人一整周。`, fail: "话题始终没能聊热。" },
  altDark: { label: (who) => `和${who}只谈生意`, ok: "白纸黑字的一笔交易，仅此而已——但有利可图。", fail: (who) => `${who}觉得你无趣，开出了更苛刻的条件。` },
  approach: (tag, flavour) => `${TAG_ZH[tag]?.[0] ?? "亲近"}：${flavour}`,
  tag: (tag) => TAG_ZH[tag]?.[0] ?? "亲密",
  flavour: (tag) => TAG_ZH[tag]?.[1] ?? "气氛恰到好处",
  checkMoral: {
    good: "你做成了——而且做得光明磊落。", grey: "你做成了，没人多问一句。", evil: "你靠恐吓与把柄做成了这件事。",
    failGood: "你失败了，但众人都看见你试图做正确的事。", failGrey: "你失败了，疲惫地离开。", failEvil: "你失败后迁怒于人，这件事被记住了。",
  },
  warmMoral: { good: "温柔而慷慨，你们之间的信任更深了。", grey: "只为欢愉本身，不问明天。", evil: "你暗中计较得失，拿走的比给出的多。" },
  darkMoral: { good: "你在利用对方之前停了手。", grey: "一场公平交易——你这样告诉自己，何况对方也同意了。", evil: "你把对方心甘情愿的臣服变成了要挟的把柄，消息传开了。" },
  combat: "战斗！",
  moralPrompt: "你的心更偏向哪一边？",
  moralRoll: "顺从本心",
  chapterEnds: "本章结束。",
  continue: "继续",
  refuse: "拒绝。",
  leavesParty: (name) => `${name}受够了，离开了队伍。`,
  secret: (s) => `秘密：${s}`,
  role: (r) => ROLE_ZH[r] ?? r.replace(/_/g, " "),
  motivations: [
    "在边境税吏回来之前，让{loc}还清欠债",
    "查出是谁一直在克扣商队的过路费",
    "挽回一桩旧丑闻里丢掉的名声",
    "攒够钱买一张出境的船票",
    "替一位秘密情人躲开巡夜的卫兵",
    "在整个{loc}面前压过宿敌一头",
    "还清欠一位危险金主的债",
    "查明失踪手足的真相",
  ],
  secrets: [
    "一直在偷偷给路上的匪帮交保护费",
    "曾经替全镇人都痛恨的那位领主效力",
    "暗中记着一本账：每个人欠下的债，和人情",
    "并不像自己说的那样忠于边境守卫",
    "一直在替难民伪造通行文书",
  ],
  voiceLines: {
    teasing: ["迷路了，旅人？还是专门来招惹漂亮面孔的？", "你脸红得真快，我喜欢。"],
    dry_wit: ["又来一位英雄，真好。小心脚下，上一位就是在这儿流的血。", "我见过比你胆大的醉鬼。"],
    warm: ["坐，快坐——你看起来像是被这条路嚼过一遍。", "第一杯我请，第二杯咱们再谈。"],
    formal: ["劳驾，请说明你来此地的事由。", "在这里，客气不要钱，别的都要。"],
    flirtatious: ["再待一会儿吧，夜还长，酒也还新。", "要我带你四处看看，也不是不行。"],
    blunt: ["要么付钱，要么喝酒，要么走人。", "你会打？好，我们正缺这样的人。"],
    melancholic: ["边境记得每一个从这里走过的人。", "有些夜里，这里的歌听起来像是告别。"],
    playful: ["赌一枚银币，你跳舞赢不了我。", "哟，新面孔。让我看看你有几斤几两。"],
  },
  banter: {
    combat_start: ["站我后面。", "速战速决吧。", "总算有点意思了。"],
    low_hp: ["我受伤了——掩护我！", "可不能就这样倒下……"],
    victory: ["酒钱你出。", "干得不赖，搭档。"],
    nsfw_after: ["下次还要。尽快。", "你可真让人意外。"],
  },
  locationDescriptions: {
    interior: [
      "灯火洒在雕花的木梁上，空气里飘着香料酒与烟斗的味道。",
      "矮桌围着下沉的火塘挤在一起，二楼回廊俯瞰着整个大堂。",
      "丝绸屏风把房间隔成一个个私密小间，每间只点一盏琉璃灯。",
    ],
    exterior: ["挂满灯笼的栈道在树干之间蜿蜒，被夜露打得湿滑。", "长满青苔的石板广场上，商队在守卫的注视下卸货。"],
    district: ["摊位、神龛与阶梯层层叠叠，一直攀上边境的巨树。", "狭窄的巷子里挤满商贩与赌徒，各地的钱币与规矩彼此磕碰。"],
    wilderness: ["古道穿过银色树皮的林子，前方不远处，狼群在彼此呼应。", "蕨草吞没了小径，断裂的车轮标出上一次伏击的位置。"],
    dungeon: ["潮湿的石壁、古老的根须隧道，黑暗中传来滴水声。", "被遗忘的地窖，墙上刻满走私客的记账划痕。"],
  },
  creature: (key, fallback) => CREATURE_ZH[key] ?? fallback,
  attack: (id, fallback) => ATTACK_ZH[id] ?? fallback,
  item: { potion_healing: { name: "治疗药水", description: "恢复 2d4+2 点生命值（SRD 5.1）。" } },
  feature: { second_wind: "回气" },
};

const SKILL_EN = (s: string) => s.replace(/_/g, " ");
export const EN: Strings = {
  pcName: "Wanderer",
  pcBio: "The player character: an adult human (or tiefling bloodline of fully human appearance). Rename at the start of play.",
  you: "you",
  hubPrompt: (loc) => `What do you do at ${loc}?`,
  moveOn: "Move on.",
  faceFight: "Face what's coming.",
  greetFallback: (name) => `${name} looks you over.`,
  recruitAsk: (name) => `Ask ${name} to join you.`,
  recruitLines: ["Fine. Someone has to keep you alive.", "I was hoping you'd ask.", "Lead on — I'll watch your back."],
  outroMore: "You gather yourself; there is more to do tonight.",
  outroDone: "That thread is tied off, for now.",
  chapterRests: "For now, this part of the story rests.",
  fightWon: "The last of them falls. The room breathes again.",
  fightLostTutorial: "You wake to a healer's hands — the fight was lost, but not your life.",
  fightLost: "You come to, bruised and robbed of your pride.",
  checkTag: (skill, dc, moral) => `[${skill} DC ${dc}${moral ? " + moral die" : ""}]`,
  checkOk: (label, c) => `${label} — it works: ${c.length ? c.join("; ") : "the moment tips your way"}.`,
  checkFail: (label, c) => `${label} — it falls flat: ${c.length ? c.join("; ") : "you get no second chance"}.`,
  skillAction: (s) => `Lean on ${SKILL_EN(s)} and press your case`,
  fx: {
    xp: "you learn from it",
    gold: (n) => (n >= 0 ? `${n} gold richer` : `${-n} gold poorer`),
    relUp: (name) => `${name} warms to you`,
    relDown: (name) => `${name} cools toward you`,
    stat: (stat, d, faction) => (faction ? `${faction} ${d > 0 ? "thinks better of you" : "marks it against you"}` : `${SKILL_EN(stat)} ${d > 0 ? "rises" : "drops"}`),
    modifier: (label, key, d) => `"${label}" makes your next ${SKILL_EN(key.split(":")[1] ?? "action")} ${d > 0 ? "easier" : "harder"}`,
    join: "; ",
    none: "",
    edge: (ok) => (ok ? "their guard drops and you seize the initiative" : "they see through you and the moment hardens against you"),
  },
  itWorks: "It works.",
  itFails: "It doesn't work.",
  rattled: "Rattled",
  afterglow: "Afterglow",
  flustered: "Flustered",
  leverage: "Leverage",
  skill: (s) => SKILL_EN(s).replace(/\b\w/g, (c) => c.toUpperCase()),
  ability: (a) => a.toUpperCase(),
  tutorialPrefix: "Tutorial: ",
  and: " & ",
  exitTo: (name) => `To ${name}`,
  branchSummary: (title, path) => `${title}. (${path} path)`,
  reactPos: (name) => `${name} nods. "I'd have done the same."`,
  reactNeg: (name) => `${name} frowns. "I won't forget this."`,
  nsfwTitle: (tag, who) => `${SKILL_EN(tag).replace(/\b\w/g, (c) => c.toUpperCase())} with ${who}`,
  nsfwSummary: (flavour, dark) => `${flavour} (${dark ? "consensual, morally dark" : "consensual"}; adults only).`,
  nsfwSuccess: (who) => `It goes your way with ${who}.`,
  nsfwFailure: (who) => `${who} is not won over and turns you down, for now.`,
  refuseWarm: { label: (who) => `Not tonight — let ${who} down gently.`, text: (who) => `${who} takes it with a rueful smile, but something cools between you.` },
  refuseDark: { label: (who) => `Turn ${who} down.`, text: (who) => `You walk away from the offer. ${who} will not forget the snub, and neither will the people who wanted this deal.` },
  altWarm: { label: (who) => `Share a drink with ${who} and just talk.`, ok: (who) => `You learn more about ${who} in an hour than in a week.`, fail: "The conversation never quite catches." },
  altDark: { label: (who) => `Keep it to business with ${who}.`, ok: "A deal on paper, nothing more. It pays.", fail: (who) => `${who} finds you dull and drives a harder bargain.` },
  approach: (tag, flavour) => `${SKILL_EN(tag).replace(/\b\w/g, (c) => c.toUpperCase())}: ${flavour}`,
  tag: (tag) => SKILL_EN(tag),
  flavour: (tag) => EN_FLAVOUR[tag] ?? SKILL_EN(tag),
  checkMoral: {
    good: "You succeed — and do it the decent way.", grey: "You succeed, no questions asked.", evil: "You succeed by leaning on fear and leverage.",
    failGood: "You fail, but people saw you try to do right.", failGrey: "You fail and walk away tired.", failEvil: "You fail and lash out; it is remembered.",
  },
  warmMoral: { good: "Tender and generous; trust deepens.", grey: "Pleasure for its own sake.", evil: "You keep score and take more than you give." },
  darkMoral: { good: "You stop short of using what they gave you.", grey: "A fair trade, you tell yourself, and they agreed to it.", evil: "You turn their eager surrender into a hold over them, and word spreads." },
  combat: "Combat!",
  moralPrompt: "Which way do you lean?",
  moralRoll: "Follow your conscience",
  chapterEnds: "The chapter ends.",
  continue: "Continue",
  refuse: "Refuse.",
  leavesParty: (name) => `${name} has had enough and leaves the party.`,
  secret: (s) => `Secret: ${s}`,
  role: (r) => r,
  motivations: [
    "keep the {loc} out of debt before the border tax collector returns",
    "find out who has been skimming the caravan tolls",
    "win back a reputation lost in an old scandal",
    "earn enough coin to buy passage beyond the border",
    "protect a secret lover from the watch",
    "outshine a rival in front of the whole {loc}",
    "repay a debt owed to a dangerous patron",
    "learn the truth about a missing sibling",
  ],
  secrets: [
    "is quietly paying protection money to the bandits on the road",
    "once served the very lord the town despises",
    "keeps a ledger of everyone's debts — and favours",
    "is not as loyal to the border wardens as they claim",
    "has been forging travel writs for refugees",
  ],
  voiceLines: {
    teasing: ["Lost, traveller? Or just looking for trouble with a pretty face?", "You blush easily. I like that."],
    dry_wit: ["Another hero. Wonderful. Mind the floor, the last one bled on it.", "I've seen braver drunks."],
    warm: ["Sit, sit — you look like the road chewed you up.", "First cup is on the house. The second, we'll talk."],
    formal: ["State your business at the border, if you would.", "Courtesy costs nothing here. Everything else does."],
    flirtatious: ["Stay a while longer. The night is young and so is the wine.", "I could be persuaded to show you around."],
    blunt: ["Pay, drink, or leave.", "You fight? Good. We need someone who does."],
    melancholic: ["The border remembers everyone who crosses it.", "Some nights the songs here sound like goodbyes."],
    playful: ["Bet you a silver you can't out-dance me.", "Ooh, a new face. Let's see what you're made of."],
  },
  banter: {
    combat_start: ["Stay behind me.", "Let's make this quick.", "Finally, something fun."],
    low_hp: ["I'm hurt — cover me!", "Not like this..."],
    victory: ["Drinks are on you.", "Not bad, partner."],
    nsfw_after: ["We should do that again. Soon.", "You're full of surprises."],
  },
  locationDescriptions: {
    interior: [
      "Lantern light spills over carved rootwood beams; the air smells of spiced wine and pipe smoke.",
      "Low tables crowd a sunken hearth, and a balcony of woven branches looks down on the common room.",
      "Silk partitions divide the room into private nooks, each lit by a single moth-glass lamp.",
    ],
    exterior: ["Lantern-strung walkways wind between the trunks, slick with evening dew.", "A moss-cobbled square where caravans unload under the watchful eyes of elven wardens."],
    district: ["A tangle of stalls, shrines and stairways climbing the great trees at the edge of the border.", "Narrow lanes of traders and gamblers, where human coin and elven custom uneasily mix."],
    wilderness: ["The old road runs beneath silver-barked trees; somewhere ahead, wolves call to each other.", "Ferns swallow the trail; broken wagon wheels mark where the last ambush happened."],
    dungeon: ["Damp stone, old root-tunnels and the drip of water in the dark.", "A forgotten cellar whose walls are scratched with smugglers' tallies."],
  },
  creature: (_key, fallback) => fallback,
  attack: (_id, fallback) => fallback,
  item: { potion_healing: { name: "Potion of Healing", description: "Restores 2d4+2 HP (SRD 5.1)." } },
  feature: { second_wind: "Second Wind" },
};

const EN_FLAVOUR: Record<string, string> = {
  seduction: "a slow game of glances and promises", dance: "a close, heated dance in front of the crowd", wager: "a bet where the stakes are more than coin",
  massage: "easing knotted muscles with practised hands", bath: "a shared soak in the steaming root-baths", endurance: "a contest of who gives in first",
  tease: "a game of almost-touches and denials", drinking: "a drinking game with forfeits", roleplay: "playing parts in a private fantasy",
  bondage: "silk ties and trust, negotiated up front", dominance: "a negotiated struggle for control", stealth_tryst: "a tryst that must not be overheard",
  bargain: "a favour traded for a favour, terms set by you", manipulation: "a willing partner steered toward your ends",
  corruption: "coaxing a principled partner, eyes open, into indulgence", power_play: "an agreed game of command and surrender with real stakes",
  leverage: "pleasure freely traded for secrets and favours", temptation: "an offer they want to accept and should not",
};

export function strings(lang: string): Strings {
  return isZh(lang) ? ZH : EN;
}
