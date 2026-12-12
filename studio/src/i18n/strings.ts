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
    /** In-scene hub choice; no 〔附加〕 prefix — it should read as part of the beat. */
    entry(kinds: string[], who: string): string;
    titles(kinds: string[], who: string): string[];
    summary(kinds: string[], who: string, observers: string): string;
    approach(kinds: string[], who: string): string;
    success(kinds: string[], who: string, observers: string, i: number): string;
    failure(kinds: string[], who: string, observers: string, i: number): string;
    alt: { label(kinds: string[], who: string): string; ok(kinds: string[], who: string, i: number): string; fail(kinds: string[], i: number): string };
    refuse: { label(kinds: string[], who: string): string; text(kinds: string[], who: string, i: number): string };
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
type ModulePool = {
  name: string; entry: (who: string) => string; titles: ((who: string) => string)[]; setup: ModuleLine; approach: (who: string) => string;
  ok: ModuleLine[]; fail: ModuleLine[]; alt: (who: string) => string; no: (who: string) => string;
  altOk: ((who: string) => string)[]; altFail: string[]; refuseText: ((who: string) => string)[];
};
const MODULE_ZH: Record<string, ModulePool> = {
  exhibition: {
    name: "露出",
    entry: (w) => `灯还亮着。把${w}拉近，不躲开。`,
    titles: [(w) => `和${w}站进灯光里`, (w) => `让人看见，${w}也不躲`],
    setup: (_w, o) => `${o}点过头，说不介意；隔得远的人只看得见两道影子`,
    approach: (w) => `迎着灯光把${w}拉进怀里，不躲`,
    ok: [
      (w, o) => `光扫过来时，${w}没低头。她把衣襟扯开，露出乳房，拉你的手按进裙底，摸到腿间已经湿了。${o}看了一会儿才转开眼。她就在那目光里高潮，指甲掐进你的胳膊。`,
      (w) => `${w}背靠栏杆，把裙子撩到腰上。你进入她，她抬起下巴让灯照着两人交合的地方，每一下抽送都故意不躲。`,
      (w, o) => `${w}把你按在窗边，解开裤子含住你。灯把她跪着的影子投到墙上。${o}看见了，点了点头，没出声。她含到底，直到你射在她嘴里。`,
    ],
    fail: [(w, o) => `风把灯吹歪了，你们手忙脚乱地站稳。${o}笑出了声。${w}把衣襟拉回去，脸红了。`],
    alt: (w) => `陪${w}在灯下站一会儿，衣裳穿得好好的`,
    no: () => "「回屋里去，外头风大。」",
    altOk: [(w) => `灯下站着，${w}把披肩拉紧，只跟你并肩看远处。`, (w) => `${w}靠着栏杆，衣服一件没解，话却比平时多。`],
    altFail: ["灯芯爆了一下，两人都愣住，只好下楼。", "风太大，站了片刻就冻得说不出话。"],
    refuseText: [(w) => `${w}点点头，自己把灯捻暗了一点，没再说第二句。`, (w) => `${w}把披肩裹紧：「那就回屋里。」她先走了。`],
  },
  discreet: {
    name: "隐蔽",
    entry: (w) => `${w}朝暗处偏了偏头。跟着她。`,
    titles: [(w) => `和${w}躲进一墙之隔的暗处`, (w) => `趁没人注意，把${w}拉到货堆后面`],
    setup: () => "外头人来人往，隔着一层帘子、一垛货，谁也看不见",
    approach: (w) => `压低呼吸，把${w}拉进暗处`,
    ok: [
      (w) => `一墙之隔就是人声。${w}撩起裙子，让你进入她，牙齿咬着你的肩膀不出声。外头脚步过去时她高潮了，才松开牙，喘着气笑。`,
      (w) => `货堆后只站得下两个人。${w}解开裤子，背对着你坐下去，捂住你的嘴。你每抽送一下，麻袋就往里陷一分。外头的吆喝一句没断。`,
      (w) => `${w}蹲下去，在暗处含住你。她用手捂着自己的嘴，不让水声传出去。你射在她舌头上时，帘外有人喊收摊。`,
    ],
    fail: [(w) => `脚步声停在帘子外。${w}一把按住你。等那人走远，两人才敢喘气。今天只能到这儿了。`],
    alt: (w) => `和${w}并肩躲着，只盯紧外头的动静`,
    no: (w) => `按住${w}的手：「先盯梢。」`,
    altOk: [(w) => `货堆后只有呼吸声。${w}把人数完，拍了拍你的手腕。`, (w) => `${w}竖起一根手指，你们把外头的脚步一句句听完。`],
    altFail: ["帘外有人停了半步，你们只好装成找货的。", "麻袋塌了一角，只好提前出来。"],
    refuseText: [(w) => `${w}缩回手，重新把帽檐压低，去盯梢。`, (w) => `${w}哼了一声，自己钻进暗处，留你在亮处。`],
  },
  quest_tease: {
    name: "撩拨",
    entry: (w) => `${w}还在办事。贴过去，把手伸进她衣服里。`,
    titles: [(w) => `${w}办正事时，在耳边捣乱`, (w) => `一边办事，一边撩${w}`],
    setup: (w) => `${w}照样把事情办完，只是每说一句，你都可以捣一次乱`,
    approach: (w) => `贴着${w}的耳朵捣乱，看还能不能把话说完`,
    ok: [
      (w) => `${w}被你的手指摸得腿间湿透，声音发颤，事情却一件没落下。说完最后一句，她回头瞪你，腿还夹着你的手不放。`,
      (w) => `桌下你一直揉着${w}的乳尖。她脸上还挂着笑，跟人把价钱谈到最低。起身时大腿内侧已经湿了。`,
      (w) => `${w}报数时报到一半，你的拇指按上她的阴蒂。她咬住嘴唇把剩下的数字说完，然后抓住你的手腕：「说完了。别停。」`,
    ],
    fail: [(w) => `你闹过了头，${w}说岔了一句话，回头狠狠踩了你一脚。`],
    alt: (w) => `替${w}看着周围，一句话也不插`,
    no: () => "退开半步：「你先把事办完。」",
    altOk: [(w) => `${w}把事情办完，回头只丢给你一个「还行」的眼神。`, (w) => `你帮${w}挡着闲人，她把价码压到最低。`],
    altFail: ["你插了一句，对方听出破绽，价钱立刻抬了回去。", "她被你的眼神分了神，数字报错一位，只好重来。"],
    refuseText: [(w) => `${w}把袖口拉好，正事一句没落下。`, (w) => `${w}瞪你一眼：「先办事。」她把账本翻过一页。`],
  },
  mid_task: {
    name: "不停手",
    entry: (w) => `正事接着谈。桌下由着${w}。`,
    titles: [(w) => `正事照谈，桌下归${w}`, (w) => `手上的活不停，${w}也不停`],
    setup: (w) => `桌面上的话你照说，桌面下的事交给${w}`,
    approach: (w) => `面不改色地接着谈，由着${w}`,
    ok: [
      (w) => `你一句话没说错。桌下${w}解开你的裤子含住你，一直没停。她抬起头时你已经射进她嘴里。正事也谈完了。`,
      (w) => `对面的人只当你喝多了。其实是${w}的手在桌下握住你，一直摸到你硬得发疼，才收回手，替你把最后一句说完。`,
      (w) => `${w}侧过身，裙子底下分开腿，把你的手指按进她腿间。她一边点头应着对面的话，一边在你手上高潮，咬着杯沿没出声。`,
    ],
    fail: [(w) => `你手里的杯子一晃，酒洒了一桌。对面的人看看你，又看看${w}，没说话，只笑了一下。`],
    alt: (w) => "把手放回桌面上，专心跟人周旋",
    no: (w) => `在桌下拍开${w}的手`,
    altOk: [(w) => `双手都在桌面上。${w}把最后一句说到位，杯子碰都不碰。`, (w) => `${w}收起膝盖，你们把这场谈完，谁也没先笑。`],
    altFail: ["话赶话，两人都漏了一句，只好改口圆回去。", "杯子碰到杯托，叮一声，对面抬眼看了看。"],
    refuseText: [(w) => `${w}把手收回来，正了正领口，接着谈。`, (w) => `${w}在桌下停住，只拿眼睛扫你一下，没再碰。`],
  },
  observed: {
    name: "旁观",
    entry: (w) => `当着旁人的面靠近${w}，看她怎么接。`,
    titles: [(w) => `当着旁人的面，看${w}怎么接招`],
    setup: (_w, o) => `${o}看得见，也点头说了由你们去`,
    approach: (w) => `当着众人的面迎上去，看${w}怎么回应`,
    ok: [
      (w, o) => `${o}看见了：${w}解开胸衣，赤裸的乳房贴上你，骑在你腿上自己动。有人别开脸，有人低声笑。她谁也没理，高潮时只看着你。`,
      (w, o) => `${w}拉着你的手按上自己的乳尖，转头问${o}：「看着可以。不许碰。」${o}点头。她才让你进入她。`,
    ],
    fail: [(w, o) => `${o}的目光扫过来，${w}一下子红了脸，把你的手推开了。`],
    alt: (w) => `拉开一点距离，只跟${w}碰一下杯`,
    no: () => "「这么多人看着，算了。」",
    altOk: [(w) => `碰杯时${w}冲你眨眨眼，旁人只当是敬酒。`, (w) => `${w}把杯子挡在两人中间，像是无意，其实划了一道界。`],
    altFail: ["杯子碰得太响，几个人同时转过头来。", "你退得太开，她只好自己把话圆过去。"],
    refuseText: [(w) => `${w}收回手，转身去跟别人说话。`, (w) => `${w}点点头：「那就只喝酒。」她把椅子挪开半寸。`],
  },
  fondle: {
    name: "爱抚",
    entry: (w) => `说话不停。手伸进${w}的衣服里。`,
    titles: [(w) => `一边听${w}说话，一边把手伸进去`, (w) => `隔着衣服摸${w}`],
    setup: (w) => `${w}还在说话，由你把手伸进她衣服里`,
    approach: (w) => `手伸进${w}衣襟，正事照听`,
    ok: [
      (w) => `${w}把你的手按在自己乳房上，隔着布揉了两下，自己解开扣子让你摸到乳尖。她说话没停，只是越说越慢。你的另一只手滑进她腿间，摸到她湿了。`,
      (w) => `你从${w}腰后伸进裙子。她没有躲开。手指探到腿根，她夹住你的手，低声说：「上面那句再问一遍。」你问的时候，拇指正好按上她的阴蒂。`,
      (w) => `${w}抓住你的手腕，把你的手按进自己裤子。那里已经湿透。她咬着你的肩膀，让你两根手指进去，自己前后蹭，直到高潮，才把你的手抽出来。`,
    ],
    fail: [(w) => `${w}按住你的手：「这儿不行。手拿开。」她把扣子重新扣上。`],
    alt: (w) => `手只放在${w}腰上，听她把话说完`,
    no: (w) => `把手从${w}衣服里抽出来`,
    altOk: [(w) => `手停在${w}腰侧。她把话说完，才轻轻拍开你。`, (w) => `${w}按住你的手腕，却没推开，只让它停在原处。`],
    altFail: ["她说话说到一半卡住，把你的手挪回桌边。", "扣子绊住手指，只好作罢，听她把剩下的说完。"],
    refuseText: [(w) => `${w}自己把衣襟理平，话题转回正事。`, (w) => `${w}抓住你的手指抽出来，握了一下又松开。`],
  },
  oral: {
    name: "口",
    entry: (w) => `${w}已经蹲下去了。由着她。`,
    titles: [(w) => `让${w}用嘴`, (w) => `蹲下去，含住${w}`],
    setup: (w) => `${w}用嘴，正事还在进行`,
    approach: (w) => `由着${w}解开你的裤子`,
    ok: [
      (w) => `${w}解开你的裤子，含住你。她抬头看你一眼，确认你没拦，才含得更深。你射在她嘴里时，她咽下去，用拇指抹了抹唇角，把正事的下一句接着说完。`,
      (w) => `你把${w}按在墙上，撩起裙子，舔她的腿间。她已经湿了。她按着你的头发，低声数你舔的次数，数到高潮时把你的名字咬碎。`,
      (w) => `${w}和你轮流：她先含住你，舔到你快射；你再低头舔她，直到她夹着你的头高潮。两个人都没把正事耽误。`,
    ],
    fail: [(w) => `有人经过。${w}把你的裤子拉回去，只剩唇上一点水光。她摇头：「下回。」`],
    alt: (w) => `只吻${w}的嘴，不再往下`,
    no: () => "按住她的肩：「现在不行。」",
    altOk: [(w) => `只吻到${w}的唇。她舔了舔嘴角，把下一句话说完。`, (w) => `${w}抬头看你，停在吻上，没有再往下。`],
    altFail: ["门外脚步近了，她把唇移开，只剩呼吸还乱。", "她的膝盖磕到箱子，两人都笑出声，只好停。"],
    refuseText: [(w) => `${w}擦了擦嘴，站起来把正事接着办。`, (w) => `${w}从地上起来，拍拍裙子：「下回再说。」`],
  },
  mark: {
    name: "印记",
    entry: (w) => `在${w}颈侧留下吻痕。她没躲。`,
    titles: [(w) => `在${w}身上留下吻痕`, (w) => `让${w}咬你`],
    setup: (w) => `${w}要你留下痕迹，或自己咬上来`,
    approach: (w) => `吻${w}的颈侧，等她说停不停`,
    ok: [
      (w) => `${w}偏过头，把颈侧给你。你吻下去，再咬一口。她哼了一声，抓住你的手按上自己乳房：「下面也要。」你的手伸进她腿间，她湿了。吻痕留在锁骨上，紫红一块。`,
      (w) => `${w}咬你的肩，留下牙印。她自己解开胸衣，让你含住乳尖，同时她的手握住你，套到你射在她掌心。她看了看手上，笑着擦在你衣摆上。`,
      (w) => `你们互相在锁骨和大腿内侧留下吻痕。${w}最后跨坐上来，让你进入她，抽送时那些吻痕蹭着你的胸口。她高潮时咬住你另一侧肩膀。`,
    ],
    fail: [(w) => `${w}推开你的嘴：「别留印。今天还要见人。」`],
    alt: (w) => `只吻${w}的嘴角，不留痕迹`,
    no: () => "「别留印。」你退开。",
    altOk: [(w) => `吻停在${w}嘴角。她摸了摸颈侧，确认没有印。`, (w) => `${w}把领口拉高，你们只交换了一个不留痕的吻。`],
    altFail: ["她偏头太快，牙碰到锁骨，两人都停住。", "领口滑了一下，她立刻拽回去，不许再碰。"],
    refuseText: [(w) => `${w}捂住颈侧：「今天见人。」她把领子扣上。`, (w) => `${w}摇头，把你的唇推开，自己往前走。`],
  },
  clothes: {
    name: "半褪",
    entry: (w) => `解开${w}的扣子，衣裳只褪到一半。`,
    titles: [(w) => `把${w}的衣裳褪到一半`, (w) => `解开${w}的皮带，停在那里`],
    setup: (w) => `${w}的衣裳只解开一半，正事还在手上`,
    approach: (w) => `解开${w}的扣子，问她要不要再往下`,
    ok: [
      (w) => `${w}的外衣挂在肘弯，胸衣解开，乳房露着。你含住一边乳尖，手从半褪的裙子伸进去。她湿了。皮带还挂在胯上，叮一声，她按住你：「扣子别全解开。就这样进来。」你进入她，裙子堆在腰上。`,
      (w) => `你解开${w}的裤子，只褪到大腿。她没法迈步，只能扶着你。你的手指从后面伸进她腿间，她夹紧，高潮时裤子还卡在膝弯。`,
      (w) => `${w}把你的裤子解开，却不脱。她隔着衣裳坐上来，布料湿了一块，才把那块布拨开，自己坐下去把你吃进去。抽送时扣子一下一下碰着。`,
    ],
    fail: [(w) => `扣子卡住了。${w}笑出声，自己重新扣上：「算了，穿好再说。」`],
    alt: (w) => `只帮${w}把松开的带子重新系上`,
    no: (w) => `把${w}的衣襟拉回去：「穿好。」`,
    altOk: [(w) => `你替${w}把松开的带子系回去，她低声道谢，扣子一颗没再开。`, (w) => `${w}自己把皮带扣上，让你帮她把外衣拉齐。`],
    altFail: ["带子打了死结，她只好自己解，耽误了半句正事。", "扣子崩开一颗，滚到桌下，只好蹲下去找。"],
    refuseText: [(w) => `${w}把扣子一颗颗扣回去，看也不看你。`, (w) => `${w}抓住衣襟：「穿好再谈。」她退后一步。`],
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
  fondle: [(w) => `从${w}衣襟伸进去，正事照听。`, (w) => `隔着布揉${w}的乳尖，看她还说不说得下去。`, (w) => `手滑进${w}腿间，等她夹不夹。`],
  oral: [(w) => `由着${w}解开裤子含住。`, (w) => `把${w}按到墙边，撩裙去舔。`, (w) => `先让${w}含着，再低头换过来。`],
  mark: [(w) => `吻${w}的颈侧，等她说停不停。`, (w) => `在${w}锁骨上留一块印。`, (w) => `让${w}咬你的肩。`],
  clothes: [(w) => `解开${w}两颗扣子，停在那里。`, (w) => `把${w}的裙子褪到膝弯。`, (w) => `皮带还挂着，只把${w}的衣裳拨开。`],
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
  bath: (w) => `与${w}共浴`, endurance: (w) => `和${w}较一较劲`, tease: (w) => `撩拨${w}`, fondle: (w) => `隔着衣料摸${w}`, oral: (w) => `低头含住${w}`, mark: (w) => `在${w}颈侧留印`, clothes: (w) => `只解开${w}一半扣子`, drinking: (w) => `和${w}斗酒`,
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
  tease: ["撩拨", "凑近了又退开，看她什么时候沉不住气"],
  fondle: ["爱抚", "办事时把手伸进她衣服里"],
  oral: ["口", "用嘴含住、舔"],
  mark: ["印记", "吻和咬，在身上留下痕迹"],
  clothes: ["半褪", "扣子解开，衣裳只褪到一半"],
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
    entry: (kinds, who) => (MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).entry(who),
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
      ok: (kinds, who, i) => rot((MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).altOk, i)(who),
      fail: (kinds, i) => rot((MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).altFail, i),
    },
    refuse: { label: (kinds, who) => (MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).no(who), text: (kinds, who, i) => rot((MODULE_ZH[kinds[0]!] ?? MODULE_ZH.discreet!).refuseText, i)(who) },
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
    entry: (kinds, who) => {
      switch (kinds[0]) {
        case "exhibition": return `The lamp is still on. Pull ${who} close and don't hide.`;
        case "discreet": return `${who} nods toward the dark. Follow her.`;
        case "quest_tease": return `${who} is still working. Put your hand inside her clothes.`;
        case "mid_task": return `Keep talking. Let ${who} handle what's under the table.`;
        case "observed": return `Move in on ${who} where people can see, and watch how she answers.`;
        case "fondle": return `Keep talking. Slide your hand into ${who}'s clothes.`;
        case "oral": return `${who} is already kneeling. Let her.`;
        case "mark": return `Leave a kiss-mark on ${who}'s neck. She doesn't pull away.`;
        case "clothes": return `Undo ${who}'s buttons. Leave the rest half-on.`;
        default: return `Stay close to ${who} while you finish this.`;
      }
    },
    titles: (kinds, who) => {
      switch (kinds[0]) {
        case "fondle": return [`Keep talking while your hand finds ${who}`, `Stroke ${who} through her clothes`];
        case "oral": return [`Let ${who} use her mouth`, `Kneel and lick ${who}`];
        case "mark": return [`Leave a kiss-mark on ${who}`, `Let ${who} bite you`];
        case "clothes": return [`Undo ${who} only halfway`, `Stop at ${who}'s belt`];
        case "exhibition": return [`Stand in the light with ${who}`, `Let people see ${who} and you`];
        case "discreet": return [`Slip behind the stacks with ${who}`, `Hide with ${who} one wall away`];
        case "quest_tease": return [`Tease ${who} while she works`, `Keep ${who} talking with your hand busy`];
        case "mid_task": return [`Keep the talk going; let ${who} work below`, `Don't stop the job or ${who}`];
        default: return [`Watch how ${who} answers in front of people`, `Stay close to ${who} while you finish this`];
      }
    },
    summary: (kinds, who, obs) => `${who} leans in: the job still gets done, just differently${kinds.includes("exhibition") || kinds.includes("observed") ? ` — ${obs || "the people here"} can see, and say they don't mind` : " — nobody can see from where they stand"}. Say no and ${who} lets it go.`,
    approach: (kinds, who) => {
      switch (kinds[0]) {
        case "fondle": return `Slide a hand into ${who}'s clothes and keep listening`;
        case "oral": return `Let ${who} unfasten you`;
        case "mark": return `Kiss ${who}'s neck and wait`;
        case "clothes": return `Undo ${who}'s buttons and ask if she wants more`;
        case "exhibition": return `Pull ${who} into the light and don't hide`;
        case "discreet": return `Pull ${who} into the dark and keep quiet`;
        case "quest_tease": return `Lean to ${who}'s ear and see if she can still talk`;
        case "mid_task": return `Keep a straight face and let ${who} carry on`;
        default: return `Move in on ${who} where people can see`;
      }
    },
    success: (kinds, who, obs, i) => {
      const lines: Record<string, string[]> = {
        fondle: [
          `${who} presses your hand to her breast, then into her trousers; she is already wet, and she comes on your fingers without dropping the sentence she was saying.`,
          `Your hand finds ${who} under her skirt. She grips your wrist, two fingers inside her, and rides them until she comes, then pulls you out and keeps talking.`,
        ],
        oral: [
          `${who} unfastens you and takes you in her mouth. She swallows, wipes her lip, and finishes the next line of business.`,
          `You kneel, lift ${who}'s skirt and lick her until she comes with your name between her teeth; the job still gets done.`,
        ],
        mark: [
          `${who} turns her throat to you. You bite; she puts your hand between her thighs, already wet, and a dark mark sits on her collarbone.`,
          `${who} bites your shoulder, bares her breasts, and strokes you until you come in her palm; she wipes it on your hem.`,
        ],
        clothes: [
          `${who}'s dress hangs at her elbows, breasts bare. She says leave the rest on, and you enter her with the skirt still at her waist.`,
          `You push ${who}'s trousers only to her thighs. She can't step; your fingers find her wet from behind until she comes with the cloth still at her knees.`,
        ],
        exhibition: [
          `${who} opens her bodice in the light, puts your hand under her skirt, already wet, and comes where ${obs || "someone"} can see.`,
          `${who} leans on the rail, skirt at her waist. You enter her; she lifts her chin so the lamp shows every thrust.`,
        ],
        discreet: [
          `One wall away from voices, ${who} lifts her skirt and you enter her; she bites your shoulder and comes without a sound.`,
          `${who} kneels in the dark and takes you in her mouth, a hand over her own lips, until you come on her tongue.`,
        ],
        quest_tease: [
          `Your fingers keep ${who} wet under the table while she finishes every number; she glares, thighs still closed on your hand.`,
          `You roll ${who}'s nipple under the cloth. She smiles through the bargain; her inner thigh is wet when she stands.`,
        ],
        mid_task: [
          `${who} unfastens you under the table and doesn't stop until you come in her mouth; the last sentence lands clean.`,
          `${who} puts your fingers between her legs and comes on them while nodding at the person across the table.`,
        ],
        observed: [
          `${obs || "Someone"} watches: ${who} bares her breasts, straddles you, and comes looking only at you.`,
          `${who} puts your hand on her nipple, tells ${obs || "the watcher"} they may look, not touch, then lets you inside her.`,
        ],
      };
      return rot(lines[kinds[0]!] ?? lines.discreet!, i);
    },
    failure: (kinds, who, _obs, i) => rot({
      fondle: [`${who} stills your hand. "Not here." She buttons up.`, `${who} catches your wrist and puts it back on the table.`],
      oral: [`Someone passes. ${who} fastens you again, a shine still on her lip. "Later."`, `Footsteps. ${who} sits up and wipes her mouth.`],
      mark: [`${who} pushes your mouth away. "No marks. I still have to be seen."`, `${who} covers her throat. "Not today."`],
      clothes: [`A button jams. ${who} laughs and does it up. "Leave it."`, `${who} pulls her dress closed. "Dressed first."`],
      exhibition: [`The lamp swings. You both scramble. ${who} covers herself, face hot.`, `Wind takes her wrap; it turns into a joke, and she pulls you inside.`],
      discreet: [`Footsteps stop outside. ${who} pins you still until they go. That's all for today.`, `A face appears at the stacks. ${who} hugs you like a couple waiting for a boat.`],
      quest_tease: [`You go too far; ${who} misspeaks and stamps your foot.`, `${who} loses the number and glares you off.`],
      mid_task: [`Your cup tips; everyone looks at you, then at ${who}.`, `Wine hits the table. ${who} sits up straight and talks faster.`],
      observed: [`Eyes find you. ${who} flushes and pushes your hand away.`, `${who} steps back the moment someone looks over.`],
    }[kinds[0]!] ?? [`Footsteps stop right outside; ${who} goes still until they pass.`, `Your cup tips over; everyone looks at you, then at ${who}.`], i),
    alt: {
      label: (kinds, who) => {
        switch (kinds[0]) {
          case "mid_task": return `Put your hands back on the table and keep ${who} out of it.`;
          case "exhibition": return `Stand in the light with ${who}, fully dressed.`;
          case "fondle": return `Leave your hand on ${who}'s waist and just listen.`;
          case "oral": return `Kiss ${who}'s mouth and go no further.`;
          case "mark": return `Kiss the corner of ${who}'s mouth; leave no mark.`;
          case "clothes": return `Only retie ${who}'s loosened strap.`;
          case "discreet": return `Hide with ${who} and only watch the door.`;
          case "quest_tease": return `Watch ${who}'s back and don't interrupt.`;
          default: return `Clink glasses with ${who} and keep a little space.`;
        }
      },
      ok: (kinds, who, i) => rot({
        fondle: [`Your hand stays at ${who}'s waist until she finishes talking.`, `${who} holds your wrist still, and leaves it there.`],
        oral: [`You stop at ${who}'s mouth. She licks her lip and says the next line.`, `${who} looks up, and the kiss is all.`],
        mark: [`The kiss stays at ${who}'s mouth. She checks her throat: no mark.`, `${who} pulls her collar up after one unmarked kiss.`],
        clothes: [`You retie ${who}'s strap. She thanks you, buttons still closed.`, `${who} buckles her belt and lets you straighten her coat.`],
        exhibition: [`${who} pulls her wrap tight and only stands with you in the light.`, `${who} leans on the rail, fully dressed, and talks more than usual.`],
        discreet: [`Behind the stacks, ${who} counts heads and taps your wrist.`, `${who} holds up one finger; you listen the footsteps out.`],
        quest_tease: [`${who} finishes the job and gives you a look that says it'll do.`, `You keep the idle away while ${who} talks the price down.`],
        mid_task: [`Both hands on the table. ${who} lands the last line clean.`, `${who} tucks her knees in; the talk ends, no one smiles first.`],
        observed: [`${who} winks over the glass; everyone else sees a toast.`, `${who} sets her cup between you, a quiet line.`],
      }[kinds[0]!] ?? [`${who} wraps up the job neatly and bumps your shoulder on the way out.`, `${who} finishes the job and winks at you: later.`], i),
      fail: (kinds, i) => rot({
        fondle: ["She loses the sentence and moves your hand back.", "A button catches; you stop and let her finish talking."],
        oral: ["Footsteps. She turns her mouth away, breath still uneven.", "Her knee hits a crate; you both laugh and stop."],
        mark: ["She turns too fast; teeth click on bone, and you both freeze.", "Her collar slips; she yanks it back and forbids another touch."],
        clothes: ["The strap knots. She has to pick it apart mid-sentence.", "A button pops and rolls; you both kneel to find it."],
        exhibition: ["The lamp pops. You go downstairs.", "The wind steals the words; you last a minute and leave."],
        discreet: ["Someone pauses outside; you pretend to hunt for cargo.", "A sack slumps; you have to come out early."],
        quest_tease: ["You cut in; they hear the slip and raise the price.", "She loses a digit and has to start the count again."],
        mid_task: ["You both miss a line and have to walk it back.", "A cup ticks the saucer; the other side looks up."],
        observed: ["The glasses meet too loud; several heads turn.", "You step too far back; she has to cover the pause."],
      }[kinds[0]!] ?? ["Neither of you can focus; the job drags.", "You both hold your breath through it; neither speaks first."], i),
    },
    refuse: {
      label: (kinds, who) => {
        switch (kinds[0]) {
          case "mid_task": return `Brush ${who}'s hand away under the table.`;
          case "exhibition": return "\"Back inside; it's cold.\"";
          case "fondle": return `Take your hand out of ${who}'s clothes.`;
          case "oral": return `Hold her shoulder: "Not now."`;
          case "mark": return `"No marks." You step back.`;
          case "clothes": return `Pull ${who}'s collar closed: "Stay dressed."`;
          case "discreet": return `Catch ${who}'s hand: "Watch first."`;
          case "quest_tease": return `Step back: "Finish the job first."`;
          default: return `"Too many eyes. Never mind."`;
        }
      },
      text: (kinds, who, i) => rot({
        fondle: [`${who} smooths her collar and turns back to the work.`, `${who} draws your fingers out, squeezes once, and lets go.`],
        oral: [`${who} wipes her mouth and stands, back to business.`, `${who} gets up, brushes her skirt: "Another time."`],
        mark: [`${who} covers her throat. "I have to be seen today." She buttons the collar.`, `${who} shakes her head, turns your mouth away, and walks on.`],
        clothes: [`${who} does every button without looking at you.`, `${who} catches her collar: "Dressed, then talk." She steps back.`],
        exhibition: [`${who} nods, dims the lamp herself, and says nothing else.`, `${who} wraps up: "Inside, then." She goes first.`],
        discreet: [`${who} tugs her cap down and goes to watch.`, `${who} huffs and slips into the dark without you.`],
        quest_tease: [`${who} sets her cuffs and doesn't miss a line.`, `${who} glares: "Work first." She turns a page.`],
        mid_task: [`${who} draws her hand back, straightens her collar, and talks on.`, `${who} stops under the table, glances once, and doesn't touch again.`],
        observed: [`${who} takes her hand back and talks to someone else.`, `${who} nods. "Drinks only." She shifts her chair.`],
      }[kinds[0]!] ?? [`${who} shrugs and gets back to work.`, `${who} clicks their tongue, sits up straight and carries on.`], i),
    },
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
  tease: "a game of almost-touches and denials", fondle: "a hand inside her clothes while the talk goes on", oral: "mouth, not hands, and the job still gets done", mark: "a kiss-mark left where a collar can hide it", clothes: "buttons undone, the rest still on", drinking: "a drinking game with forfeits", roleplay: "playing parts in a private fantasy",
  bondage: "silk ties and trust, negotiated up front", dominance: "a negotiated struggle for control", stealth_tryst: "a tryst that must not be overheard",
  bargain: "a favour traded for a favour, terms set by you", manipulation: "a willing partner steered toward your ends",
  corruption: "coaxing a principled partner, eyes open, into indulgence", power_play: "an agreed game of command and surrender with real stakes",
  leverage: "pleasure freely traded for secrets and favours", temptation: "an offer they want to accept and should not",
};

export function strings(lang: string): Strings {
  return isZh(lang) ? ZH : EN;
}
