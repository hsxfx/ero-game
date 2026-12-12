// Validates a compiled runtime pack against packs/schema/ (the single pack contract) and ports the
// semantic checks of runtime/scripts/pack/pack_validator.gd, so a Studio export that passes here
// also loads in Godot. Keep the semantic section in step with pack_validator.gd.
import Ajv2020 from "ajv/dist/2020.js";
import type { ErrorObject, ValidateFunction } from "ajv";
import contentPackSchema from "../../../packs/schema/content-pack.schema.json";
import artSlotsSchema from "../../../packs/schema/art-slots.schema.json";
import type { ArtManifest } from "../ir/types";
import type { RtCharacter, RtChoice, RtEffect, RtEncounter, RtNode, RtOutcome, RtReq, RtWrap, RuntimePack } from "./types";
import { RUNTIME_COLLECTIONS } from "./types";

/** art_resolver.gd TYPES; a slot of any other type makes the runtime reject art_slots.json. */
const RESOLVER_ART_TYPES = ["portrait", "bust", "full", "scene_bg", "cg", "ui", "token", "icon"] as const;

export interface RuntimeReport {
  ok: boolean;
  errors: string[];
  warnings: string[];
}

type AjvCtor = new (opts: object) => { compile: (s: object) => ValidateFunction };
const AjvClass = ((Ajv2020 as unknown as { default?: AjvCtor }).default ?? Ajv2020) as unknown as AjvCtor;
let compiled: { doc: ValidateFunction; art: ValidateFunction } | undefined;

function validators() {
  if (!compiled) {
    const ajv = new AjvClass({ allErrors: true, strict: false });
    compiled = { doc: ajv.compile(contentPackSchema as object), art: ajv.compile(artSlotsSchema as object) };
  }
  return compiled;
}

function fmt(file: string, errs: ErrorObject[] | null | undefined): string[] {
  return (errs ?? []).slice(0, 20).map((e) => `${file}${e.instancePath || "/"}: ${e.message ?? "invalid"}${e.params && "allowedValues" in e.params ? ` (${(e.params as { allowedValues: unknown[] }).allowedValues.join(", ")})` : ""}`);
}

/** Schema validation of every file exactly as written to disk. */
export function validateRuntimeFiles(files: Record<string, unknown>): string[] {
  const { doc, art } = validators();
  const errors: string[] = [];
  for (const [path, value] of Object.entries(files)) {
    if (!path.endsWith(".json")) continue;
    const v = path.endsWith("art_slots.json") ? art : doc;
    if (!v(value)) errors.push(...fmt(path, v.errors));
  }
  return errors;
}

const KINDS = ["pc", "companion", "npc", "monster"];
const NODE_TYPES = ["dialogue", "check", "moral", "combat", "intimate", "rest", "end", "shop"];
const NUMERIC_EFFECTS = ["stat", "ability", "modifier", "relationship", "heal", "damage", "xp", "gold", "alignment", "reputation"];
const SKILLS = ["acrobatics", "animal_handling", "arcana", "athletics", "deception", "history", "insight", "intimidation", "investigation", "medicine", "nature", "perception", "performance", "persuasion", "religion", "sleight_of_hand", "stealth", "survival"];
const ABILITIES = ["str", "dex", "con", "int", "wis", "cha"];
const AXES = ["good_evil", "law_chaos"];
const DIE_RE = /^\d*d(4|6|8|10|12|20|100)$/;

