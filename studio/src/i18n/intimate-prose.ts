import type { IntimateKind } from "./zh-variety";
import type { Location, NsfwFraming } from "../ir/types";

/**
 * Frame for an intimate beat's success prose: the stub joins setting + the partner asking + the
 * beat's core line (`nsfwSuccess`) + aftermath, so a text-only scene is finer than a CG caption
 * (core/intimate-screen.ts#PROSE_FLOOR). Settings follow the location's kind so a cave does not
 * grow candles and a dock does not grow beeswax. Every combination clears the text-only floor
 * and the clarity screen.
 */
export interface IntimateFrame { setting: string[]; ask: string[]; after: string[] }
export type LocKind = Location["kind"];

const ASK_ZH: Record<IntimateKind, ((who: string) => string)[]> = {
  contract: [
    (who) => `${who}把条件一条条摆出来，指尖点着你的掌心，每说一条就停下，等你点头才往下说。`,
    (who) => `「先说好，这是买卖，也是我情愿的。」${who}伸出手，等你自己来握。`,
    (who) => `${who}把钱袋推到一边，手指按在袋口上：「账算完了，剩下的——你说要，我才给。」`,
    (who) => `${who}用指甲敲着桌面上那张字据：「签之前你还能说不，签了就别后悔。」`,
  ],
  temptation: [
    (who) => `${who}把杯子递到你唇边，却没松手：「想清楚了？现在还能说不。」`,
    (who) => `${who}凑近半寸又停住，鼻尖几乎碰到你，像在等你先越过那条线。你越过去了。`,
    (who) => `「我不该这样的。」${who}说着，却没有退开，手还搭在你的袖口上，只问你一句：「你呢？」`,
    (who) => `${who}解下领口第一枚扣子，又按住第二枚，抬眼问你：「还要不要？我听你的。」`,
  ],
  play: [
    (who) => `${who}挑着眉立下规矩：谁先笑出声谁就输，输的人得答应对方一件事——你点头应了。`,
    (who) => `「这一局你要是赢了，」${who}慢慢解开袖扣，「就由你说下一步。」`,
    (who) => `${who}把骰子扣进你手心：「掷吧，点数大的先开口要，点数小的可以说不。」`,
    (who) => `${who}蒙住你的眼睛，凑在你耳边问：「猜猜我下一步碰哪里？猜错了，就停。」`,
  ],
  tender: [
    (who) => `${who}问你冷不冷，没等你回答，就把你的手拉进自己的袖子里，又停下来看你愿意不愿意。`,
    (who) => `「留下来吧，」${who}的声音很低，「你要是想走，我也不拦。」你没有走。`,
    (who) => `${who}替你把散开的头发别到耳后，停了停，问：「可以吗？」你点了头。`,
    (who) => `${who}把额头抵在你肩上，过了很久才开口：「今晚别让我一个人，好不好？」`,
  ],
  care: [
    (who) => `${who}让你转过身去，指尖先在你肩胛上试了试力道：「疼就说。」`,
    (who) => `热水升起白汽，${who}把布巾拧干搭在你肩上，问你要不要再烫一点，烫了就喊停。`,
    (who) => `${who}一边解开你护腕的绑带一边念叨，每解一处都抬眼看你，等你点头。`,
    (who) => `${who}把药油在掌心搓热，先问你哪儿酸，再一处一处按下去。`,
  ],
  control: [
    (who) => `${who}把绳结在你眼前晃了晃：「规矩我来定，停不停由你说，说『灰烬』我就松手。」`,
    (who) => `${who}托起你的下巴，一字一句地问：「今晚听我的，你答应吗？」等你点了头才松开。`,
    (who) => `${who}绕着你走了一圈，脚步很慢：「想停就说停，我不会笑你。」`,
    (who) => `${who}把你的手腕并在一起，没有用力，只问：「这样可以吗？」`,
  ],
};

/** Location-typed settings: interior lamps vs exterior tide vs dungeon drip. */
const SETTING_ZH: Record<LocKind, ((loc: string) => string)[]> = {
  interior: [
    (loc) => `${loc}的灯芯噼啪响了一声，墙上两个人的影子跟着晃了晃，又挨近了些。`,
    (loc) => `${loc}里还留着白天的酒气和松脂味，炉火压得很低，只映红了半边墙。`,
    (loc) => `${loc}里只点着一根蜡烛，烛泪顺着烛台淌下来，空气里有股淡淡的蜂蜡香。`,
    (loc) => `雨点敲着${loc}的屋檐，炉边烘着的斗篷冒出一点湿热的羊毛味。`,
    (loc) => `${loc}的门闩刚落下，过道里脚步声远了，只剩梁上老鼠轻跑。`,
    (loc) => `${loc}角落那张旧桌还温着一壶酒，木纹里沁着去年的渍。`,
    (loc) => `${loc}的窗纸被风鼓起来又瘪下去，灯焰斜了斜，又立直。`,
    (loc) => `${loc}地面铺着干芦苇，踩上去沙沙响，像有人怕惊醒外头。`,
  ],
  exterior: [
    (loc) => `${loc}的潮声一阵紧过一阵，栈板被打湿，灯笼在盐风里晃。`,
    (loc) => `夜里的${loc}很静，檐下的灯笼还亮着，远处有人收摊，木板一块块合上的声音传得很远。`,
    (loc) => `${loc}的栏杆上结了一层盐霜，风把你们的衣角吹到一起。`,
    (loc) => `${loc}的水面把远处一点灯火揉碎了，脚下的木板还在渗水。`,
  ],
  district: [
    (loc) => `${loc}的巷子里还飘着摊位收起来的香料味，布帘一放，人声立刻远了。`,
    (loc) => `${loc}尽头那盏灯笼被风吹得来回晃，布幌子拍在墙上，一下一下。`,
    (loc) => `${loc}的石阶还留着白天的油渍，你们挤在两摊之间，谁也看不见。`,
  ],
  wilderness: [
    (loc) => `${loc}的苔藓踩上去很软，远处有一声狼嚎，近处只有你们的呼吸。`,
    (loc) => `${loc}的蕨叶刮过小腿，夜露顺着叶尖滴在你手背上。`,
    (loc) => `${loc}没有路灯，只有你随身那一点火折子，把${loc}的树干照出一块暖色。`,
  ],
  dungeon: [
    (loc) => `${loc}的石壁在滴水，每滴都响在空处，空气里全是盐和朽木的味道。`,
    (loc) => `${loc}里潮气贴着皮肤，船骨或者梁木在暗处咯吱一声。`,
    (loc) => `${loc}没有窗，只有缝里渗进来的一点光，照见地上一层细盐。`,
  ],
};

