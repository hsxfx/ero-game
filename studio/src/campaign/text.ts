import { isZh } from "../i18n/strings";

/** Campaign scaffolding text: chapter titles, planted recalls and the default pivot choice. Not line pools. */
export function campaignText(lang: string) {
  const zh = isZh(lang);
  return {
    chapterTitle: (title: string, n: number, sub: string) => (zh ? `${title} · 第${n}章 ${sub}` : `${title} · Chapter ${n}: ${sub}`),
    shopName: (keeper?: string) => (keeper ? (zh ? `${keeper}的货摊` : `${keeper}'s stall`) : zh ? "路边货摊" : "Roadside stall"),
    pivotTitle: (beat: string) => (zh ? `抉择：${beat}` : `Decision: ${beat}`),
    pivotHeroic: zh ? "守住承诺，哪怕要多付代价" : "Keep your word, whatever it costs",
    pivotEvil: zh ? "趁乱把好处揣进自己口袋" : "Pocket the advantage while you can",
    pivotRecall: (path: "heroic" | "evil") => (path === "heroic"
      ? zh ? "上一章你守住了承诺，消息传得比你走得快，路上有人朝你点头。" : "You kept your word last chapter; the news travelled faster than you did, and people nod as you pass."
      : zh ? "上一章你把好处揣进了自己口袋，认得你的人都多看了你两眼。" : "Last chapter you pocketed the advantage; anyone who knows your face looks twice."),
    pivotKeyPoint: zh ? "主角在这里做出改变后续章节走向的道德抉择" : "the PC makes a moral decision that shapes the chapters ahead",
    rivalKeyPoint: (name: string) => (zh ? `宿敌${name}再次现身，双方的旧账又添一笔` : `the rival ${name} turns up again and the old score grows`),
    rivalRecall: (name: string) => (zh ? `${name}还记得上一次交锋，这回没打算客气。` : `${name} remembers your last meeting and has no intention of being polite.`),
    rivalFinale: (name: string) => (zh ? `${name}带着人堵住了去路，旧账今天要一次算清。` : `${name} blocks the way with hired blades; the old score gets settled today.`),
    rivalEnemy: zh ? "拦路匪徒" : "bandit",
    romanceRecall: (name: string) => (zh ? `${name}还记得上回的亲近，这次主动凑近了些。` : `${name} remembers how close you got last time and steps nearer on their own.`),
  };
}