/** Semantic checks (cross-references and hard constraints) of pack_validator.gd, plus reachability. */
export function validateRuntimePack(p: RuntimePack, art?: ArtManifest): RuntimeReport {
  const errors: string[] = [];
  const warnings: string[] = [];
  const m = p.manifest;
  const nodeById = new Map(p.nodes.map((n) => [n.id, n]));
  if (!m.schema_version.startsWith("0.1")) errors.push(`manifest: unsupported schema_version ${m.schema_version}`);
  if (m.adult_only !== true) errors.push("manifest: adult_only must be true");
  if (m.moral_die && !DIE_RE.test(m.moral_die)) errors.push(`manifest.moral_die: invalid die ${m.moral_die}`);
  for (const k of RUNTIME_COLLECTIONS) {
    const seen = new Set<string>();
    for (const o of p[k] as { id: string }[]) {
      if (seen.has(o.id)) errors.push(`${k}: duplicate id '${o.id}'`);
      seen.add(o.id);
    }
  }
  const chars = new Map(p.characters.map((c) => [c.id, c]));
  const nodes = new Map(p.nodes.map((n) => [n.id, n]));
  const items = new Set(p.items.map((i) => i.id));
  const factions = new Set((m.factions ?? []).map((f) => f.id));
  const encounters = new Set(p.encounters.map((e) => e.id));
  const tables = new Set(Object.keys(m.moral_tables ?? {}));
  const shops = new Map((p.shops ?? []).map((sh) => [sh.id, sh]));
  for (const sh of p.shops ?? []) {
    const w = `shops.${sh.id}`;
    if (!sh.name) errors.push(`${w}: needs a name`);
    if (sh.keeper && !chars.has(sh.keeper)) errors.push(`${w}: keeper ${sh.keeper} is not a pack character`);
    const seen = new Set<string>();
    for (const st of sh.stock) {
      if (!items.has(st.item)) errors.push(`${w}: stock item ${st.item} missing`);
      if (seen.has(st.item)) errors.push(`${w}: stock lists ${st.item} twice`);
      seen.add(st.item);
    }
  }

  for (const [name, t] of Object.entries(m.moral_tables ?? {})) {
    if (!t.length) errors.push(`manifest.moral_tables.${name}: moral table must be a non-empty array of bands`);
    for (const b of t) if (b.min !== undefined && b.max !== undefined && b.min > b.max) errors.push(`manifest.moral_tables.${name}: band min > max`);
  }

  let pcs = 0;
  for (const c of p.characters) {
    const w = `characters.${c.id}`;
    if (!KINDS.includes(c.kind)) errors.push(`${w}: kind must be one of ${KINDS.join(", ")}`);
    if (c.kind !== "monster" && (c.age ?? 0) < 18) errors.push(`${w}: all characters must be adults (age >= 18)`);
    if (c.kind === "pc") {
      pcs++;
      if (!["human", "tiefling_bloodline"].includes(c.ancestry ?? "")) errors.push(`${w}: PC ancestry must be human or tiefling_bloodline`);
      if (c.appearance !== "human") errors.push(`${w}: PC appearance must be 'human'`);
    }
    if (c.kind === "companion" && c.sex === "male") errors.push(`${w}: party companions must be beautiful girls (sex female)`);
    for (const a of ABILITIES) {
      const v = c.abilities[a as keyof typeof c.abilities];
      if (v === undefined) errors.push(`${w}: missing ability ${a}`);
      else if (v < 1 || v > 30) errors.push(`${w}: ability ${a} out of range`);
    }
    if (!(c.hp > 0)) errors.push(`${w}: hp must be > 0`);
    for (const s of c.proficiencies?.skills ?? []) if (!SKILLS.includes(s)) errors.push(`${w}: unknown skill ${s}`);
    if (c.faction && !factions.has(c.faction)) errors.push(`${w}: unknown faction ${c.faction}`);
    for (const ax of Object.keys(c.values ?? {})) if (!AXES.includes(ax)) errors.push(`${w}: values axis ${ax} unknown`);
    for (const atk of c.attacks ?? []) if (!atk.damage) errors.push(`${w}: attack ${atk.id} missing damage`);
  }
  if (pcs === 0) errors.push("characters: pack needs at least one kind=pc");
  if (m.start?.pc && !chars.has(m.start.pc)) errors.push(`manifest.start.pc: unknown character ${m.start.pc}`);
  for (const cid of m.start?.party ?? []) if (chars.get(cid)?.kind !== "companion") errors.push(`manifest.start.party: ${cid} is not a companion`);
  for (const id of Object.keys(m.start?.inventory ?? {})) if (!items.has(id)) errors.push(`manifest.start.inventory: unknown item ${id}`);
  const chapter = p.chapters.find((c) => c.id === m.entry.chapter);
  if (!chapter) errors.push(`manifest.entry.chapter: unknown chapter ${m.entry.chapter}`);

  const nextOk = (nx: string | undefined, w: string) => {
    if (nx && !nodes.has(nx)) errors.push(`${w}: next ${nx} missing`);
  };
  const reqs = (list: RtReq[] | undefined, w: string) => {
    for (const r of list ?? []) {
      if (r.kind === "alignment" && !AXES.includes(r.axis)) errors.push(`${w}: unknown alignment axis ${r.axis}`);
      if (r.kind === "reputation" && !factions.has(r.faction)) errors.push(`${w}: unknown faction ${r.faction}`);
      if ((r.kind === "exclusive_open" || r.kind === "exclusive_is") && !r.group) errors.push(`${w}: ${r.kind} needs group`);
      if ((r.kind === "in_party" || r.kind === "not_in_party") && chars.get(r.companion)?.kind !== "companion") errors.push(`${w}: ${r.companion} is not a companion`);
      if (r.kind === "relationship" && !chars.has(r.npc)) errors.push(`${w}: unknown npc ${r.npc}`);
      if (r.kind === "seen" && !nodes.has(r.node)) errors.push(`${w}: seen node ${r.node} missing`);
      if (r.kind === "item" && !items.has(r.item)) errors.push(`${w}: unknown item ${r.item}`);
      if (r.kind === "any") reqs(r.of, w);
      if (r.kind === "not") reqs([r.of], w);
    }
  };
  const effects = (list: RtEffect[] | undefined, w: string) => {
    for (const e of list ?? []) {
      switch (e.kind) {
        case "item": if (!items.has(e.item)) errors.push(`${w}: unknown item ${e.item}`); break;
        case "recruit": case "dismiss": if (chars.get(e.companion)?.kind !== "companion") errors.push(`${w}: ${e.companion} is not a companion`); break;
        case "relationship": if (!chars.has(e.npc)) errors.push(`${w}: unknown npc ${e.npc}`); break;
        case "alignment": if (!AXES.includes(e.axis)) errors.push(`${w}: unknown alignment axis ${e.axis}`); break;
        case "reputation": if (!factions.has(e.faction)) errors.push(`${w}: unknown faction ${e.faction}`); break;
        case "exclusive": if (!e.group) errors.push(`${w}: exclusive effect needs group`); break;
        case "modifier": if (!e.modifier.key) errors.push(`${w}: modifier needs key`); break;
        case "if": reqs(e.requires, `${w}.if`); effects(e.then, `${w}.then`); effects(e.else, `${w}.else`); break;
      }
    }
  };
  const moralCfg = (cfg: RtNode["moral"], w: string) => {
    if (!cfg) return;
    if (cfg.axis && !AXES.includes(cfg.axis)) errors.push(`${w}: moral axis ${cfg.axis} unknown`);
    if (cfg.die && !DIE_RE.test(cfg.die)) errors.push(`${w}: moral die ${cfg.die} invalid`);
    if (typeof cfg.table === "string" && cfg.table !== "default" && !tables.has(cfg.table)) errors.push(`${w}: unknown moral table ${cfg.table}`);
  };
  const outcome = (o: RtOutcome | undefined, w: string) => {
    if (!o) return;
    effects(o.effects, w);
    nextOk(o.next, w);
    for (const [k, b] of Object.entries(o.moral_branches ?? {})) {
      if (!["heroic", "grey", "evil"].includes(k)) errors.push(`${w}: moral branch ${k} must be heroic/grey/evil`);
      outcome(b, `${w}.${k}`);
    }
  };
  const choice = (ch: RtChoice, where: string) => {
    const w = `${where}.choice.${ch.id ?? ch.text}`;
    if (ch.exclusive && !ch.id) errors.push(`${w}: exclusive choices need an id`);
    if (ch.check?.target && !chars.has(ch.check.target)) errors.push(`${w}: check target ${ch.check.target} unknown`);
    if (!ch.text) errors.push(`${w}: choice needs text`);
    reqs(ch.requires, w);
    effects(ch.effects, w);
    nextOk(ch.next, w);
    moralCfg(ch.moral, w);
    if (ch.moral_branches) outcome({ moral_branches: ch.moral_branches }, w);
    if (ch.check) {
      moralCfg(ch.check.moral, w);
      outcome(ch.on_success, `${w}.on_success`);
      outcome(ch.on_failure, `${w}.on_failure`);
    }
  };
  const numeric = (list: RtEffect[] | undefined): boolean =>
    (list ?? []).some((e) => NUMERIC_EFFECTS.includes(e.kind) || (e.kind === "if" && (numeric(e.then) || numeric(e.else))));
  const outcomeNumeric = (o: RtOutcome | undefined): boolean =>
    !!o && (numeric(o.effects) || Object.values(o.moral_branches ?? {}).some((b) => numeric(b?.effects)));
  const wrap = (w: RtWrap | undefined, where: string) => {
    if (!w) {
      errors.push(`${where}: end nodes need a wrap (recap, closed/continuing beats, handoff)`);
      return;
    }
    if (!w.recap?.trim()) errors.push(`${where}.wrap.recap is empty`);
    if (!w.handoff?.trim()) errors.push(`${where}.wrap.handoff is empty`);
    if (!(w.closed?.length) && !(w.continuing?.length)) errors.push(`${where}.wrap needs at least one closed or continuing beat`);
    for (const b of w.closed ?? []) {
      if (!b.id) errors.push(`${where}.wrap.closed: beat needs id`);
      if (!b.summary?.trim()) errors.push(`${where}.wrap.closed: beat needs summary`);
      if (!["resolved", "failed", "abandoned"].includes(b.status ?? "")) errors.push(`${where}: wrap.closed needs status (resolved | failed | abandoned)`);
    }
    for (const b of w.continuing ?? []) {
      if (!b.id) errors.push(`${where}.wrap.continuing: beat needs id`);
      if (!b.summary?.trim()) errors.push(`${where}.wrap.continuing: beat needs summary`);
    }
  };

  for (const n of p.nodes) {
    const w = `nodes.${n.id}`;
    const t = n.type ?? "dialogue";
    if (!NODE_TYPES.includes(t)) errors.push(`${w}: unknown type ${t}`);
    if (n.speaker && !chars.has(n.speaker)) warnings.push(`${w}: speaker ${n.speaker} is not a pack character`);
    effects(n.effects, w);
    nextOk(n.next, w);
    for (const ch of n.choices ?? []) choice(ch, w);
    switch (t) {
      case "check":
        moralCfg(n.check?.moral, w);
        outcome(n.on_success, `${w}.on_success`);
        outcome(n.on_failure, `${w}.on_failure`);
        break;
      case "combat":
        if (!n.encounter || !encounters.has(n.encounter)) errors.push(`${w}: encounter ${n.encounter ?? ""} missing`);
        outcome(n.on_victory, `${w}.on_victory`);
        outcome(n.on_defeat, `${w}.on_defeat`);
        break;
      case "moral":
        if (!n.moral_branches || !Object.keys(n.moral_branches).length) errors.push(`${w}: moral nodes need moral_branches`);
        moralCfg(n.moral, w);
        outcome({ moral_branches: n.moral_branches ?? {} }, w);
        break;
      case "shop":
        if (!n.shop || !shops.has(n.shop)) errors.push(`${w}: shop ${n.shop ?? ""} missing`);
        break;
      case "end":
        wrap(n.wrap, w);
        break;
      case "intimate": {
        if (n.consent !== true) errors.push(`${w}: intimate nodes must declare consent: true`);
        const parts = n.participants ?? [];
        if (parts.length < 2) errors.push(`${w}: intimate nodes need >= 2 participants`);
        for (const pid of parts) {
          if (pid === "pc") continue;
          const c = chars.get(pid);
          if (c?.kind === "pc") continue;
          if (!c) errors.push(`${w}: unknown participant ${pid}`);
          else if (c.kind === "monster" || (c.age ?? 0) < 18) errors.push(`${w}: participant ${pid} must be an adult character`);
          else if (c.sex === "male") errors.push(`${w}: participant ${pid} is a man; intimate scenes are female-only`);
        }
        if (!n.tags?.length) errors.push(`${w}: intimate nodes need play-style tags`);
        if (!n.choices?.length) errors.push(`${w}: intimate nodes need choices`);
        const roles = (n.choices ?? []).map((c) => c.role);
        if (!roles.includes("accept")) errors.push(`${w}: intimate nodes need an accept choice (role: accept)`);
        if (!(n.choices ?? []).some((c) => c.role === "refuse" && (c.effects?.length ?? 0) > 0)) errors.push(`${w}: intimate nodes need a refuse choice with consequences (role: refuse + effects)`);
        if (!roles.includes("alternate")) errors.push(`${w}: intimate nodes need a non-sexual alternate choice (role: alternate)`);
        for (const c of n.choices ?? []) {
          const cw = `${w}.choice.${c.id ?? c.text}`;
          if (!c.role) errors.push(`${cw}: intimate-node choices need a role (accept | refuse | alternate)`);
          if (c.hidden_if_locked) errors.push(`${cw}: intimate choices must stay visible (no hidden_if_locked)`);
          if (c.role === "refuse") {
            if (c.requires?.length || c.check || c.moral || c.moral_branches) errors.push(`${cw}: refuse is always available (no requires, check or moral roll)`);
            if (c.next && nodeById.get(c.next)?.type === "intimate") errors.push(`${cw}: refuse must not route into an intimate node`);
          }
        }
        const anyNumeric = numeric(n.afterglow) || (n.choices ?? []).some((ch) =>
          outcomeNumeric(ch) || outcomeNumeric(ch.on_success) || outcomeNumeric(ch.on_failure) || (ch.stamina_cost ?? 0) !== 0);
        if (!anyNumeric) errors.push(`${w}: intimate nodes must apply at least one numeric effect`);
        break;
      }
    }
    if (!["end", "combat", "check", "moral"].includes(t) && n.next === undefined && !(n.choices ?? []).length) {
      warnings.push(`${w}: dead end (no next/choices) — returns to chapter hub`);
    }
  }
  for (const e of p.encounters) {
    for (const mon of e.monsters) if (!chars.has(mon.ref)) errors.push(`encounters.${e.id}: monster ${mon.ref} missing`);
    effects(e.rewards, `encounters.${e.id}.rewards`);
    battlefield(e, `encounters.${e.id}`, chars, errors);
  }
  for (const ch of p.chapters) {
    const w = `chapters.${ch.id}`;
    if (ch.entry_node && !nodes.has(ch.entry_node)) errors.push(`${w}: entry_node ${ch.entry_node} missing`);
    if (ch.wrap_node) {
      const wn = nodes.get(ch.wrap_node);
      if (!wn) errors.push(`${w}: wrap_node ${ch.wrap_node} missing`);
      else if (wn.type !== "end") errors.push(`${w}: wrap_node ${ch.wrap_node} must be a type=end node`);
    }
    for (const h of ch.map?.hotspots ?? []) {
      if (!nodes.has(h.node)) errors.push(`${w}.hotspot.${h.id}: node ${h.node} missing`);
      reqs(h.requires, `${w}.hotspot.${h.id}`);
    }
  }

  for (const id of unreachableNodes(p)) warnings.push(`nodes.${id}: unreachable from the chapter entry or any hotspot`);
  if (art) {
    warnings.push(...artWarnings(p, art));
    for (const s of art.slots) if (!(RESOLVER_ART_TYPES as readonly string[]).includes(s.type)) errors.push(`art_slots.json: ${s.id} type ${s.type} is not loaded by the runtime (${RESOLVER_ART_TYPES.join(", ")})`);
  }
  return { ok: errors.length === 0, errors, warnings };
}

