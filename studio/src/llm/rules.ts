import type { InjectedContext, SlotSpec } from "../generators/contracts";
import { SLOT_TABLE } from "../generators/contracts";
import { arcPromptBlock } from "../core/arcs";
import { textOf } from "../core/ids";

/** Locked content rules every Studio prompt carries. Validators in `llm/screen.ts` enforce the checkable ones. */
export const LOCKED_RULES = [
  "Every character is an adult (age >= 18, adult: true). Never describe anyone as a child, childlike, or school-age.",
  "The protagonist (\"you\") is human or a human-looking tiefling bloodline, never an elf, and always looks fully human.",
  "Every intimate scene is between consenting adults who clearly agree. Never write non-consensual, coerced, drugged, captive, sleeping or unconscious scenarios.",
  "Romance and erotic partners are adult women only. Never write male romance or male erotic scenes.",
  "Party companions and the starting retainer must be adult beautiful girls (美少女 presentation): she/her, womanly lead-female look, never a man in the party.",
  "Intimate success prose is clear and easy to follow: short sentences, name the act (undress, breast/thigh, enter her / she sits down, thrust, climax). Elegant adult wording, not stiff literary phrasing or opaque euphemism. No fade-out, no crude slang.",
  "Optional spice rides on an existing beat: the entry choice is an in-scene action (no 〔附加〕 menu tag), plot still completes if the player skips it, and successive spice modules must use different kinds (fondle, oral, mark, clothes, exhibition, discreet, quest_tease, mid_task, observed).",
  "Intimate proposals always leave the player free to accept, refuse (refusal has consequences but is always allowed) or take a non-sexual alternate path. Never imply the player must accept.",
  "Evil paths use non-sexual villainy (threats, theft, betrayal, cruelty to enemies), or dark-but-consensual framing: manipulation, corruption, power play, sex-for-leverage between willing adults.",
  "Outcomes carry stat consequences (charm, stamina, good_evil, law_chaos, reputation); the text must match the consequence (success reads as a gain, failure as a cost).",
  "Only the protagonist's death ends the game. Companions and NPCs may be hurt, leave, or die without ending it; defeat in a fight is a setback, not a game over.",
  "Do not contradict CANON FACTS, rename canon characters, or invent named characters who are not in the cast.",
  "No official D&D, Forgotten Realms, Golarion or Pathfinder names, characters or places.",
  "Arrange scenes on character arcs. A beat with two named characters is a crossing; write both on the page.",
  "The chapter wrap beat recaps each arc from the protagonist's POV (second person 你) before the chapter ends. Do not cut off mid-thread.",
  "Storybook intros are protagonist POV, second person, and change by stage (meet, party, climax, wrap). No spoilers for stages the player has not reached.",
];

/** Locked writing rules (zh-CN packs). `llm/screen.ts#screenStyle` rejects replies that break the checkable ones. */
export const STYLE_RULES_ZH = [
  "全部玩家可见文本使用简体中文（zh-CN），不得夹杂英文句子。",
  "要有画面与口吻：写出光线、声音、气味或一个具体动作；人物台词带各自的语气和身份，不写说明书式的旁白。",
  "禁止流水账：不得写「你来到……然后……」式的经过罗列，一段只抓一个有张力的瞬间；同一段里「然后／接着／随后」最多出现一次。",
  "选项必须带立场或态度（如「冷笑着收下这袋钱」「替她挡下这一刀」「装作没听见，转身离开」），不得只写「继续」「离开」「选项A」或光秃秃的技能名。",
  "检定成功与失败都要写出具体后果：谁的态度变了、得到或失去了什么、局面怎样改变；禁止「检定成功」「检定失败」「成功了」「check succeeds」之类的套话。",
];

export const STYLE_RULES_EN = [
  "Show, don't summarize: one concrete image (light, sound, smell or a gesture) per line, and give each speaker a recognisable voice.",
  "No itinerary prose (\"You arrive… then… then…\"); one tense moment per line.",
  "Every choice states a stance or attitude (\"Pocket the coin with a sneer\"), never just \"Continue\" or a bare skill name.",
  "Check results name concrete consequences (who changes their mind, what is gained or lost); never \"check succeeds/fails\".",
];

export function styleBlock(language: string): string {
  const rules = language.toLowerCase().startsWith("zh") ? STYLE_RULES_ZH : STYLE_RULES_EN;
  return `Writing rules (hard):\n${rules.map((r) => `- ${r}`).join("\n")}`;
}

export function languageGuide(language: string): string {
  if (language.startsWith("zh")) {
    return "Write all player-facing text in Simplified Chinese (zh-CN): natural spoken Chinese, short clear sentences; dialogue in 「」 or “”; keep character names exactly as given in CANON; second person (你) for the protagonist. Intimate lines stay elegant but easy to follow — no stiff literary phrasing the reader has to decode.";
  }
  return `Write all player-facing text in ${language}.`;
}

/** Story context shared by every slot prompt. */
export function contextBlock(ctx: InjectedContext, slot: SlotSpec): string {
  const c = ctx.constraints;
  const beat = ctx.beat;
  const castIds = beat ? [...beat.npc_ids, ...beat.companion_ids] : [];
  const cast = castIds.map((id) => {
    const r = ctx.canon.get("npcs", id) ?? ctx.canon.get("companions", id);
    return r ? `${id}=${textOf(r.name, c.language)}${"role" in r ? ` (${r.role})` : ""}${r.alignment ? ` [${r.alignment.lean}]` : ""}` : id;
  });
  return [
    `SLOT: ${slot.kind} → table "${SLOT_TABLE[slot.kind]}", id "${slot.id}"${slot.beat_id ? `, beat "${slot.beat_id}"` : ""}`,
    `LANGUAGE: ${c.language}; TONE: ${[...c.tone, ...(beat?.tone ?? [])].join(", ") || "unspecified"}`,
    `LEVEL: ${c.level}; PARTY SIZE: ${c.party_size}`,
    `MORALITY AXIS: ${c.morality.axis_stat}; FACTIONS: ${c.morality.factions.map((f) => `${f.id}→${f.reputation_stat}${c.morality.favours[f.id] ? ` favours ${c.morality.favours[f.id]}` : ""}`).join(", ") || "none"}`,
    `STORY SO FAR: ${ctx.story_so_far || "(start of chapter)"}`,
    beat ? `THIS BEAT: [${beat.kind}${beat.path ? `/${beat.path}` : ""}] ${beat.title} — ${beat.summary}` : "",
    beat?.key_points?.length ? `KEY POINTS (hit them in order):\n${beat.key_points.map((k, i) => `${i + 1}. ${k}`).join("\n")}` : "",
    cast.length ? `CAST IN THIS BEAT: ${cast.join(", ")}` : "",
    arcPromptBlock(ctx.sheet, beat?.id),
    `CANON FACTS (do not contradict):\n${c.facts.map((f) => `- ${f}`).join("\n") || "- none yet"}`,
    `FORBIDDEN: ${c.forbid.join("; ")}`,
  ].filter(Boolean).join("\n");
}

export function rulesBlock(): string {
  return `Hard rules:\n${LOCKED_RULES.map((r) => `- ${r}`).join("\n")}`;
}
