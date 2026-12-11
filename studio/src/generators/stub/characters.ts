import { abilityMod, proficiencyBonus, SKILLS } from "../../core/srd";
import type { Ability, AbilityScores, Companion, CombatRole, Npc, Relationship, SrdClass } from "../../ir/types";
import { ids } from "../../pipeline/plan";
import type { SlotGenerator } from "../contracts";
import {
  ADULT_ANCESTRIES, CLASS_PROFILE, MOTIVATIONS, NPC_ROLES, ROLE_CLASSES, SECRETS, STANDARD_ARRAY, VOICE_LINES, VOICE_STYLES,
} from "./pools";
import { fill, nameOf, STUB_VERSION } from "./util";
import type { Rng } from "../../core/rng";

function ancestryAge(rng: Rng, ancestry: string | undefined, draftAge: number | undefined) {
  const known = ADULT_ANCESTRIES.find((a) => a.id === ancestry);
  const a = known ?? (ancestry ? { id: ancestry, age: [21, 60] as [number, number], apparent: [21, 45] as [number, number] } : rng.pick(ADULT_ANCESTRIES));
  // Never trust a draft age below 18: clamp, the validator would reject it anyway.
  const age = Math.max(18, draftAge ?? rng.int(a.age[0], a.age[1]));
  const apparent = Math.max(18, Math.min(age, rng.int(a.apparent[0], a.apparent[1])));
  return { ancestry: a.id, age, apparent_age: apparent };
}

function relationshipFor(charId: string, kind: Relationship["kind"]): Relationship {
  const id = ids.relPc(charId);
  return {
    id, a: "pc", b: charId, kind, initial: 0, min: -10, max: 20,
    thresholds: [
      { value: 5, label: { en: "Warm", zh: "亲近" }, sets_flag: `${id}_warm` },
      { value: 12, label: { en: "Intimate", zh: "亲密" }, sets_flag: `${id}_intimate` },
    ],
  };
}

export const stubNpc: SlotGenerator<"npc"> = {
  id: "stub.npc",
  version: STUB_VERSION,
  kind: "npc",
  generate(ctx, slot) {
    const { draft, beat_ids, nsfw_tags } = slot.request;
    const rng = ctx.rng;
    const { ancestry, age, apparent_age } = ancestryAge(rng, draft.ancestry, draft.age);
    const home = ctx.sheet.beats.find((b) => beat_ids.includes(b.id))?.location_ids[0];
    const style = rng.pick(VOICE_STYLES);
    const role = draft.role ?? rng.pick(NPC_ROLES);
    const record: Npc = {
      id: slot.id,
      name: draft.name,
      ancestry,
      adult: true,
      age,
      apparent_age,
      role,
      motivation: fill(rng.pick(MOTIVATIONS), { loc: home ? nameOf(ctx, home) : "border" }),
      ...(rng.chance(0.6) ? { secret: `${draft.name} ${rng.pick(SECRETS)}.` } : {}),
      voice: { style, sample_lines: rng.sample(VOICE_LINES[style] ?? [], 2) },
      ...(home ? { home_location_id: home } : {}),
      attitude: rng.pick(["indifferent", "friendly", "friendly", "unfriendly"] as const),
      art_slot_ids: [ids.art(slot.id, "portrait"), ids.art(slot.id, "bust")],
      nsfw_prefs: nsfw_tags.length ? nsfw_tags : [],
    };
    const extras = ctx.canon.planned("relationships").has(ids.relPc(slot.id))
      ? { relationships: [relationshipFor(slot.id, nsfw_tags.length ? "lust" : "affinity")] }
      : undefined;
    return { record, extras };
  },
};

function assignAbilities(rng: Rng, cls: SrdClass): AbilityScores {
  const order = CLASS_PROFILE[cls].primary;
  // Swap the two lowest priorities sometimes so candidates differ without breaking the build.
  const arr = [...STANDARD_ARRAY];
  if (rng.chance(0.5)) [arr[4], arr[5]] = [arr[5]!, arr[4]!];
  const out = {} as AbilityScores;
  order.forEach((ab, i) => { out[ab] = arr[i]!; });
  return out;
}