/** Nodes not reachable from any chapter entry node or hotspot. */
export function unreachableNodes(p: RuntimePack): string[] {
  const byId = new Map(p.nodes.map((n) => [n.id, n]));
  const seen = new Set<string>();
  const stack: string[] = [];
  for (const ch of p.chapters) {
    if (ch.entry_node) stack.push(ch.entry_node);
    for (const h of ch.map?.hotspots ?? []) stack.push(h.node);
  }
  const outs = (o: RtOutcome | undefined): string[] => (o ? [...(o.next ? [o.next] : []), ...Object.values(o.moral_branches ?? {}).flatMap((b) => outs(b))] : []);
  while (stack.length) {
    const id = stack.pop()!;
    if (seen.has(id)) continue;
    seen.add(id);
    const n = byId.get(id);
    if (!n) continue;
    const next = [
      ...(n.next ? [n.next] : []),
      ...(n.choices ?? []).flatMap((c) => [...(c.next ? [c.next] : []), ...outs(c.on_success), ...outs(c.on_failure), ...outs({ moral_branches: c.moral_branches ?? {} })]),
      ...outs(n.on_success), ...outs(n.on_failure), ...outs(n.on_victory), ...outs(n.on_defeat),
      ...outs({ moral_branches: n.moral_branches ?? {} }),
    ];
    stack.push(...next);
  }
  return p.nodes.map((n) => n.id).filter((id) => !seen.has(id));
}

