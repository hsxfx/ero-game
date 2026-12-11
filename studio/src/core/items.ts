import type { RtItem } from "../runtime/types";
import { isZh } from "../i18n/strings";

/**
 * Items Studio can stock in shops and hand out as rewards (SRD 5.1 consumables plus quest-free
 * trade goods). Prices are in gold; `value` is what a shop pays before its sell rate.
 */
export const ITEM_CATALOG: Record<string, { zh: { name: string; description: string }; en: { name: string; description: string }; rules: Omit<RtItem, "id" | "name" | "description"> }> = {
  potion_healing: {
    zh: { name: "治疗药水", description: "一口饮尽，恢复 2d4+2 点生命值。" },
    en: { name: "Potion of Healing", description: "Restores 2d4+2 HP (SRD 5.1)." },
    rules: { value: 50, use: { heal: "2d4+2", action: "action" } },
  },
  potion_greater_healing: {
    zh: { name: "强效治疗药水", description: "瓶底沉着金色的渣，喝下去能恢复 4d4+4 点生命值。" },
    en: { name: "Potion of Greater Healing", description: "Restores 4d4+4 HP (SRD 5.1)." },
    rules: { value: 150, use: { heal: "4d4+4", action: "action" } },
  },
  antitoxin: {
    zh: { name: "解毒剂", description: "苦得发涩的药剂，喝下后一小时内更能扛住毒素。" },
    en: { name: "Antitoxin", description: "Advantage on saving throws against poison for 1 hour (SRD 5.1)." },
    rules: { value: 50, use: { action: "action", modifiers: [{ key: "save.con", mode: "adv", duration: "scene" }] } },
  },
  healers_kit: {
    zh: { name: "医疗包", description: "绷带、药膏和夹板，能替倒下的同伴稳住伤势。" },
    en: { name: "Healer's Kit", description: "Bandages, salves and splints (SRD 5.1)." },
    rules: { value: 5, use: { heal: "1d4", action: "action" } },
  },
};

export const SHOP_STOCK_BY_ACT: Record<1 | 2 | 3, string[]> = {
  1: ["potion_healing", "healers_kit"],
  2: ["potion_healing", "antitoxin", "potion_greater_healing"],
  3: ["potion_healing", "potion_greater_healing", "antitoxin"],
};

export function catalogItem(id: string, lang: string): Omit<RtItem, "id"> | undefined {
  const c = ITEM_CATALOG[id];
  if (!c) return undefined;
  return { ...(isZh(lang) ? c.zh : c.en), ...c.rules };
}

/** The hub choice that opens a shop and the line the shop opens on; `i` rotates the wording between chapters. */
export function shopLines(lang: string, shop: string, keeper: string | undefined, i = 0): { choice: string; open: string } {
  const zh = isZh(lang);
  const choice = zh
    ? [`看看${shop}有什么货`, `去${shop}补点货`, `到${shop}前停一停`, `翻翻${shop}的存货`]
    : [`Browse ${shop}`, `Restock at ${shop}`, `Stop by ${shop}`, `Look over ${shop}'s goods`];
  const open = keeper
    ? zh
      ? [`${keeper}把货一样样摆上柜台，报价时眼皮都不抬。`, `${keeper}掀开油布，药瓶在灯下晃出一圈圈光。`, `${keeper}拍了拍钱袋，示意先看钱再看货。`, `${keeper}从箱底翻出几样新货，说这回是熟人价。`]
      : [`${keeper} sets the goods out on the counter, quoting prices without looking up.`, `${keeper} pulls back an oilcloth; vials glint in the lamplight.`, `${keeper} pats a coin purse: money first, then goods.`, `${keeper} digs a few new pieces out of a crate and calls it a friend's price.`]
    : zh
      ? [`${shop}的柜台上摆满了瓶瓶罐罐，价签用炭笔写得歪歪扭扭。`, `${shop}的木架上新添了几样货，灰还没积起来。`, `${shop}前挂着一盏风灯，货品按价钱排成一排。`, `${shop}的摊布被风掀起一角，露出底下压着的药包。`]
      : [`${shop}'s counter is crowded with jars and vials, prices scrawled in charcoal.`, `A few new pieces sit on ${shop}'s shelves, not yet dusty.`, `A storm lantern hangs over ${shop}; the goods are lined up by price.`, `Wind lifts a corner of ${shop}'s cloth, showing the herb packets beneath.`];
  return { choice: choice[i % choice.length]!, open: open[i % open.length]! };
}
