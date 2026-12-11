import type { Skill } from "../ir/types";
import {
  CHECK_MORAL_ZH, DARK_MORAL_ZH, EDGE_ZH, intimateExitsZh, moralAskZh, moralCodasZh, NSFW_FAILURE_ZH, NSFW_MORAL_CODAS_ZH, NSFW_SUCCESS_ZH, WARM_MORAL_ZH,
  type AltExit, type IntimateKind, type MoralScene, type RefuseExit,
} from "./zh-variety";

export type { IntimateKind, MoralScene } from "./zh-variety";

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
  /** `i` rotates the wording per beat so scenes don't repeat each other. */
  hubPrompt(loc: string, i: number, npc?: string): string;
  moveOn(loc: string, i: number): string;
  /** Exit choice addressed to the beat's NPC. */
  moveOnNpc(npc: string, loc: string, i: number): string;
  /** Route line of a path switch: the player recalls the path they chose. */
  recallPath(path: string, i: number): string;
  /** Route line of a flag variant: the player recalls something from earlier. */
  recallPast(i: number): string;
  /** Route line for players whose path skips a path-locked fight. */
  skipFight(i: number): string;
  /** Narration before a path-locked fight's routes. */
  fightLooms(i: number): string;
  faceFight(i: number): string;
  greetFallback(name: string, i: number): string;
  recruitAsk(name: string): string;
  recruitLines: string[];
  outroMore(loc: string, i: number): string;
  outroDone(loc: string, i: number): string;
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
    xp: string; gold(n: number): string; relUp(name: string, i: number): string; relDown(name: string, i: number): string;
    stat(stat: string, delta: number, faction?: string): string; modifier(label: string, key: string, delta: number): string; join: string; none: string;
    /** Used when no effect names a social or stat change, so the result still says what shifted. */
    edge(ok: boolean, i: number, social: boolean): string;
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
  /** Intimate titles in preference order: tag-specific first, then partner-rotated fallbacks; callers take the first one the pack hasn't used. */
  nsfwTitles(tags: string[], who: string): string[];
  nsfwSummary(flavour: string, dark: boolean, who: string): string;
  /** `i` rotates the wording so partners don't share one line. */
  nsfwSuccess(who: string, i: number): string;
  nsfwFailure(who: string, i: number): string;
  /** Refuse / non-sexual alternate exits that fit the kind of moment, each a coherent label + outcome set. */
  intimateExits(kind: IntimateKind, who: string, loc: string): { alternates: AltExit[]; refusals: RefuseExit[] };
  /** Intimate approach choice: an action with a stance toward the partner. `i` keeps two approaches distinct. */
  approach(tag: string, who: string, i: number): string;
  tag(tag: string): string;
  flavour(tag: string): string;
  /** Rotated per beat (`checkMoralTable` picks by beat order). */
  checkMoral: Record<"good" | "grey" | "evil" | "failGood" | "failGrey" | "failEvil", string[]>;
  /** Closing clauses that extend a spent moral-die pool; `loc` is the beat's place. */
  moralCodas(loc: string): Record<"good" | "grey" | "evil" | "failGood" | "failGrey" | "failEvil", string[]>;
  nsfwMoralCodas: Record<"good" | "grey" | "evil", string[]>;
  warmMoral: Record<"good" | "grey" | "evil", string[]>;
  darkMoral: Record<"good" | "grey" | "evil", string[]>;
  /** Prompt over a beat's moral roll, written for its situation; callers pick the least-used. */
  moralAsk(scene: MoralScene): string[];
  // compiler fallbacks
  combat: string;
  /** Compiler fallback for a moral node without text (hand-built models). */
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

export const rot = <T>(xs: T[], i: number): T => xs[((i % xs.length) + xs.length) % xs.length]!;
export const hashOf = (s: string): number => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7);