const AFTER_ZH: ((who: string) => string)[] = [
  (who) => `天快亮时，${who}裹着你的斗篷睡着了，呼吸声很轻，一只手还攥着你的衣角。`,
  (who) => `后半夜灯油烧干了，黑暗里只听见${who}在你耳边一下一下数你的心跳。`,
  (who) => `${who}起身倒水，回来时带进一股夜风的凉意，又钻回你怀里，冰凉的脚贴着你的小腿。`,
  (who) => `${who}趴在你胸口，用手指在你皮肤上一笔一笔写自己的名字，写错了就重来。`,
  (who) => `枕边留着${who}发间的皂角香，人已经坐在窗边系靴带了，回头冲你笑了一下。`,
  (who) => `${who}把你的手拉过去垫在脸下，嘟囔了一句明天还要早起，就再没出声。`,
];

const ASK_EN: Record<IntimateKind, ((who: string) => string)[]> = {
  contract: [(who) => `${who} sets out the terms one by one, tapping your palm, and waits for your nod before each.`, (who) => `"Business first, and I'm willing," ${who} says, holding out a hand for you to take.`],
  temptation: [(who) => `${who} holds the cup to your lips but doesn't let go: "You can still say no."`, (who) => `${who} leans in, stops a breath away, and waits for you to close the gap.`],
  play: [(who) => `${who} sets the rule: whoever laughs first loses, and you nod.`, (who) => `"Win this round," ${who} says, unbuttoning a cuff, "and you decide what comes next."`],
  tender: [(who) => `${who} tucks your hair behind your ear and asks, "Is this all right?" You nod.`, (who) => `"Stay," ${who} says quietly. "If you want to go, I won't stop you." You stay.`],
  care: [(who) => `${who} turns you around and tests the pressure on your shoulder: "Tell me if it hurts."`, (who) => `Steam rises; ${who} wrings out the cloth, lays it warm on your shoulder, and asks if you want it hotter.`],
  control: [(who) => `${who} lifts your chin and asks, "Tonight you follow my rules. Say the word and I stop. Yes?" You nod.`, (who) => `${who} holds your wrists together without force and asks, "Is this all right?"`],
};
const SETTING_EN: Record<LocKind, ((loc: string) => string)[]> = {
  interior: [(loc) => `The lamp in ${loc} gutters and the shadows on the wall sway with it.`, (loc) => `Rain ticks on the roof of ${loc}; the fire is banked low and smells of pine.`],
  exterior: [(loc) => `Tide hushes against ${loc}; lanterns rock in the salt wind.`, (loc) => `The boards of ${loc} are wet; a far stall is being shut, plank by plank.`],
  district: [(loc) => `Spice from the packed stalls still hangs in ${loc}; a curtain drops and the noise falls away.`],
  wilderness: [(loc) => `Moss underfoot in ${loc}; a wolf calls far off, and only your breath is close.`],
  dungeon: [(loc) => `${loc} drips. Salt and rotten timber. No window, just a seam of light.`],
};
const AFTER_EN: ((who: string) => string)[] = [
  (who) => `Near dawn ${who} falls asleep in your cloak, breathing softly.`,
  (who) => `When the oil runs out, ${who} counts your heartbeat aloud in the dark.`,
  (who) => `${who} leaves the scent of soap on the pillow and is already lacing boots by the window.`,
];

const pool = <T>(m: Record<LocKind, T[]>, k: LocKind | undefined): T[] => m[k ?? "interior"] ?? m.interior;

/**
 * Setting / ask / after pools for one beat. `locKind` picks the setting (candles stay indoors;
 * salt and drip stay in wrecks). `framing` is reserved for callers that already chose the ask kind.
 */
export function intimateFrame(
  lang: string,
  kind: IntimateKind,
  who: string,
  later: string,
  loc: string,
  locKind: LocKind = "interior",
  _framing: NsfwFraming = "warm",
): IntimateFrame {
  const zh = lang.toLowerCase().startsWith("zh");
  return {
    setting: pool(zh ? SETTING_ZH : SETTING_EN, locKind).map((f) => f(loc)),
    ask: (zh ? ASK_ZH : ASK_EN)[kind].map((f) => f(who)),
    after: (zh ? AFTER_ZH : AFTER_EN).map((f) => f(later)),
  };
}