/** pack_validator.gd art_warnings: references whose subject+type no slot declares. */
export function artWarnings(p: RuntimePack, art: ArtManifest): string[] {
  const out: string[] = [];
  const declared = new Set(art.slots.map((s) => `${s.subject}.${s.type}`));
  const ids = new Set(art.slots.map((s) => s.id));
  const refs: [string, string][] = [];
  for (const c of p.characters) if (c.kind !== "monster") for (const [t, id] of Object.entries(c.art ?? {})) refs.push([`characters.${c.id}.art.${t}`, id]);
  for (const ch of p.chapters) if (ch.map?.background) refs.push([`chapters.${ch.id}.map.background`, ch.map.background]);
  for (const n of p.nodes) for (const k of ["portrait", "background"] as const) if (n[k]) refs.push([`nodes.${n.id}.${k}`, n[k]!]);
  for (const [where, id] of refs) {
    const [subject, type] = id.split(".");
    if (!subject || !type) out.push(`${where}: '${id}' is not a slot id (<subject>.<type>[.<variant>])`);
    else if (!ids.has(id) && !declared.has(`${subject}.${type}`)) out.push(`${where}: art slot ${id} not declared in art_slots.json`);
  }
  return out;
}

const TERRAIN_KINDS = ["fire", "deep_water", "cover"];
const PHASE_EFFECTS = ["modifier", "heal", "summon", "hazard", "legendary", "cleanse"];