const TAG_ACTION_ZH: Record<string, (who: string) => string> = {
  seduction: (w) => `压低声音，凑到${w}耳边说一句只有两人懂的话。`,
  dance: (w) => `牵起${w}的手，带进人群中央的那支舞。`,
  wager: (w) => `笑着跟${w}再加一注——这次赌的不是钱。`,
  massage: (w) => `让${w}趴好，替对方揉开肩上的结。`,
  bath: (w) => `解开外衣，跟着${w}一起踏进热水。`,
  endurance: (w) => `迎着${w}的目光，看谁先撑不住。`,
  tease: (w) => `欲擒故纵，偏不让${w}如愿。`,
  drinking: (w) => `把酒杯推到${w}面前：「输的人听赢的。」`,
  roleplay: (w) => `顺着${w}编的戏，把自己的角色演到底。`,
  bondage: (w) => `先和${w}约好暗号，再系上那条丝带。`,
  dominance: (w) => `握住主导权，看${w}肯不肯让。`,
  stealth_tryst: (w) => `拉着${w}躲进没人的角落，屏住呼吸。`,
  bargain: (w) => `把条件说清楚，和${w}各取所需。`,
  manipulation: (w) => `顺着${w}的心意说下去，一步步把话题引到你要的地方。`,
  corruption: (w) => `再递给${w}一杯，看对方的原则还能撑多久。`,
  power_play: (w) => `立下规矩，让${w}心甘情愿地听你的。`,
  leverage: (w) => `一边温存，一边从${w}嘴里套出你要的秘密。`,
  flirt: (w) => `顺着${w}的话头，半真半假地撩回去。`,
  performance: (w) => `请${w}只为你一个人再表演一次。`,
  tender: (w) => `握住${w}的手，什么也不说。`,
};

const TAG_TITLE_ZH: Record<string, (who: string) => string> = {
  seduction: (w) => `引诱${w}`, dance: (w) => `邀${w}共舞`, wager: (w) => `和${w}打个私密的赌`, massage: (w) => `替${w}揉开肩背`,
  bath: (w) => `与${w}共浴`, endurance: (w) => `和${w}较一较劲`, tease: (w) => `撩拨${w}`, drinking: (w) => `和${w}斗酒`,
  roleplay: (w) => `陪${w}演一出戏`, bondage: (w) => `与${w}玩丝带游戏`, dominance: (w) => `和${w}争夺主导`,
  stealth_tryst: (w) => `与${w}秘密幽会`, bargain: (w) => `和${w}做一笔私下交易`, manipulation: (w) => `把${w}引向你的目的`,
  corruption: (w) => `哄${w}放纵一回`, power_play: (w) => `与${w}立下主从之约`, leverage: (w) => `用一夜温存换${w}的秘密`,
  flirt: (w) => `与${w}调情`, performance: (w) => `请${w}为你表演`, tender: (w) => `与${w}温存`, romance: (w) => `与${w}共度良宵`,
  devotion: (w) => `向${w}许下心意`, confession: (w) => `向${w}表白`, comfort: (w) => `留下来陪着${w}`, kiss: (w) => `吻${w}`,
  grief: (w) => `陪${w}把旧伤说出口`, rough_tender: (w) => `任${w}粗手粗脚地把你拥紧`, slow_burn: (w) => `和${w}把没说完的话说到天亮`,
  rooftop: (w) => `和${w}爬上屋顶吹夜风`, lighthouse: (w) => `在灯塔顶上陪${w}守夜`, temptation: (w) => `接下${w}递来的那杯酒`,
};
const TITLE_FALLBACK_ZH = [
  (w: string) => `留下来陪${w}到天亮`, (w: string) => `跟${w}去没人打扰的地方`, (w: string) => `吹熄灯，把${w}拉近`,
  (w: string) => `答应${w}今晚不走`, (w: string) => `把今夜交给${w}`, (w: string) => `与${w}共度良宵`,
];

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
  tender: ["温存", "不急不躁、只属于两个人的温柔"],
  romance: ["浪漫", "河风、灯影和一句迟来的真心话"],
  devotion: ["倾心", "一份说出口就收不回的心意"],
  confession: ["表白", "憋了很久的那句话"],
  comfort: ["慰藉", "在对方最难熬的夜里陪着"],
  kiss: ["亲吻", "一个比言语更直白的吻"],
};

/** Display names of adult-beat tags (亲密 vocabulary); prose must not use them as labels. */
export const TAG_NAMES_ZH = Object.values(TAG_ZH).map(([name]) => name);

