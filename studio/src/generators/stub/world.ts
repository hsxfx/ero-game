import { textOf } from "../../core/ids";
import { abilityMod, CR_XP } from "../../core/srd";
import type { ArtKind, ArtSlot, Creature, Location, PromptTemplate } from "../../ir/types";
import { ids } from "../../pipeline/plan";
import type { SlotGenerator } from "../contracts";
import { CREATURE_TEMPLATES, SPECIES_TRAITS, DUNGEON_RE, OUTDOOR_RE, TAVERN_RE, WILD_RE } from "./pools";
import { isZh, strings } from "../../i18n/strings";
import { colorFor, nameOf, STUB_VERSION, titleCase } from "./util";

export const stubLocation: SlotGenerator<"location"> = {
  id: "stub.location",
  version: STUB_VERSION,
  kind: "location",
  generate(ctx, slot) {
    const d = slot.request.draft;
    const kind: Location["kind"] = d.kind
      ?? (TAVERN_RE.test(d.name) ? "interior"
        : DUNGEON_RE.test(d.name) ? "dungeon"
        : WILD_RE.test(d.name) ? "wilderness"
        : OUTDOOR_RE.test(d.name) ? "district"
        : "exterior");
    const S = strings(ctx.constraints.language);
    const description = ctx.rng.pick(S.locationDescriptions[kind] ?? S.locationDescriptions.exterior!);
    const record: Location = {
      id: slot.id,
      name: d.name,
      description,
      kind,
      ...(d.parent_id ? { parent_id: d.parent_id } : {}),
      exits: slot.request.neighbours.map((to) => ({ to, label: S.exitTo(nameOf(ctx, to)) })),
      ambient_tags: d.tags.length ? d.tags : [kind === "interior" ? "lamplight" : "night_air", ctx.rng.pick(["music", "rain", "crowd", "quiet", "smoke"])],
      rest: kind === "interior" && TAVERN_RE.test(d.name) ? "long" : kind === "wilderness" ? "short" : "none",
      bg_art_slot: ids.art(slot.id, "scene_bg"),
    };
    return { record };
  },
};

export const stubCreature: SlotGenerator<"creature"> = {
  id: "stub.creature",
  version: STUB_VERSION,
  kind: "creature",
  generate(ctx, slot) {
    const hint = slot.request.hint;
    const S = strings(ctx.constraints.language);
    const tpl = CREATURE_TEMPLATES.find((c) => c.match.test(hint)) ?? ctx.rng.pick(CREATURE_TEMPLATES.filter((c) => c.cr !== "2"));
    const [str, dex, con, int, wis, cha] = tpl.abilities;
    const record: Creature = {
      id: slot.id,
      name: tpl.match.test(hint) ? S.creature(tpl.key, tpl.name) : isZh(ctx.constraints.language) ? hint : titleCase(hint),
      size: tpl.size,
      type: tpl.type,
      cr: tpl.cr,
      xp: CR_XP[tpl.cr],
      ac: tpl.ac,
      hp: tpl.hp,
      hp_dice: tpl.hp_dice,
      speed: tpl.speed,
      abilities: { str, dex, con, int, wis, cha },
      attacks: tpl.attacks.map((a) => ({
        id: a.id, name: S.attack(a.id, a.name), kind: a.kind, to_hit: a.to_hit, damage: a.damage, damage_type: a.type,
        ...(a.reach ? { reach_ft: a.reach } : {}), ...(a.range ? { range_ft: a.range } : {}),
      })),
      ...(tpl.multiattack ? { multiattack: tpl.multiattack } : {}),
      skills: { perception: abilityMod(wis) + (tpl.type === "beast" ? 2 : 0) },
      srd_source: tpl.srd,
      art_slot_ids: [],
    };
    return { record };
  },
};

/** Master sizes from docs/art-slots.md §1. */
const ART_SIZE: Record<ArtKind, [number, number]> = {
  portrait: [1024, 1024], bust: [864, 1152], full: [864, 1152], scene_bg: [1920, 1080], cg: [1920, 1080], icon: [256, 256],
};

