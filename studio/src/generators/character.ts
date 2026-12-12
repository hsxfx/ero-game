import { ABILITIES, SKILLS } from "../core/srd";
import type { AbilityScores, AlignmentTag, Companion, Npc, Path, Skill } from "../ir/types";
import { extractJson } from "../llm/json";
import { contextBlock, languageGuide, rulesBlock, styleBlock } from "../llm/rules";
import { cjkRatio, screenText } from "../llm/screen";
import type { LlmClient } from "../llm/types";
import type { InjectedContext, SlotGenerator, SlotResult, SlotSpec } from "./contracts";
import { companionCombat } from "./stub/characters";
import { STANDARD_ARRAY, VOICE_STYLES } from "./stub/pools";

const BACKGROUNDS = ["acolyte", "charlatan", "criminal", "entertainer", "folk_hero", "guild_artisan", "hermit", "noble", "outlander", "sage", "sailor", "soldier", "urchin"];
const POINT_COST: Record<number, number> = { 8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9 };
const PATHS: Path[] = ["heroic", "neutral", "evil"];
const TAGS: AlignmentTag[] = ["lawful", "chaotic", "good", "evil"];
const ATTITUDES = ["hostile", "unfriendly", "indifferent", "friendly", "helpful"] as const;

/** Standard array in any order, or a legal 27-point buy (8..15 before ancestry bonuses). */
export function legalAbilityScores(a: Record<string, unknown>): a is AbilityScores {
  const vals = ABILITIES.map((k) => a[k]);
  if (!vals.every((v) => Number.isInteger(v))) return false;
  const nums = vals as number[];
  if ([...nums].sort((x, y) => y - x).join() === STANDARD_ARRAY.join()) return true;
  return nums.every((v) => v in POINT_COST) && nums.reduce((s, v) => s + POINT_COST[v]!, 0) === 27;
}

function screenAll(fields: Record<string, string | undefined>, lang: string, errs: string[]): void {
  for (const [k, v] of Object.entries(fields)) {
    if (v === undefined) continue;
    if (!v.trim()) { errs.push(`${k}: empty`); continue; }
    if (v.length > 500) errs.push(`${k}: too long`);
    if (lang.startsWith("zh") && v.length >= 4 && cjkRatio(v) < 0.5) errs.push(`${k}: not ${lang}`);
    for (const h of screenText(v, false)) errs.push(`${k}: ${h.rule} ("${h.match}")`);
  }
}


/**
 * LLM character generator for npc and companion slots. The stub supplies a legal 5e build;
 * the model chooses ability spread, skills, background, alignment (companions may be grey or
 * evil unless the author fixed a leaning), voice, bio and an art-prompt appearance. Derived
 * numbers (HP, AC, attack bonus) are recomputed from the chosen scores, never taken from the model.
 */