const ROLE_ZH: Record<string, string> = {
  tavern_keeper: "酒馆老板", bard: "吟游诗人", informant: "线人", smuggler: "走私客", guard_captain: "卫队长",
  herbalist: "草药师", dancer: "舞者", merchant: "商人", priestess: "女祭司", mercenary: "佣兵",
  antagonist: "幕后对头", villain: "恶人", rival: "对手", ally: "盟友", fixer: "掮客", broker: "中间人", patron: "金主",
  mentor: "引路人", guide: "向导", guard: "守卫", soldier: "士兵", noble: "贵族", official: "官吏", tax_collector: "税吏",
  ferryman: "船夫", captain: "船长", sailor: "水手", thief: "窃贼", assassin: "刺客", spy: "密探", priest: "祭司",
  healer: "医者", scholar: "学者", hunter: "猎人", innkeeper: "店主", blacksmith: "铁匠", farmer: "农夫", love_interest: "心上人",
  quest_giver: "委托人", victim: "受害者", witness: "目击者", leader: "首领", enforcer: "打手", lieutenant: "副手",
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
  hubPrompt: (loc, i, npc) => rot(npc ? [
    `${npc}抱着胳膊等你开口，${loc}里的嘈杂像是一下子远了。`,
    `${npc}的目光落在你身上，没有催，也没有移开。`,
    `${loc}里人来人往，${npc}却只看着你，像在掂量你的分量。`,
    `${npc}把杯子往你面前推了推：「说吧，你想要什么？」`,
  ] : [
    `${loc}的灯火摇晃，每个角落都像藏着一句没说出口的话。`,
    `风从${loc}穿过，带着潮气和陌生人的低语。`,
    `${loc}安静得过分，你听得见自己的心跳。`,
    `${loc}里的人都在忙自己的事，没人注意到你——暂时。`,
  ], i),
  moveOn: (loc, i) => rot([
    `把${loc}的事先搁下，转身离开。`,
    `不再多留，推开门走出${loc}。`,
    `记下这里的每一张脸，改日再来算账。`,
    `该听的都听到了，抬脚走人。`,
    `朝暗处点点头，悄悄退出${loc}。`,
    `拍拍衣襟上的灰，去下一个地方碰运气。`,
    `今晚到此为止，${loc}跑不了。`,
    `丢下一枚铜币，头也不回地离开。`,
  ], i),
  moveOnNpc: (npc, loc, i) => rot([
    `朝${npc}点点头，起身离开${loc}。`,
    `把${npc}的话记在心里，先走一步。`,
    `「改天再聊。」你冲${npc}抬了抬下巴，转身出门。`,
    `留${npc}一个人在${loc}，你还有别处要去。`,
    `不等${npc}再开口，你已经走到了门边。`,
    `你没接${npc}的话茬，丢下一句「回头见」便走。`,
  ], i),
  recallPath: (path, i) => rot(path === "heroic" ? [
    "你没忘记自己为什么走到这里：护住该护的人。",
    "想起自己许下的承诺，你挺直了背。",
    "心里那杆秤还在，你朝该站的那一边走去。",
  ] : path === "evil" ? [
    "你记得自己要的是什么，也记得为此付过的代价。",
    "这一路你没心软过，今天也不打算。",
    "别人的规矩是别人的；你只认自己开的价。",
  ] : [
    "你定了定神，把心思收回眼前。",
    "深吸一口气，你迈步向前。",
    "先看清局面，再决定站哪一边。",
  ], i),
  recallPast: (i) => rot(["你想起之前留下的那笔账。", "旧事还在心头，你没法装作不知道。", "有些事，你记得比谁都清楚。", "你没忘记那一夜发生过什么。"], i),
  fightLooms: (i) => rot(["空气一下子绷紧了，有人的手按上了刀柄。", "对面的人慢慢围了上来。", "灯影里亮起一线刀光。"], i),
  skipFight: (i) => rot(["这场架不归你打，你绕了过去。", "刀光留给别人，你从侧门溜走。", "你看了一眼混战，转身走另一条路。"], i),
  faceFight: (i) => rot(["拔出武器，迎上前去。", "把同伴挡在身后，先动手的人是你。", "握紧兵刃，等对方先露破绽。", "不跟他们废话了，动手。", "深吸一口气，踏进刀光里。"], i),
  greetFallback: (name, i) => rot([`${name}上下打量着你。`, `${name}抬眼看你，没先开口。`, `${name}朝你点了点头，等你说话。`, `${name}放下手里的活，转过身来。`], i),
  recruitAsk: (name) => `开口邀请${name}与你同行。`,
  recruitLines: ["行吧，总得有人看着你别送命。", "我正等你开口呢。", "带路吧，后背交给我。"],
  outroMore: (loc, i) => rot([
    `${loc}在你身后合上了门，夜还长。`,
    `你把刚听到的话在心里又过了一遍，脚步没停。`,
    `身后${loc}的喧哗渐渐低下去，前路的灯一盏盏亮起。`,
    `你摸了摸怀里的东西，确认它还在，然后走进夜色。`,
    `有人在${loc}门口目送你离开，你没有回头。`,
  ], i),
  outroDone: (loc, i) => rot([
    `${loc}的事算是了结了，至少今晚是。`,
    `你在${loc}留下的痕迹，迟早会有人发现。`,
    `这一页翻过去了，可${loc}的人不会忘记你。`,
  ], i),
  chapterRests: "故事的这一章，暂且停在这里。",
  fightWon: "最后一个敌人倒下，四周终于安静下来。",
  fightLostTutorial: "你在治疗师的手中醒来——这一仗输了，但命还在。",
  fightLost: "你醒过来，浑身是伤，颜面扫地。",
  checkTag: (skill, dc, moral) => `[${SKILL_ZH[skill] ?? ABILITY_ZH[skill] ?? "检定"}·难度${dc}${moral ? "·道德骰" : ""}]`,
  checkOk: (_label, c) => `${c.length ? c.join("，") : "局面朝你倾斜"}。`,
  checkFail: (_label, c) => `${c.length ? c.join("，") : "对方没给你第二次机会"}。`,
  skillAction: (s) => SKILL_ACTION_ZH[s] ?? `凭${SKILL_ZH[s] ?? ABILITY_ZH[s] ?? s}硬闯一把`,
  fx: {
    xp: "你从中长了见识",
    gold: (n) => (n >= 0 ? `钱袋里多了${n}枚金币` : `你赔进去${-n}枚金币`),
    relUp: (name, i) => rot([`${name}看你的眼神暖了几分`, `${name}嘴角一松，算是认下了你`, `${name}往你这边挪了挪`, `${name}头一回冲你笑了笑`, `${name}把你的好记在了心里`], i),
    relDown: (name, i) => rot([`${name}对你冷淡下来`, `${name}别过脸去，不再看你`, `${name}的语气里结了一层霜`, `${name}把这笔账记在了你头上`, `${name}退开半步，和你拉开了距离`], i),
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
    edge: (ok, i, social) => rot(social ? (ok ? EDGE_ZH.socialOk : EDGE_ZH.socialFail) : ok ? EDGE_ZH.physicalOk : EDGE_ZH.physicalFail, i),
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
  nsfwTitles: (tags, who) => [
    ...tags.map((t) => TAG_TITLE_ZH[t]?.(who)).filter((x): x is string => !!x),
    ...TITLE_FALLBACK_ZH.map((_, k) => rot(TITLE_FALLBACK_ZH, hashOf(who) + k)(who)),
  ],
  nsfwSummary: (flavour, dark, who) => (dark
    ? `${who}把条件摆在你面前——${flavour}。两个成年人，各取所需，答不答应全在你。`
    : `${who}的目光在你身上停了片刻——${flavour}，只等你一句话。`),
  nsfwSuccess: (who, i) => rot(NSFW_SUCCESS_ZH, i)(who),
  nsfwFailure: (who, i) => rot(NSFW_FAILURE_ZH, i)(who),
  intimateExits: intimateExitsZh,
  approach: (tag, who, i) => TAG_ACTION_ZH[tag]?.(who) ?? rot([`放慢节奏，先陪${who}说说心里话。`, `不再绕弯子，直接向${who}表明心意。`], i),
  tag: (tag) => TAG_ZH[tag]?.[0] ?? "亲密",
  flavour: (tag) => TAG_ZH[tag]?.[1] ?? "两人之间有什么正悄悄改变",
  checkMoral: CHECK_MORAL_ZH,
  warmMoral: WARM_MORAL_ZH,
  darkMoral: DARK_MORAL_ZH,
  moralAsk: moralAskZh,
  moralCodas: moralCodasZh,
  nsfwMoralCodas: NSFW_MORAL_CODAS_ZH,
  combat: "战斗！",
  moralPrompt: "你的心更偏向哪一边？",
  moralRoll: "顺从本心",
  chapterEnds: "本章结束。",
  continue: "继续",
  refuse: "拒绝。",
  leavesParty: (name) => `${name}受够了，离开了队伍。`,
  secret: (s) => `秘密：${s}`,
  role: (r) => ROLE_ZH[r] ?? (/[A-Za-z]/.test(r) ? "本地人" : r),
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
  item: { potion_healing: { name: "治疗药水", description: "一口饮尽，恢复 2d4+2 点生命值。" } },
  feature: { second_wind: "回气" },
};

const SKILL_EN = (s: string) => s.replace(/_/g, " ");
export const EN: Strings = {
  pcName: "Wanderer",
  pcBio: "The player character: an adult human (or tiefling bloodline of fully human appearance). Rename at the start of play.",
  you: "you",
  hubPrompt: (loc, i, npc) => rot(npc ? [`${npc} waits for you to speak; the noise of ${loc} fades.`, `${npc} watches you, weighing you up.`] : [`Lamplight wavers across ${loc}; every corner hides a word unsaid.`, `${loc} is quiet. Too quiet.`], i),
  moveOn: (loc, i) => rot([`Leave ${loc} behind for now.`, `Nod to the shadows and slip out of ${loc}.`, `You've heard enough. Walk away.`, `Flip a copper on the table and go.`], i),
  moveOnNpc: (npc, loc, i) => rot([`Nod to ${npc} and leave ${loc}.`, `Keep ${npc}'s words in mind and go.`, `"Another time," you tell ${npc}, and walk out.`, `Leave ${npc} to ${loc}; you have elsewhere to be.`], i),
  recallPath: (path, i) => rot(path === "heroic"
    ? ["You remember why you came: to protect the people who need it.", "You think of the promise you made and stand a little straighter."]
    : path === "evil"
      ? ["You remember what you're after, and what it has already cost.", "You haven't gone soft so far. Today won't be the day."]
      : ["You steady yourself and look at what's in front of you.", "One breath, and you step forward."], i),
  recallPast: (i) => rot(["You remember what was left unsettled.", "Some things you remember better than anyone."], i),
  fightLooms: (i) => rot(["The air tightens; a hand drifts to a hilt.", "They start to close in.", "Steel glints in the lamplight."], i),
  skipFight: (i) => rot(["This fight isn't yours; you go around it.", "You leave the blades to others and slip past."], i),
  faceFight: (i) => rot(["Face what's coming.", "Step in front of your companions and strike first.", "Grip your weapon and wait for an opening."], i),
  greetFallback: (name, i) => rot([`${name} looks you over.`, `${name} glances up and waits.`, `${name} nods and lets you speak first.`], i),
  recruitAsk: (name) => `Ask ${name} to join you.`,
  recruitLines: ["Fine. Someone has to keep you alive.", "I was hoping you'd ask.", "Lead on — I'll watch your back."],
  outroMore: (loc, i) => rot([`${loc}'s door swings shut behind you; the night is long.`, `You turn what you heard over in your head and keep walking.`, `The noise of ${loc} fades behind you.`], i),
  outroDone: (loc, i) => rot([`That's ${loc} settled, for tonight.`, `What you left in ${loc} will be found sooner or later.`], i),
  chapterRests: "For now, this part of the story rests.",
  fightWon: "The last of them falls. The room breathes again.",
  fightLostTutorial: "You wake to a healer's hands — the fight was lost, but not your life.",
  fightLost: "You come to, bruised and robbed of your pride.",
  checkTag: (skill, dc, moral) => `[${skill} DC ${dc}${moral ? " + moral die" : ""}]`,
  checkOk: (_label, c) => `It lands: ${c.length ? c.join("; ") : "the moment tips your way"}.`,
  checkFail: (_label, c) => `It falls flat: ${c.length ? c.join("; ") : "you get no second chance"}.`,
  skillAction: (s) => `Lean on ${SKILL_EN(s)} and press your case`,
  fx: {
    xp: "you learn from it",
    gold: (n) => (n >= 0 ? `${n} gold richer` : `${-n} gold poorer`),
    relUp: (name, i) => rot([`${name} warms to you`, `${name} almost smiles`, `${name} will remember the favour`], i),
    relDown: (name, i) => rot([`${name} cools toward you`, `${name} looks away`, `${name} won't forget this`], i),
    stat: (stat, d, faction) => (faction ? `${faction} ${d > 0 ? "thinks better of you" : "marks it against you"}` : `${SKILL_EN(stat)} ${d > 0 ? "rises" : "drops"}`),
    modifier: (label, key, d) => `"${label}" makes your next ${SKILL_EN(key.split(":")[1] ?? "action")} ${d > 0 ? "easier" : "harder"}`,
    join: "; ",
    none: "",
    edge: (ok, i, social) => rot(social
      ? ok ? ["their guard drops and you seize the initiative", "they hesitate, then give a little ground", "that lands; something changes in their eyes"] : ["they see through you and the moment hardens", "a cold laugh cuts you off", "they wave you away and won't say another word"]
      : ok ? ["steady hands; it goes better than planned", "nobody notices a thing", "you make it with a heartbeat to spare"] : ["a slip, a noise, and every head turns your way", "so close, and the chance slides away", "you push too hard and make it worse"], i),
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
  nsfwTitles: (tags, who) => [
    ...tags.map((t) => `${SKILL_EN(t).replace(/\b\w/g, (c) => c.toUpperCase())} with ${who}`),
    `Stay with ${who} until dawn`, `Find somewhere quiet with ${who}`, `Blow out the lamp and pull ${who} close`,
  ],
  nsfwSummary: (flavour, dark, who) => (dark ? `${who} lays out the terms: ${flavour}. Two adults, each after something; the answer is yours.` : `${who}'s gaze lingers on you: ${flavour}. One word from you is all it takes.`),
  nsfwSuccess: (who, i) => rot([`${who} doesn't pull away; the night grows long.`, `${who} dims the lamp with a low laugh; after tonight nothing is quite the same.`, `${who} won't let go of your hand until dawn.`, `${who} kisses you first, as if waiting for it.`, `Rain starts after midnight; ${who} sleeps curled against you.`], i),
  nsfwFailure: (who, i) => rot([`${who} stills your hand and shakes their head: "Not tonight." Kind, but final.`, `${who} steps back with a smile: "You haven't convinced me yet."`, `Footsteps pass the door and ${who} pulls away, suddenly sober.`, `${who} sighs: "It isn't you. It's tonight."`], i),
  intimateExits: (kind, who) => (kind === "contract"
    ? {
      alternates: [
        { label: `Keep it to business with ${who}.`, ok: "A deal on paper, nothing more. It pays.", fail: `${who} finds you dull and drives a harder bargain.` },
        { label: `Trade ${who} a secret instead.`, ok: `The rumour you offer is worth more to ${who} than you expected.`, fail: `${who} already knew it, and says so with a smile.` },
        { label: `Ask ${who} to read the terms aloud, line by line.`, ok: "You catch two traps and strike them out.", fail: "The clauses run in circles; you sign the worse version." },
      ],
      refusals: [
        { label: `Push the contract back across the table to ${who}.`, text: `${who} folds the paper away. Word reaches the people who wanted this deal by morning.` },
        { label: `Tell ${who} your body is not currency.`, text: `${who} shrugs as if expecting it; the backers of the deal are less amused.` },
        { label: `Stand and leave before ${who} names a price.`, text: `${who} keeps smiling, and keeps count.` },
      ],
    }
    : kind === "temptation" ? {
      alternates: [
        { label: `Sit with ${who} a while and touch nothing.`, ok: `The room quiets, and ${who} tells you something no one else has heard.`, fail: `${who} stands after a minute: "You're duller than I hoped."` },
        { label: `Take one sip from ${who}'s cup and change the subject.`, ok: `You keep your footing, and ${who} is more curious about you for it.`, fail: "The subject won't change; the look you get is cool." },
        { label: `Catch ${who}'s wrist and ask what this is really about.`, ok: `${who} hesitates, then tells you the real errand.`, fail: `${who} pulls free and laughs the question away.` },
      ],
      refusals: [
        { label: `Cover ${who}'s hand: "Not tonight."`, text: `${who} draws back without a word, disappointment plain in that one look.` },
        { label: `Set ${who}'s cup down and say goodnight.`, text: `You go cleanly. Behind you ${who} laughs softly, and you can't tell how it's meant.` },
        { label: `Name the trap ${who} is setting.`, text: `${who}'s face goes still, then smooth; some people will watch you more carefully now.` },
      ],
    } : {
      alternates: [
        { label: `Share a drink with ${who} and just talk.`, ok: `You learn more about ${who} in an hour than in a week.`, fail: "The conversation never quite catches." },
        { label: `Sit up with ${who} until dawn, talking and nothing more.`, ok: `By first light ${who} has fallen asleep on your shoulder, smiling.`, fail: `${who} drifts into silence; something unspoken sits between you.` },
        { label: `Ask ${who} about the past, and really listen.`, ok: `${who} talks for a long time, and looks at you differently after.`, fail: `${who} stops halfway: "Another time."` },
        { label: `Walk ${who} home the long way.`, ok: "Neither of you hurries; the silence says enough.", fail: `The wind picks up and ${who} heads in early.` },
      ],
      refusals: [
        { label: `Not tonight — let ${who} down gently.`, text: `${who} takes it with a rueful smile, but something cools between you.` },
        { label: `Kiss ${who}'s forehead and say you're not ready.`, text: `${who} nods, then sighs when turning away.` },
        { label: `Tell ${who} it has to wait until this is over.`, text: `${who} studies you a long moment. "Fine. I'll wait." It sounds less certain than the words.` },
        { label: `Step back and leave ${who}'s offer unanswered.`, text: `${who} doesn't press, but talks less from then on.` },
      ],
    }),
  approach: (tag, who, i) => rot([`Slow down and let ${who} set the pace (${SKILL_EN(tag)}).`, `Stop circling and tell ${who} what you want (${SKILL_EN(tag)}).`], i),
  tag: (tag) => SKILL_EN(tag),
  flavour: (tag) => EN_FLAVOUR[tag] ?? SKILL_EN(tag),
  checkMoral: {
    good: ["It's done, and you let no one else take the blame; people remember your name.", "You share the credit with those who helped; respect follows.", "You hand back the purse they dropped, untouched.", "You speak up for someone who couldn't."],
    grey: ["It's done; you take your pay and nobody asks questions.", "You take your cut and leave. Nobody owes anybody.", "You nod, they nod, and it never happened.", "You keep one card back, just in case."],
    evil: ["You squeeze them with what you know; your purse fills, your name darkens.", "You make them bow in public; you get paid, and you make an enemy.", "You let a runner take the blame for you.", "You raise the price after the handshake, and they pay."],
    failGood: ["It falls apart, but everyone saw you stand in front of the weak.", "You lose this one without breaking your word, and someone trusts you for it.", "You apologise plainly, and someone nods.", "You pay the cost yourself rather than pass it on."],
    failGrey: ["It falls apart; you leave rubbing a sore shoulder, nothing to show for it.", "The door shuts in your face; all you earn is fatigue.", "Nothing gained, nothing lost but time.", "You shrug and call it a lesson."],
    failEvil: ["It falls apart and you take it out on a bystander; plenty of people see.", "You threaten them on the way out; they say nothing, and remember.", "You kick over a stall on your way out.", "You swear to get even, loudly enough to be repeated."],
  },

  warmMoral: {
    good: ["Tender and generous; trust deepens.", "You put their comfort first, and they notice.", "You promise nothing you can't keep.", "You stay to help tidy up at dawn."],
    grey: ["Pleasure for its own sake.", "Neither of you mentions tomorrow.", "A good night, and nothing owed.", "You don't overthink it; neither do they."],
    evil: ["You keep score and take more than you give.", "You remember every careless word they let slip.", "You let them think it's love while you plan the next move.", "You slip out before dawn with something they meant to keep hidden."],
  },
  darkMoral: {
    good: ["You stop short of using what they gave you.", "You tear up the contract and keep only the night.", "You hand back the leverage they gave you, untouched."],
    grey: ["A fair trade, you tell yourself, and they agreed to it.", "Each gets what was bargained for; no more.", "Business, settled cleanly and a little coldly."],
    evil: ["You turn their eager surrender into a hold over them, and word spreads.", "You add a line to the contract they never read.", "From now on they lower their eyes when you pass."],
  },
  moralCodas: (loc) => ({
    good: [` ${loc} will remember today.`, " Word gets round, and help comes easier."], grey: [" Nobody knows what you really think.", ` ${loc} goes on as if nothing happened.`],
    evil: [` People in ${loc} start giving you room.`, " Someone spits behind you; you don't turn."], failGood: [" A stranger presses bread into your hand.", " It stings, but you sleep well."],
    failGrey: [" Tomorrow, then.", " You turn the page."], failEvil: [" You'll settle this later.", ` Fingers point at you across ${loc}.`],
  }),
  nsfwMoralCodas: { good: [], grey: [], evil: [] },
  moralAsk: ({ loc, npc }) => [npc ? `${npc} waits to see which way you lean.` : `${loc} falls quiet. Which way do you lean?`, "Which way do you lean?"],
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