/** Port of pack_validator.gd `_battlefield` (Studio packs have no staged rosters or surrender rules). */
function battlefield(e: RtEncounter, where: string, chars: Map<string, RtCharacter>, errors: string[]): void {
  const tids = new Set<string>();
  for (const t of e.terrain ?? []) {
    const tw = `${where}.terrain.${t.id}`;
    if (!t.id || tids.has(t.id)) errors.push(`${tw}: terrain needs a unique id`);
    tids.add(t.id);
    if (!TERRAIN_KINDS.includes(t.kind)) errors.push(`${tw}: terrain kind must be one of ${TERRAIN_KINDS.join(", ")}`);
    if (!t.name) errors.push(`${tw}: terrain needs a name`);
    if (t.save && !ABILITIES.includes(t.save)) errors.push(`${tw}: save must be an ability`);
  }
  const b = e.boss;
  if (!b) return;
  const bw = `${where}.boss`;
  if (!e.monsters.some((m) => m.ref === b.ref)) errors.push(`${bw}: boss ref ${b.ref} is not in the roster`);
  const attacks = new Set((chars.get(b.ref)?.attacks ?? []).map((a) => a.id));
  for (const ph of b.phases ?? []) {
    const pw = `${bw}.phases.${ph.id}`;
    if (!ph.bark) errors.push(`${pw}: every phase needs a bark`);
    if ((ph.at_hp_fraction === undefined) === (ph.at_round === undefined)) errors.push(`${pw}: set exactly one of at_hp_fraction or at_round`);
    for (const fx of ph.effects ?? []) {
      const k = String(fx.kind ?? "");
      if (!PHASE_EFFECTS.includes(k)) errors.push(`${pw}: effect kind ${k} unknown`);
      else if (k === "summon" && !chars.has(String(fx.ref ?? ""))) errors.push(`${pw}: summon ref ${String(fx.ref ?? "")} missing`);
      else if (k === "hazard" && !tids.has(String(fx.hazard ?? ""))) errors.push(`${pw}: hazard ${String(fx.hazard ?? "")} is not in terrain`);
    }
  }
  for (const group of ["legendary", "lair"] as const) {
    for (const act of b[group]?.actions ?? []) {
      const aw = `${bw}.${group}.${act.id}`;
      if (!act.name) errors.push(`${aw}: action needs a name`);
      if (act.attack !== undefined) {
        if (!attacks.has(act.attack)) errors.push(`${aw}: attack ${act.attack} is not in ${b.ref}'s stat block`);
      } else if (act.save !== undefined) {
        if (!ABILITIES.includes(act.save)) errors.push(`${aw}: save must be an ability`);
      } else if (!["heal", "withdraw"].includes(act.kind ?? "") && act.hazard === undefined) {
        errors.push(`${aw}: action needs attack, save, kind (heal/withdraw) or hazard`);
      }
      if (act.hazard !== undefined && !tids.has(act.hazard)) errors.push(`${aw}: hazard ${act.hazard} is not in terrain`);
    }
  }
}
