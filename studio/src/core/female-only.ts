import { textOf } from "./ids";

/**
 * Romance and erotic content is female-only: the player is drawn to women, so every intimate-beat
 * partner and every consenting onlooker must be a woman.
 * Party companions (and the starting retainer) must be beautiful-girl / 美少女 presentation:
 * never a man in the party. Gender comes from `pronouns`; when a record has none (older stub
 * output, imports), the Chinese name decides if it carries a clear marker.
 */
export interface Gendered {
  id: string;
  name?: unknown;
  pronouns?: string;
}

export type Gender = "female" | "male" | "unknown";

/** Name parts that only appear in men's names in this game's cast, or are unmistakable. */
const MALE_MARK = /卡西安|雷德里克|奥斯温|萨洛林|费兰|戈里克|卡兰|巴恩|巴尔托|黑瑟|塞巴德|葛文|欧伦|莫德雷|柯林|奥瑟兰|杜恩|哈尔|先生|大叔|大爷|老爷|少爷|公子|汉子|老头|老汉|男人|修士|神父|国王|王子|公爵|伯爵|男爵|船长先生/;
/** Name parts that mark a woman. */
const FEMALE_MARK = /夫人|太太|小姐|姑娘|娘|妈|婆|姨|婶|姐|妹|嫂|修女|女王|公主|女巫|女|女士|大妈/;

export function genderOf(c: Gendered | undefined, language = "zh-CN"): Gender {
  if (!c) return "unknown";
  const p = (c.pronouns ?? "").trim().toLowerCase();
  if (/^(she|her|她)/.test(p)) return "female";
  if (/^(he|him|他)/.test(p)) return "male";
  const name = typeof c.name === "string" ? c.name : c.name ? textOf(c.name as never, language) : "";
  if (MALE_MARK.test(name)) return "male";
  if (FEMALE_MARK.test(name)) return "female";
  return "unknown";
}

export const isFemale = (c: Gendered | undefined, language?: string): boolean => genderOf(c, language) === "female";
export const isMale = (c: Gendered | undefined, language?: string): boolean => genderOf(c, language) === "male";

/** Party companions and the starting retainer must present as beautiful girls. */
export function companionGenderError(c: Gendered, language?: string): string | undefined {
  if (isMale(c, language)) return `"${c.id}" is a man; party companions must be beautiful girls`;
  if (!isFemale(c, language)) return `"${c.id}" needs pronouns "she/her"; party companions must be beautiful girls`;
  return undefined;
}
