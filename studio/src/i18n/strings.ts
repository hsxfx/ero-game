import type { Skill } from "../ir/types";
import {
  CHECK_MORAL_ZH, DARK_MORAL_ZH, EDGE_ZH, intimateExitsZh, markerClashZh, moralAskZh, moralCodasZh, NSFW_FAILURE_ZH, NSFW_MORAL_CODAS_ZH, NSFW_SUCCESS_ZH, WARM_MORAL_ZH,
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
  recruitAsk(name: string, i: number): string;
  recruitLine(i: number): string;
  outroMore(loc: string, i: number): string;
  outroDone(loc: string, i: number): string;
  chapterRests(i: number): string;
  /** Wrap-up beat: recap named arcs from the protagonist's POV, then end. */
  wrapRecap(cast: string[], i: number): string;
  fightWon(i: number): string;
  fightLostTutorial(i: number): string;
  fightLost(i: number): string;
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
  reactPos(name: string, i: number): string;
  reactNeg(name: string, i: number): string;
  /** Intimate titles in preference order: tag-specific first, then partner-rotated fallbacks; callers take the first one the pack hasn't used. */
  nsfwTitles(tags: string[], who: string): string[];
  nsfwSummary(flavour: string, dark: boolean, who: string): string;
  /** `i` rotates the wording so partners don't share one line. */
  nsfwSuccess(who: string, i: number): string;
  nsfwFailure(who: string, i: number): string;
  /** Both texts pin the same weather or hour (see SCENE_MARKERS_ZH), so they must not sit in one passage. */
  markerClash(a: string, b: string): boolean;
  /** Refuse / non-sexual alternate exits that fit the kind of moment, each a coherent label + outcome set. */
  intimateExits(kind: IntimateKind, who: string, loc: string): { alternates: AltExit[]; refusals: RefuseExit[] };
  /** Optional add-on modules (docs/intimate-modules.md); the first kind drives the wording. */
  module: {
    badge(kinds: string[]): string;
    titles(kinds: string[], who: string): string[];
    summary(kinds: string[], who: string, observers: string): string;
    approach(kinds: string[], who: string): string;
    success(kinds: string[], who: string, observers: string, i: number): string;
    failure(kinds: string[], who: string, observers: string, i: number): string;
    alt: { label(kinds: string[], who: string): string; ok(who: string, i: number): string; fail(i: number): string };
    refuse: { label(kinds: string[], who: string): string; text(who: string, i: number): string };
  };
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
  /** Final-beat wrap: threads the next chapter still owes the player. */
  wrapRoad: string;
  wrapHandoff(chapter: number): string;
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

type ModuleLine = (who: string, obs: string) => string;
const MODULE_ZH: Record<string, { name: string; titles: ((who: string) => string)[]; setup: ModuleLine; approach: (who: string) => string; ok: ModuleLine[]; fail: ModuleLine[]; alt: (who: string) => string; no: (who: string) => string }> = {
  exhibition: {
    name: "露出",
    titles: [(w) => `和${w}站进灯光里`, (w) => `让人看见，${w}也不躲`],
    setup: (_w, o) => `${o}点过头，说不介意；隔得远的人只看得见两道影子`,
    approach: (w) => `迎着灯光把${w}拉进怀里，不躲`,
    ok: [(w, o) => `光扫过来的时候，${w}没有低头，只把衣襟往下扯开，露出乳房，拉着你的手按进自己裙底。${o}看了一会儿才转开眼，嘴角压着笑；她就在那目光里高潮了。`, (w) => `${w}背靠着栏杆，把裙子撩到腰上，一丝不挂的下身贴着你；你进入她，她故意把下巴抬高，风把衣角吹得猎猎作响。`],
    fail: [(w, o) => `风把灯吹得一晃，你们手忙脚乱地站稳，影子在墙上张牙舞爪。${o}笑出了声，${w}的耳根红透了。`],
    alt: (w) => `陪${w}在灯下站一会儿，衣裳穿得好好的`,
    no: () => "「回屋里去，外头风大。」",
  },
  discreet: {
    name: "隐蔽",
    titles: [(w) => `和${w}躲进一墙之隔的暗处`, (w) => `趁没人注意，把${w}拉到货堆后面`],
    setup: () => "外头人来人往，隔着一层帘子、一垛货，谁也看不见",
    approach: (w) => `压低呼吸，把${w}拉进暗处`,
    ok: [(w) => `一墙之隔就是人声。${w}撩起裙子，引你进入她，一边咬着你的肩膀不出声；外头的脚步过去时，她正好高潮，才松开牙，喘着气笑。`, (w) => `货堆后只容得下两个人。${w}解开裤子，背对着你坐了下去，捂住你的嘴；你每一下抽送，麻袋就被撞得往里陷一分，外头的吆喝声一句没断。`],
    fail: [(w) => `脚步声停在帘子外。${w}一把按住你，等那人走远，两个人才敢喘气——今天只能到这儿了。`],
    alt: (w) => `和${w}并肩躲着，只盯紧外头的动静`,
    no: (w) => `按住${w}的手：「先盯梢。」`,
  },
  quest_tease: {
    name: "撩拨",
    titles: [(w) => `${w}办正事时，在耳边捣乱`, (w) => `一边办事，一边撩${w}`],
    setup: (w) => `${w}照样把事情办完，只是每说一句，你都可以捣一次乱`,
    approach: (w) => `贴着${w}的耳朵捣乱，看还能不能把话说完`,
    ok: [(w) => `${w}被你的手指撩得腿间湿透，声音发颤，事情却一件没落下；说完最后一句，她回头瞪你，腿还夹着你的手不放。`, (w) => `${w}的指甲掐进你的手背，桌下你的手一直揉着她的乳尖；她脸上还挂着笑，跟人把价钱谈到了最低，起身时大腿内侧已经湿了。`],
    fail: [(w) => `你闹过了头，${w}说岔了一句话，回头狠狠踩了你一脚。`],
    alt: (w) => `替${w}看着周围，一句话也不插`,
    no: () => "退开半步：「你先把事办完。」",
  },
  mid_task: {
    name: "不停手",
    titles: [(w) => `正事照谈，桌下归${w}`, (w) => `手上的活不停，${w}也不停`],
    setup: (w) => `桌面上的话你照说，桌面下的事交给${w}`,
    approach: (w) => `面不改色地接着谈，由着${w}`,
    ok: [(w) => `你一句话没说错。桌面下${w}解开你的裤子含住你，一直没停；她停下时你已经射进她嘴里，正事也谈完了。`, (w) => `对面的人只当你喝多了，脸才这么红；其实是${w}的手在桌下握住你，一直抚弄到你硬得发疼，才收回手，替你把最后一句说完。`],
    fail: [(w) => `你手里的杯子一晃，酒洒了一桌。对面的人看看你，又看看${w}，笑而不语。`],
    alt: (w) => "把手放回桌面上，专心跟人周旋",
    no: (w) => `在桌下拍开${w}的手`,
  },
  observed: {
    name: "旁观",
    titles: [(w) => `当着旁人的面，看${w}怎么接招`],
    setup: (_w, o) => `${o}看得见，也点头说了由你们去`,
    approach: (w) => `当着众人的面迎上去，看${w}怎么回应`,
    ok: [(w, o) => `${o}看见了：${w}解开胸衣，赤裸的乳房贴上你，骑在你腿上自己动。有人别开脸，有人低声笑。她谁也没理，高潮时只看着你。`],
    fail: [(w, o) => `${o}的目光扫过来，${w}一下子红了脸，把你的手推开了。`],
    alt: (w) => `拉开一点距离，只跟${w}碰一下杯`,
    no: () => "「这么多人看着，算了。」",
  },
};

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

const TAG_ACTION_ZH: Record<string, ((who: string) => string)[]> = {
  seduction: [(w) => `压低声音，凑到${w}耳边说一句只有两人懂的话。`, (w) => `替${w}把垂下来的一缕头发别回耳后，手指多停了一会儿。`, (w) => `隔着桌子勾住${w}的指尖，不说话，只看着对方。`],
  dance: [(w) => `牵起${w}的手，带进人群中央的那支舞。`, (w) => `等乐声换成慢曲，再向${w}伸出手。`, (w) => `跟着${w}的拍子转一圈，故意踩慢半步。`],
  wager: [(w) => `笑着跟${w}再加一注——这次赌的不是钱。`, (w) => `把骰盅推给${w}：「输的人，今晚听赢的。」`, (w) => `押上随身的一样东西，问${w}敢不敢跟。`],
  massage: [(w) => `让${w}趴好，替对方揉开肩上的结。`, (w) => `把药油在掌心搓热，按住${w}后颈最僵的那一处。`, (w) => `顺着${w}的脊背一节节按下去，问对方哪里酸。`],
  bath: [(w) => `解开外衣，跟着${w}一起踏进热水。`, (w) => `替${w}舀一瓢热水，从肩头慢慢淋下去。`, (w) => `坐到池边，等${w}招手再下水。`],
  endurance: [(w) => `迎着${w}的目光，看谁先撑不住。`, (w) => `跟${w}比谁先开口讨饶。`, (w) => `咬紧牙关，不让${w}看出你已经快到极限。`],
  tease: [(w) => `欲擒故纵，偏不让${w}如愿。`, (w) => `凑近了又退开，看${w}什么时候沉不住气。`, (w) => `学${w}刚才的腔调说话，惹得对方又气又笑。`],
  drinking: [(w) => `把酒杯推到${w}面前：「输的人听赢的。」`, (w) => `跟${w}碰一杯，谁先放下杯子谁认罚。`, (w) => `替${w}斟满，自己那杯也一口闷了。`],
  roleplay: [(w) => `顺着${w}编的戏，把自己的角色演到底。`, (w) => `换上${w}递来的那身行头，照着对方写的台词说。`, (w) => `替${w}的故事接一段，看对方怎么往下编。`],
  bondage: [(w) => `先和${w}约好暗号，再系上那条丝带。`, (w) => `把丝带递给${w}，说清楚哪个字一出口就停。`, (w) => `让${w}先试试绳结的松紧，点头了再系牢。`],
  dominance: [(w) => `握住主导权，看${w}肯不肯让。`, (w) => `抬起${w}的下巴，问对方今晚听不听你的。`, (w) => `把规矩一条条说给${w}听，等对方说「好」。`],
  stealth_tryst: [(w) => `拉着${w}躲进没人的角落，屏住呼吸。`, (w) => `趁巡夜的人走远，和${w}溜进后院的柴房。`, (w) => `捂住${w}的嘴，听门外的脚步声过去。`],
  bargain: [(w) => `把条件说清楚，和${w}各取所需。`, (w) => `报出你的价码，看${w}还不还价。`, (w) => `先问${w}要什么，再说你能给什么。`],
  manipulation: [(w) => `顺着${w}的心意说下去，一步步把话题引到你要的地方。`, (w) => `夸${w}两句，把真正想问的话藏在第三句里。`, (w) => `替${w}说出对方不敢说的心事，再提你的要求。`],
  corruption: [(w) => `再递给${w}一杯，看对方的原则还能撑多久。`, (w) => `告诉${w}今晚没人会知道。`, (w) => `把${w}守了半辈子的那条规矩，说成一句玩笑。`],
  power_play: [(w) => `立下规矩，让${w}心甘情愿地听你的。`, (w) => `让${w}自己说出今晚想听谁的。`, (w) => `把主位让给${w}坐，再一样样把规矩收回来。`],
  leverage: [(w) => `一边温存，一边从${w}嘴里套出你要的秘密。`, (w) => `等${w}最放松的时候，问出那个名字。`, (w) => `拿${w}的小秘密换一夜，账算得清清楚楚。`],
  flirt: [(w) => `顺着${w}的话头，半真半假地撩回去。`, (w) => `接住${w}的玩笑，再加一句更大胆的。`, (w) => `冲${w}眨眨眼，把那句没说完的话留给对方猜。`],
  performance: [(w) => `请${w}只为你一个人再表演一次。`, (w) => `替${w}打着拍子，请对方唱那首没唱完的歌。`, (w) => `点一支${w}最拿手的曲子，坐到最前面。`],
  tender: [(w) => `握住${w}的手，什么也不说。`, (w) => `把${w}揽进怀里，下巴抵着对方的发顶。`, (w) => `陪${w}坐着，等对方先开口。`],
};

const APPROACH_FALLBACK_ZH: ((who: string) => string)[] = [
  (w) => `放慢节奏，先陪${w}说说心里话。`, (w) => `不再绕弯子，直接向${w}表明心意。`, (w) => `把手覆在${w}手背上，等对方翻过手来握住。`,
  (w) => `问${w}一句「可以吗」，听到回答再靠近。`, (w) => `替${w}挡住门口的风，顺势把人拉近。`, (w) => `把憋了一路的那句话，原原本本说给${w}听。`,
  (w) => `摘下手套，把${w}冰凉的手捂进掌心。`, (w) => `关上门，背靠着门板看${w}。`,
];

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
  (w: string) => `答应${w}今晚不走`, (w: string) => `把今夜交给${w}`, (w: string) => `陪${w}把这一夜熬过去`,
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
    `${npc}用指节敲了两下桌面：「有话直说，我不爱猜。」`,
    `${npc}往椅背上一靠，等着看你先出哪张牌。`,
    `${npc}手里的活没停，只抬了抬下巴，示意你说下去。`,
    `${npc}把袖口卷到手肘，压低声音：「这里耳朵多，挑要紧的说。」`,
    `${npc}眯起眼看了你一会儿，忽然笑了：「你不是来闲聊的。」`,
    `${npc}把一枚铜币在指间翻来翻去，等你开价。`,
    `${loc}的门帘被风掀起一角，${npc}顺手按住，转头看你。`,
    `${npc}给你腾出半张长凳，自己却没坐下。`,
  ] : [
    `${loc}的灯火摇晃，每个角落都像藏着一句没说出口的话。`,
    `风从${loc}穿过，带着潮气和陌生人的低语。`,
    `${loc}安静得过分，你听得见自己的心跳。`,
    `${loc}里的人都在忙自己的事，没人注意到你——暂时。`,
    `${loc}的地板吱呀作响，有人在暗处换了个坐姿。`,
    `${loc}墙上的告示被撕了一半，剩下的字还看得清。`,
    `一只猫从${loc}的梁上跳下来，打翻了谁的空碗。`,
    `${loc}的炉子噼啪响了一声，几个人同时抬头看你。`,
    `${loc}门口的泥地上，新旧脚印叠了好几层。`,
    `${loc}里飘着烤面包和湿木头的味道，角落里有人在数钱。`,
    `有人在${loc}的另一头吹了声口哨，又很快住了口。`,
    `${loc}的窗纸破了个洞，冷风一阵阵往里灌。`,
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
    `把兜帽拉低，从${loc}的侧门出去。`,
    `趁没人留意，把椅子推回原处，起身走人。`,
    `把刚才听见的名字在心里默念一遍，离开${loc}。`,
    `系紧靴带，赶在天色变之前上路。`,
    `把空杯子倒扣在桌上，算是跟${loc}告别。`,
    `不跟任何人打招呼，贴着墙根走出去。`,
  ], i),
  moveOnNpc: (npc, loc, i) => rot([
    `朝${npc}点点头，起身离开${loc}。`,
    `把${npc}的话记在心里，先走一步。`,
    `「改天再聊。」你冲${npc}抬了抬下巴，转身出门。`,
    `留${npc}一个人在${loc}，你还有别处要去。`,
    `不等${npc}再开口，你已经走到了门边。`,
    `你没接${npc}的话茬，丢下一句「回头见」便走。`,
    `把${npc}倒给你的那杯喝完，放下杯子走人。`,
    `跟${npc}约好下回见面的暗号，先行告辞。`,
    `冲${npc}摆摆手：「账先记着，我还会回来。」`,
    `替${npc}把门带上，自己走进外面的风里。`,
    `「这话我记下了。」你对${npc}说完，转身就走。`,
  ], i),
  recallPath: (path, i) => rot(path === "heroic" ? [
    "你没忘记自己为什么走到这里：护住该护的人。",
    "想起自己许下的承诺，你挺直了背。",
    "心里那杆秤还在，你朝该站的那一边走去。",
    "你摸了摸腰间那枚旧徽记，它提醒你答应过谁。",
    "那些等着你回去的人，你一个也没忘。",
    "你答应过要把事情办干净，今天也一样。",
  ] : path === "evil" ? [
    "你记得自己要的是什么，也记得为此付过的代价。",
    "这一路你没心软过，今天也不打算。",
    "别人的规矩是别人的；你只认自己开的价。",
    "你掂了掂钱袋，想起还有几笔账没收。",
    "谁挡路，谁就得付过路钱——这是你立的规矩。",
    "你记得每一个欠你人情的人，也记得他们怕什么。",
  ] : [
    "你定了定神，把心思收回眼前。",
    "深吸一口气，你迈步向前。",
    "先看清局面，再决定站哪一边。",
    "你把手按在刀柄上，先不急着拔。",
    "你把这几天听来的消息在心里排了排。",
    "路还长，你不急着替谁出头。",
  ], i),
  recallPast: (i) => rot([
    "你想起之前留下的那笔账。", "旧事还在心头，你没法装作不知道。", "有些事，你记得比谁都清楚。", "你没忘记那一夜发生过什么。",
    "上回的伤疤还在隐隐作痒。", "那句没说完的话，你一直记着。", "你想起那张脸，还有那天的雨。", "你怀里还揣着那件旧东西。",
  ], i),
  fightLooms: (i) => rot([
    "空气一下子绷紧了，有人的手按上了刀柄。", "对面的人慢慢围了上来。", "灯影里亮起一线刀光。",
    "有人踢翻了凳子，挡住了你身后的门。", "角落里的人放下酒杯，手伸向了腰间。", "脚步声从两头同时逼近。",
    "一声口哨之后，四下的人都站了起来。", "你听见弓弦被拉紧的细响。",
  ], i),
  skipFight: (i) => rot([
    "这场架不归你打，你绕了过去。", "刀光留给别人，你从侧门溜走。", "你看了一眼混战，转身走另一条路。",
    "你压低身子，从人群后面挤了出去。", "没人顾得上你，你趁乱走开。", "你把兜帽一拉，混进看热闹的人里。",
  ], i),
  faceFight: (i) => rot([
    "拔出武器，迎上前去。", "把同伴挡在身后，先动手的人是你。", "握紧兵刃，等对方先露破绽。", "不跟他们废话了，动手。", "深吸一口气，踏进刀光里。",
    "抄起手边的凳子，先砸倒最近的那个。", "喊同伴散开，各盯一个。", "抢在对方合围之前冲出去。", "背靠墙站定，让他们一个一个来。",
  ], i),
  greetFallback: (name, i) => rot([
    `${name}上下打量着你。`, `${name}抬眼看你，没先开口。`, `${name}朝你点了点头，等你说话。`, `${name}放下手里的活，转过身来。`,
    `${name}掸了掸袖子上的灰，冲你一扬眉。`, `${name}把挡路的箱子踢开，给你让出地方。`, `${name}笑了一下，像是早知道你会来。`, `${name}咳了一声，算是打过招呼。`,
  ], i),
  recruitAsk: (name, i) => rot([
    `开口邀请${name}与你同行。`, `问${name}愿不愿意跟你走一趟。`, `替${name}结了账，顺口问对方要不要一起上路。`,
    `跟${name}说路上缺个帮手，工钱好商量。`, `把空位让给${name}：「这一程，算你一个？」`, `直说你需要${name}这样的人。`,
  ], i),
  recruitLine: (i) => rot([
    "行吧，总得有人看着你别送命。", "我正等你开口呢。", "带路吧，后背交给我。", "工钱照付，脏活我也干。", "你走前面，我替你看着两边。",
    "算我一个。不过先说好，我不替人背黑锅。", "早该叫上我了。", "行李我自己背，你别嫌我话多。", "我跟你走一段，合不来就散。", "等你这句话等了半天了。",
  ], i),
  outroMore: (loc, i) => rot([
    `${loc}在你身后合上了门，夜还长。`,
    `你把刚听到的话在心里又过了一遍，脚步没停。`,
    `身后${loc}的喧哗渐渐低下去，前路的灯一盏盏亮起。`,
    `你摸了摸怀里的东西，确认它还在，然后走进夜色。`,
    `有人在${loc}门口目送你离开，你没有回头。`,
    `${loc}的灯在身后一盏盏熄了，你数着自己的脚步声。`,
    `一辆空车从${loc}门前碾过，你跟在车辙后面走了一段。`,
    `你在${loc}外的井边洗了把脸，冷水让脑子清醒了些。`,
    `巷口的狗冲你叫了两声，又趴回去睡了。`,
    `你把领子竖起来，挡住从${loc}那头刮来的风。`,
  ], i),
  outroDone: (loc, i) => rot([
    `${loc}的事算是了结了，至少今晚是。`,
    `你在${loc}留下的痕迹，迟早会有人发现。`,
    `这一页翻过去了，可${loc}的人不会忘记你。`,
    `${loc}恢复了往常的吵闹，好像什么都没发生过。`,
    `等你再回到${loc}，这里的人看你的眼神会不一样。`,
    `${loc}的门在你身后吱呀一声合上，这件事到此为止。`,
  ], i),
  chapterRests: (i) => rot([
    "故事的这一章，暂且停在这里。", "这一段路走完了，下一段还在前头。", "天边泛白，这一章的事落了地。",
    "账算清了一半，剩下的留给下一章。", "你把这一路的事收进行囊，故事先停在这里。", "风停了，这一章也到了头。",
  ], i),
  wrapRecap: (cast, i) => {
    const names = cast.filter(Boolean);
    const who = names.length ? names.join("、") : "这一路遇见的人";
    return rot([
      `你把这一章在心里过了一遍。${who}还在你眼前。有些线头没解开，但这一章到此为止。`,
      `章末你回头看：${who}。话没说完的，先留着。这一章到此收束。`,
      `你把${who}的事一一收进行囊。风停了，这一章也到了头。`,
      `${who}——你在心里又点了一遍。账算清了一半，剩下的留给下一章。`,
    ], i);
  },
  fightWon: (i) => rot([
    "最后一个敌人倒下，四周终于安静下来。", "对面的人扔下兵器，跑得一个不剩。", "你甩掉刀上的血，喘息声慢慢平下来。",
    "最后一个人跪倒在地，再没力气爬起来。", "打斗声停了，只剩谁的靴子还在地上蹭。", "你收起武器，同伴靠着墙笑出了声。",
    "地上横七竖八躺着人，站着的只剩你们。", "对方的头目捂着伤口退走，剩下的人跟着散了。",
  ], i),
  fightLostTutorial: (i) => rot([
    "你在治疗师的手中醒来——这一仗输了，但命还在。", "有人往你嘴里灌了口苦药，你咳着醒过来：输了，可还活着。",
    "你醒来时躺在一张硬板床上，治疗师说你运气好。", "绷带缠了半身，可你还喘着气——这回算是交了学费。",
  ], i),
  fightLost: (i) => rot([
    "你醒过来，浑身是伤，颜面扫地。", "你从泥地里爬起来，钱袋轻了，脸也丢了。", "你醒来时天已经变了，身上的伤一碰就疼。",
    "有人把你拖到了墙根底下，你记不得是谁。", "你捂着肋骨站起来，四周只剩看笑话的人。", "你在一阵剧痛里醒来，嘴里全是血腥味。",
  ], i),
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
  reactPos: (name, i) => rot([
    `${name}点点头：「换我也会这么做。」`, `${name}冲你竖了竖拇指，没多说什么。`, `${name}松了口气：「我还担心你会选另一边。」`,
    `${name}拍了拍你的肩：「这才像话。」`, `${name}嘴角动了动，难得没跟你抬杠。`, `${name}低声说：「我没看错人。」`,
  ], i),
  reactNeg: (name, i) => rot([
    `${name}皱起眉：「这笔账我记下了。」`, `${name}别过脸去，半天没说话。`, `${name}冷笑一声：「你自己选的，别后悔。」`,
    `${name}把刀插回鞘里，插得很重。`, `${name}看了你很久：「我以为你不是这种人。」`, `${name}一言不发地走到队伍最后面去了。`,
  ], i),
  nsfwTitles: (tags, who) => [
    ...tags.map((t) => TAG_TITLE_ZH[t]?.(who)).filter((x): x is string => !!x),
    ...TITLE_FALLBACK_ZH.map((_, k) => rot(TITLE_FALLBACK_ZH, hashOf(who) + k)(who)),
  ],
  nsfwSummary: (flavour, dark, who) => (dark
    ? `${who}把条件摆在你面前——${flavour}。两个成年人，各取所需，答不答应全在你。`
    : `${who}的目光在你身上停了片刻——${flavour}，只等你一句话。`),
  nsfwSuccess: (who, i) => rot(NSFW_SUCCESS_ZH, i)(who),
  nsfwFailure: (who, i) => rot(NSFW_FAILURE_ZH, i)(who),
  markerClash: markerClashZh,
  intimateExits: intimateExitsZh,
  module: {
    badge: (kinds) => `〔附加·${kinds.map((k) => MODULE_ZH[k]?.name ?? k).join("·")}〕`,
    titles: (kinds, who) => (MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).titles.map((t) => t(who)),
    summary: (kinds, who, obs) => {
      const first = MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!;
      const watched = ["exhibition", "observed"].find((k) => k !== kinds[0] && kinds.includes(k));
      const extra = watched ? `；${MODULE_ZH[watched]!.setup(who, obs || "在场的人")}` : "";
      return `${who}凑过来压低声音：正事照办，只是换个办法——${first.setup(who, obs || "在场的人")}${extra}。不想就直说，${who}不会勉强。`;
    },
    approach: (kinds, who) => (MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).approach(who),
    success: (kinds, who, obs, i) => rot((MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).ok, i)(who, obs || "在场的人"),
    failure: (kinds, who, obs, i) => rot((MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).fail, i)(who, obs || "在场的人"),
    alt: {
      label: (kinds, who) => (MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).alt(who),
      ok: (who, i) => rot([`${who}把正事办得利利落落，临走前拿肩膀撞了你一下。`, `${who}办完事，回头冲你眨了眨眼，像是说下回再算。`], i),
      fail: (i) => rot(["两个人都有点心不在焉，正事办得磕磕绊绊。", "你们各自憋着一口气，事情办完了，谁也没先开口。"], i),
    },
    refuse: { label: (kinds, who) => (MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).no(who), text: (who, i) => rot([`${who}耸耸肩，把那点心思收了回去，正事照办。`, `${who}「啧」了一声，坐直了身子，接着办事。`], i) },
  },
  approach: (tag, who, i) => rot(TAG_ACTION_ZH[tag] ?? APPROACH_FALLBACK_ZH, i)(who),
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
  wrapRoad: "这一路还没算清的账，下一章接着。",
  wrapHandoff: (chapter) => `第${chapter}章到此收束。旗标、同伴和未完的线，会接到下一程。`,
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
  recruitAsk: (name, i) => rot([`Ask ${name} to join you.`, `Ask ${name} whether they'd ride with you.`, `Offer ${name} a share of the road.`], i),
  recruitLine: (i) => rot(["Fine. Someone has to keep you alive.", "I was hoping you'd ask.", "Lead on — I'll watch your back.", "Pay me on time and I'll do the dirty work.", "Took you long enough to ask."], i),
  outroMore: (loc, i) => rot([`${loc}'s door swings shut behind you; the night is long.`, `You turn what you heard over in your head and keep walking.`, `The noise of ${loc} fades behind you.`], i),
  outroDone: (loc, i) => rot([`That's ${loc} settled, for tonight.`, `What you left in ${loc} will be found sooner or later.`], i),
  chapterRests: (i) => rot(["For now, this part of the story rests.", "One road walked; the next one waits.", "Dawn comes up grey, and this chapter settles."], i),
  wrapRecap: (cast, i) => {
    const who = cast.filter(Boolean).join(", ") || "the people you met";
    return rot([
      `You walk the chapter back in your head. ${who} still stand in front of you. Some threads stay loose, but this chapter ends here.`,
      `At the close you look back: ${who}. Unsaid words can wait. This chapter wraps.`,
      `You pack away what ${who} left with you. The wind drops, and the chapter does too.`,
    ], i);
  },
  fightWon: (i) => rot(["The last of them falls. The room breathes again.", "They drop their weapons and scatter.", "You shake the blood off your blade; the shouting stops."], i),
  fightLostTutorial: (i) => rot(["You wake to a healer's hands — the fight was lost, but not your life.", "Someone forces bitter medicine down your throat. You lost, but you're breathing."], i),
  fightLost: (i) => rot(["You come to, bruised and robbed of your pride.", "You crawl out of the mud with a lighter purse and a heavier head."], i),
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
  reactPos: (name, i) => rot([`${name} nods. "I'd have done the same."`, `${name} gives you a quiet thumbs-up.`, `${name} lets out a breath. "Good call."`], i),
  reactNeg: (name, i) => rot([`${name} frowns. "I won't forget this."`, `${name} looks away and says nothing.`, `${name} snorts. "Your choice. Live with it."`], i),
  nsfwTitles: (tags, who) => [
    ...tags.map((t) => `${SKILL_EN(t).replace(/\b\w/g, (c) => c.toUpperCase())} with ${who}`),
    `Stay with ${who} until dawn`, `Find somewhere quiet with ${who}`, `Blow out the lamp and pull ${who} close`,
  ],
  nsfwSummary: (flavour, dark, who) => (dark ? `${who} lays out the terms: ${flavour}. Two adults, each after something; the answer is yours.` : `${who}'s gaze lingers on you: ${flavour}. One word from you is all it takes.`),
    nsfwSuccess: (who, i) => rot([
      `${who} doesn't pull away. She undresses, bare against you, and guides you inside her; her thighs tighten as she comes.`,
      `${who} dims the lamp with a low laugh, strips naked and straddles you, sitting down until you are hard inside her, then rides you to her climax.`,
      `${who} takes your hand between her thighs, already wet, and lowers her mouth to you before she pulls you over her.`,
      `${who} kisses you first, slips out of her clothes, and wraps her legs around you; you thrust until she cries out and comes.`,
      `${who} kneels to lick you, then lies back naked and opens her thighs, wet and waiting, and you enter her slowly.`,
    ], i),
  markerClash: (a, b) => [/\brain/i, /\bsnow/i, /\bdawn\b|\bdaybreak/i, /\bmidnight\b/i, /\bwindow/i].some((m) => m.test(a) && m.test(b)),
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
  module: {
    badge: (kinds) => `[Optional: ${kinds.map((k) => k.replace("_", " ")).join(", ")}] `,
    titles: (kinds, who) => [`Keep the job going while ${who} keeps you busy`, `Slip somewhere close with ${who}`],
    summary: (kinds, who, obs) => `${who} leans in: the job still gets done, just differently${kinds.includes("exhibition") || kinds.includes("observed") ? ` — ${obs || "the people here"} can see, and say they don't mind` : " — nobody can see from where they stand"}. Say no and ${who} lets it go.`,
    approach: (_kinds, who) => `Keep a straight face and let ${who} carry on.`,
    success: (_kinds, who, _obs, i) => rot([
      `${who} never drops the thread of the job, and never stops either: her hand slides into your trousers, your fingers find her wet under her skirt, and she comes without a sound.`,
      `Not a word out of place, and ${who}'s hand never leaves you; she kneels out of sight to lick you, then rises with her thighs still wet.`,
    ], i),
    failure: (_kinds, who, _obs, i) => rot([`Your cup tips over; everyone looks at you, then at ${who}.`, `Footsteps stop right outside; ${who} goes still until they pass.`], i),
    alt: { label: (kinds, who) => (kinds[0] === "mid_task" ? `Put your hands back on the table and keep ${who} out of it.` : kinds[0] === "exhibition" ? `Stand in the light with ${who}, fully dressed.` : `Hands off ${who}; just finish the job together.`), ok: (who, i) => rot([`${who} wraps up the job neatly and bumps your shoulder on the way out.`, `${who} finishes the job and winks at you: later.`], i), fail: (i) => rot(["Neither of you can focus; the job drags.", "You both hold your breath through it; neither speaks first."], i) },
    refuse: { label: (kinds, who) => (kinds[0] === "mid_task" ? `Brush ${who}'s hand away under the table.` : kinds[0] === "exhibition" ? "\"Back inside; it's cold.\"" : "Shake your head: \"Work first.\""), text: (who, i) => rot([`${who} shrugs and gets back to work.`, `${who} clicks their tongue, sits up straight and carries on.`], i) },
  },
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
  wrapRoad: "Unsettled threads wait on the next chapter.",
  wrapHandoff: (chapter) => `Chapter ${chapter} settles here. Flags, companions and open threads carry into the next.`,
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