export const stubCompanion: SlotGenerator<"companion"> = {
  id: "stub.companion",
  version: STUB_VERSION,
  kind: "companion",
  generate(ctx, slot) {
    const { draft, recruit_beat_id, nsfw_tags } = slot.request;
    const rng = ctx.rng;
    const roles: CombatRole[] = draft.roles.length ? draft.roles : [rng.pick(["tank", "striker", "controller", "support"] as const)];
    const cls: SrdClass = draft.class ?? rng.pick(ROLE_CLASSES[roles[0]!]);
    const prof = CLASS_PROFILE[cls];
    const level = ctx.constraints.level;
    const abilities = assignAbilities(rng, cls);
    const pb = proficiencyBonus(level);
    const con = abilityMod(abilities.con);
    const hp = prof.hit_die + con + (level - 1) * (prof.hit_die / 2 + 1 + con);
    const w = prof.weapon;
    const atkMod = abilityMod(abilities[w.ability as Ability]);
    const { ancestry, age, apparent_age } = ancestryAge(rng, draft.ancestry, draft.age);
    const skills = [...new Set([...rng.sample(prof.skills, 2), ...(rng.chance(0.5) ? [rng.pick(SKILLS)] : [])])];
    const style = rng.pick(VOICE_STYLES);
    const rolesFinal = [...new Set([...roles, ...(draft.roles.length ? [] : prof.roles)])];
    const record: Companion = {
      id: slot.id,
      name: draft.name,
      ancestry,
      adult: true,
      age,
      apparent_age,
      class: cls,
      background: rng.pick(["soldier", "entertainer", "criminal", "acolyte", "outlander", "folk_hero"]),
      level,
      abilities,
      hp_max: Math.max(1, Math.round(hp)),
      ac: prof.ac + (abilityMod(abilities.dex) >= 3 && prof.ac <= 13 ? 1 : 0),
      speed: 30,
      proficiency_bonus: pb,
      saving_throws: prof.saves,
      skills,
      attacks: [{
        id: w.id, name: w.name, kind: w.kind, to_hit: pb + atkMod,
        damage: atkMod === 0 || w.kind === "spell" ? w.die : `${w.die}${atkMod > 0 ? "+" : ""}${atkMod}`,
        damage_type: w.type,
        ...(w.kind === "melee" ? { reach_ft: 5 } : {}),
        ...(w.range ? { range_ft: w.range } : {}),
      }],
      ...(prof.spells ? { spells: prof.spells.map((s) => ({ id: s.id, level: s.level, ...(s.level > 0 ? { slots_per_long_rest: level >= 2 ? 3 : 2 } : {}) })) } : {}),
      combat_role: rolesFinal,
      ai: {
        default_stance: rolesFinal.includes("tank") ? "defend" : rolesFinal.includes("striker") ? "attack" : "follow",
        target_priority: rolesFinal.includes("tank") ? ["attacking_pc", "nearest"] : rolesFinal.includes("controller") ? ["caster", "highest_threat"] : ["lowest_hp", "nearest"],
        ...(rolesFinal.includes("support") ? { heal_threshold: 0.4 } : {}),
        retreat_threshold: 0.2,
      },
      voice: { style, sample_lines: rng.sample(VOICE_LINES[style] ?? [], 2) },
      motivation: fill(rng.pick(MOTIVATIONS), { loc: "border" }),
      banter: [
        { trigger: "combat_start", line: rng.pick(["Stay behind me.", "Let's make this quick.", "Finally, something fun."]) },
        { trigger: "low_hp", line: rng.pick(["I'm hurt — cover me!", "Not like this..."]) },
        { trigger: "victory", line: rng.pick(["Drinks are on you.", "Not bad, partner."]) },
        { trigger: "nsfw_after", line: rng.pick(["We should do that again. Soon.", "You're full of surprises."]) },
      ],
      recruit: { beat_id: recruit_beat_id },
      relationship_id: ids.relPc(slot.id),
      art_slot_ids: [ids.art(slot.id, "portrait"), ids.art(slot.id, "bust"), ids.art(slot.id, "full")],
      nsfw_prefs: nsfw_tags,
    };
    return { record, extras: { relationships: [relationshipFor(slot.id, "romance")] } };
  },
};