export function createCharacterGenerator<K extends "npc" | "companion">(base: SlotGenerator<K>, client: LlmClient, opts: { temperature?: number } = {}): SlotGenerator<K> {
  return {
    id: `character.${client.id}.${base.kind}`,
    version: "0.1.0",
    kind: base.kind,
    async generate(ctx: InjectedContext, slot: SlotSpec<K>): Promise<SlotResult<K>> {
      const draft = await base.generate(ctx, slot);
      const lang = ctx.constraints.language;
      const isComp = base.kind === "companion";
      const rec = structuredClone(draft.record) as Npc | Companion;
      const authored = (slot.request as { draft: { leaning?: Path; age?: number; role?: string } }).draft;
      const fixedLean = isComp ? authored.leaning : undefined;
      const contract = isComp
        ? `{"age": int>=18, "apparent_age": int>=18, "pronouns": "she/her", "background": one of ${JSON.stringify(BACKGROUNDS)},
 "abilities": {"str","dex","con","int","wis","cha"} (standard array 15,14,13,12,10,8 in any order, or a 27-point buy), "skills": 2-4 of ${JSON.stringify(SKILLS)},
 "alignment": {"lean": "heroic|neutral|evil"${fixedLean ? ` (must be "${fixedLean}")` : " (grey/neutral and evil companions are welcome)"}, "tags": subset of ["lawful","chaotic","good","evil"]},
 "voice": {"style": one of ${JSON.stringify(VOICE_STYLES)}, "sample_lines": [2-3 lines]}, "motivation": text, "bio": 2-4 sentences,
 "banter": {"combat_start","low_hp","victory","nsfw_after": one line each}, "appearance": English art-prompt description of an adult beautiful girl (lead-female look, 1-2 sentences)}`
        : `{"age": int>=18, "apparent_age": int>=18, "pronouns": "she/her|he/him|they/them", "role": short role title${authored.role ? ` (keep: ${authored.role})` : ""},
 "alignment": {"lean": "heroic|neutral|evil", "tags": subset of ["lawful","chaotic","good","evil"]}, "attitude": one of ${JSON.stringify(ATTITUDES)},
 "voice": {"style": one of ${JSON.stringify(VOICE_STYLES)}, "sample_lines": [2-3 lines]}, "motivation": text, "bio": 2-4 sentences, "secret"?: text,
 "appearance": English art-prompt description (adult, 1-2 sentences)}`;
      const system = [
        `You design one ${isComp ? "party companion" : "non-player character"} for an adult (18+) fantasy CRPG built on 5e SRD rules.`,
        ...(isComp ? ["Party companions must be adult beautiful girls (美少女): pronouns she/her, womanly lead-female look, never a man."] : []),
        languageGuide(lang),
        rulesBlock(),
        styleBlock(lang),
        "Keep the character's name and ancestry exactly as given. Make them specific to the story and give them a want that can conflict with the protagonist.",
        `Reply with JSON only: ${contract}`,
      ].join("\n");
      const user = [
        contextBlock(ctx, slot),
        `CHARACTER: id ${rec.id}, name ${typeof rec.name === "string" ? rec.name : JSON.stringify(rec.name)}, ancestry ${rec.ancestry}${isComp ? `, class ${(rec as Companion).class}, combat roles ${(rec as Companion).combat_role.join("/")}` : `, role ${(rec as Npc).role}`}`,
        `AUTHOR NOTES: ${JSON.stringify(authored)}`,
      ].join("\n");
      const reply = await client.complete({
        system, user, key: `character:${slot.key}#${ctx.candidate}`, schema_ref: `character-${base.kind}`, seed: Math.floor(ctx.rng.next() * 2 ** 31), temperature: opts.temperature ?? 0.9,
      });
      const r = extractJson(reply) as Record<string, unknown>;
      const errs: string[] = [];
      const age = r.age, apparent = r.apparent_age ?? r.age;
      if (!Number.isInteger(age) || (age as number) < 18) errs.push(`age ${String(age)} is not adult`);
      if (!Number.isInteger(apparent) || (apparent as number) < 18) errs.push(`apparent_age ${String(apparent)} is not adult`);
      if (authored.age !== undefined && age !== authored.age) errs.push(`age must stay ${authored.age}`);
      const al = (r.alignment ?? {}) as { lean?: unknown; tags?: unknown };
      const lean = PATHS.find((p) => p === al.lean);
      if (!lean) errs.push(`alignment.lean ${String(al.lean)}`);
      if (fixedLean && lean !== fixedLean) errs.push(`alignment.lean must be ${fixedLean}`);
      const tags = Array.isArray(al.tags) ? (al.tags as unknown[]).filter((t): t is AlignmentTag => TAGS.includes(t as AlignmentTag)) : [];
      const voice = (r.voice ?? {}) as { style?: unknown; sample_lines?: unknown };
      const lines = Array.isArray(voice.sample_lines) ? (voice.sample_lines as unknown[]).filter((x): x is string => typeof x === "string") : [];
      if (lines.length < 2) errs.push("voice.sample_lines needs 2-3 lines");
      const appearance = typeof r.appearance === "string" ? r.appearance.trim() : "";
      if (!appearance || appearance.length > 400) errs.push("appearance missing or too long");
      for (const h of screenText(appearance, false)) errs.push(`appearance: ${h.rule}`);
      screenAll({ motivation: r.motivation as string, bio: r.bio as string, ...(r.secret !== undefined ? { secret: r.secret as string } : {}), ...Object.fromEntries(lines.map((l, i) => [`voice.sample_lines[${i}]`, l])) }, lang, errs);
      if (typeof r.motivation !== "string" || typeof r.bio !== "string") errs.push("motivation and bio are required");

      const out = rec as Npc & Companion;
      if (isComp) {
        const c = out as Companion;
        const ab = (r.abilities ?? {}) as Record<string, unknown>;
        if (!legalAbilityScores(ab)) errs.push(`abilities ${JSON.stringify(ab)} are neither the standard array nor a 27-point buy`);
        const skills = Array.isArray(r.skills) ? [...new Set((r.skills as unknown[]).filter((s): s is Skill => SKILLS.includes(s as Skill)))] : [];
        if (skills.length < 2 || skills.length > 4) errs.push("skills: pick 2-4 SRD skills");
        if (typeof r.background !== "string" || !BACKGROUNDS.includes(r.background)) errs.push(`background ${String(r.background)}`);
        const banter = (r.banter ?? {}) as Record<string, unknown>;
        screenAll(Object.fromEntries((c.banter ?? []).map((b) => [`banter.${b.trigger}`, banter[b.trigger] as string])), lang, errs);
        if (errs.length) throw new Error(`character reply rejected: ${errs.slice(0, 4).join("; ")}`);
        Object.assign(c, companionCombat(c.class, c.level, ab as unknown as AbilityScores, lang));
        c.skills = skills;
        c.background = r.background as string;
        c.banter = (c.banter ?? []).map((b) => ({ ...b, line: (banter[b.trigger] as string).trim() }));
      } else {
        const n = out as Npc;
        if (errs.length) throw new Error(`character reply rejected: ${errs.slice(0, 4).join("; ")}`);
        if (typeof r.role === "string" && r.role.trim() && !authored.role) n.role = r.role.trim();
        const att = ATTITUDES.find((a) => a === r.attitude);
        if (att) n.attitude = att;
        if (typeof r.secret === "string") n.secret = r.secret.trim();
      }
      out.age = age as number;
      out.apparent_age = Math.min(age as number, apparent as number);
      if (isComp) out.pronouns = "she/her";
      else if (typeof r.pronouns === "string" && /^[a-z]+\/[a-z]+$/.test(r.pronouns)) out.pronouns = r.pronouns;
      out.alignment = { lean: lean!, ...(tags.length ? { tags } : {}) };
      out.motivation = (r.motivation as string).trim();
      out.bio = (r.bio as string).trim();
      out.voice = { style: VOICE_STYLES.includes(voice.style as string) ? (voice.style as string) : out.voice.style, sample_lines: lines.slice(0, 3).map((l) => l.trim()) };
      out.appearance = appearance;
      return { record: out as unknown as SlotResult<K>["record"], ...(draft.extras ? { extras: draft.extras } : {}), notes: [...(draft.notes ?? []), `character: ${client.id}`] };
    },
  };
}