const TEMPLATE: Record<ArtKind, PromptTemplate> = {
  portrait: "character_portrait", bust: "character_bust", full: "character_full", scene_bg: "scene_bg", cg: "cg", icon: "icon",
};

/**
 * Declares art slots with status "needed" and the {…} field values for the art
 * contract's prompt templates. Existing selected art is preserved at export time
 * (see mergeArtSlots), so re-running Studio never clobbers picks.
 */
export const stubArtSlot: SlotGenerator<"art_slot"> = {
  id: "stub.art_slot",
  version: STUB_VERSION,
  kind: "art_slot",
  generate(ctx, slot) {
    const { subject, subject_table, kind, variant, note } = slot.request;
    const lang = ctx.constraints.language;
    const fields: Record<string, string> = {};
    let cg: Pick<ArtSlot, "path" | "rating" | "cast" | "consent"> = {};
    const character = (ancestry: string, age: number, apparent: number | undefined) => {
      fields.age = String(Math.max(18, apparent ?? age));
      fields.species_traits = SPECIES_TRAITS[ancestry] ?? `Adult ${ancestry.replace(/_/g, " ")}`;
      fields.adult_cues = "adult body proportions, defined adult facial structure";
      fields.expression = variant ?? "neutral";
    };
    switch (subject_table) {
      case "pc": {
        const anc = ctx.constraints.protagonist.default_ancestry ?? "human";
        character(anc, 27, 27);
        fields.notes = "Protagonist. Fully human appearance regardless of bloodline.";
        break;
      }
      case "npcs": {
        const n = ctx.canon.get("npcs", subject);
        if (n) { character(n.ancestry, n.age, n.apparent_age); fields.name = textOf(n.name, lang); fields.role = n.role; if (n.appearance) fields.appearance = n.appearance; }
        break;
      }
      case "companions": {
        const c = ctx.canon.get("companions", subject);
        if (c) { character(c.ancestry, c.age, c.apparent_age); fields.name = textOf(c.name, lang); fields.role = `${c.class} (${c.combat_role.join("/")})`; if (c.appearance) fields.appearance = c.appearance; }
        break;
      }
      case "locations": {
        const l = ctx.canon.get("locations", subject);
        if (l) {
          fields.location_description = `${textOf(l.name, lang)}. ${textOf(l.description, lang)}`;
          fields["interior|exterior"] = l.kind === "interior" || l.kind === "dungeon" ? "interior" : "exterior";
          fields.time_of_day = ctx.rng.pick(["dusk", "evening", "night", "late afternoon"]);
          fields.lighting = ctx.rng.pick(["warm lantern light", "soft moonlight", "amber hearth glow"]);
        }
        break;
      }
      case "nsfw_beats": {
        const n = ctx.canon.get("nsfw_beats", subject);
        if (n) {
          fields.scene = textOf(n.title, lang);
          fields.participants = ["protagonist", ...n.participants.map((p) => nameOf(ctx, p))].join(", ");
          fields.tags = n.tags.join(", ");
          fields.adult_cues = "all participants are clearly adults";
          cg = {
            path: n.path ?? "neutral",
            rating: (n.intensity ?? 3) >= 4 ? "explicit" : "suggestive",
            cast: ["pc_default", ...n.participants],
            consent: true,
          };
        }
        break;
      }
      default:
        break;
    }
    if (note) fields.notes = fields.notes ? `${fields.notes} ${note}` : note;
    const record: ArtSlot = {
      id: slot.id,
      subject,
      type: kind,
      ...(variant ? { variant } : kind === "bust" || kind === "full" ? { variant: "default" } : {}),
      status: "needed",
      size: ART_SIZE[kind],
      prompt_template: TEMPLATE[kind],
      ...(kind === "scene_bg" ? {} : { adult_verified: false }),
      subject_table,
      prompt_fields: fields,
      placeholder_color: colorFor(subject),
      ...(kind === "cg" ? cg : {}),
    };
    return { record };
  },
};
