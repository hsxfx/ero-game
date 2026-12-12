import { adjustedXp, difficultyOf } from "../core/srd";
import { validateManifest, validateTableFile } from "./schema";
import { TABLE_NAMES, type Effect, type Goto, type MoralDie, type Pack, type Scene, type TableName } from "./types";
import { collectSites } from "./walk";
import { MORAL_ORDER, sides } from "../core/moral-die";
import { companionGenderError, isFemale, isMale } from "../core/female-only";

export type IssueLevel = "error" | "warning";

export interface Issue {
  level: IssueLevel;
  code: string;
  path: string;
  message: string;
}

export interface ValidationReport {
  ok: boolean;
  errors: Issue[];
  warnings: Issue[];
}

/** Serialize a table the way it is written to disk. */
export function tableFile(pack: Pack, table: TableName): Record<string, unknown> {
  if (table === "art_slots") {
    return { schema: "ero-game.art_slots/1", pack_id: pack.manifest.pack_id, ...(pack.art_style ? { style: pack.art_style } : {}), slots: pack.tables.art_slots };
  }
  if (table === "branches") return { table, groups: pack.branch_groups, items: pack.tables.branches };
  return { table, items: pack.tables[table] };
}

/**
 * Full pack validation: JSON Schema per file, then cross-table references and
 * gameplay invariants. Runtimes may rely on a pack with `ok: true` having every
 * reference resolvable.
 */
export function validatePack(pack: Pack): ValidationReport {
  const issues: Issue[] = [];
  const err = (code: string, path: string, message: string) => issues.push({ level: "error", code, path, message });
  const warn = (code: string, path: string, message: string) => issues.push({ level: "warning", code, path, message });

  for (const e of validateManifest(pack.manifest)) err("schema", e.path, e.message);
  for (const t of TABLE_NAMES) for (const e of validateTableFile(t, tableFile(pack, t))) err("schema", e.path, e.message);

  const ids = {} as Record<TableName, Set<string>>;
  for (const t of TABLE_NAMES) {
    ids[t] = new Set();
    for (const row of pack.tables[t] as { id: string }[]) {
      if (ids[t].has(row.id)) err("duplicate_id", `${t}[${row.id}]`, `duplicate id in ${t}`);
      ids[t].add(row.id);
    }
  }
  const t = pack.tables;
  const need = (table: TableName, id: string | undefined, path: string) => {
    if (id !== undefined && !ids[table].has(id)) err("missing_ref", path, `unknown ${table} id "${id}"`);
  };
  const needAll = (table: TableName, list: string[] | undefined, path: string) => list?.forEach((id) => {
    if (table === "art_slots") needArt(id, path);
    else need(table, id, path);
  });
  // Missing art is never fatal (runtime falls back to a placeholder), so it is a warning.
  const needArt = (ref: string | undefined, path: string) => {
    if (ref !== undefined && !resolveArtSlot(pack, ref)) warn("missing_art", path, `art slot "${ref}" not declared; runtime will use a placeholder`);
  };
  const isChar = (id: string) => ids.npcs.has(id) || ids.companions.has(id);
  const rowOf = (id: string) => t.npcs.find((n) => n.id === id) ?? t.companions.find((c) => c.id === id);
  const needTarget = (target: string, path: string) => {
    if (target !== "pc" && target !== "party" && !isChar(target)) err("missing_ref", path, `unknown target "${target}"`);
  };
  const statIds = new Set(pack.manifest.stat_defs.map((s) => s.id));
  let sitesCache: ReturnType<typeof collectSites> | undefined;
  const collectSitesOnce = () => (sitesCache ??= collectSites(pack));

  // Manifest
  need("scenes", pack.manifest.entry.scene, "manifest.entry.scene");
  need("locations", pack.manifest.entry.location, "manifest.entry.location");
  for (const s of pack.manifest.stat_defs) {
    if (!(s.min <= s.default && s.default <= s.max)) err("stat_range", `manifest.stat_defs[${s.id}]`, "default must be within [min, max]");
  }
  for (const k of Object.keys(pack.manifest.protagonist.starting_stats ?? {})) {
    if (!statIds.has(k)) err("missing_ref", `manifest.protagonist.starting_stats.${k}`, `unknown stat "${k}"`);
  }

  // Beats
  for (const b of t.beats) {
    const p = `beats[${b.id}]`;
    needAll("locations", b.location_ids, `${p}.location_ids`);
    needAll("npcs", b.npc_ids, `${p}.npc_ids`);
    needAll("companions", b.companion_ids, `${p}.companion_ids`);
    needAll("checks", b.check_ids, `${p}.check_ids`);
    needAll("encounters", b.encounter_ids, `${p}.encounter_ids`);
    needAll("nsfw_beats", b.nsfw_beat_ids, `${p}.nsfw_beat_ids`);
    needAll("scenes", b.scene_ids, `${p}.scene_ids`);
    needAll("flags", b.sets_flags, `${p}.sets_flags`);
  }
  const orders = t.beats.map((b) => b.order);
  if (new Set(orders).size !== orders.length) warn("beat_order", "beats", "beat order values are not unique");
  if (!t.beats.some((b) => b.wrap)) {
    err("chapter_wrap", "beats", "generated packs need a wrap beat (resolution with wrap: true) so the chapter does not cut off mid-thread");
  }

  // Locations
  for (const l of t.locations) {
    const p = `locations[${l.id}]`;
    need("locations", l.parent_id, `${p}.parent_id`);
    l.exits?.forEach((e, i) => need("locations", e.to, `${p}.exits[${i}].to`));
    needArt(l.bg_art_slot, `${p}.bg_art_slot`);
  }

  // Characters
  for (const n of t.npcs) {
    const p = `npcs[${n.id}]`;
    if (ids.companions.has(n.id)) err("duplicate_id", p, "id used by both an npc and a companion");
    need("locations", n.home_location_id, `${p}.home_location_id`);
    need("bestiary", n.stat_block_id, `${p}.stat_block_id`);
    needAll("art_slots", n.art_slot_ids, `${p}.art_slot_ids`);
  }
  for (const c of t.companions) {
    const p = `companions[${c.id}]`;
    const genderErr = companionGenderError(c, pack.manifest.language);
    if (genderErr) err("party_female", p, genderErr);
    need("beats", c.recruit.beat_id, `${p}.recruit.beat_id`);
    need("relationships", c.relationship_id, `${p}.relationship_id`);
    needAll("art_slots", c.art_slot_ids, `${p}.art_slot_ids`);
    c.banter?.forEach((b, i) => need("locations", b.location_id, `${p}.banter[${i}].location_id`));
    if (!c.recruit.carried && !t.scenes.some((s) => s.nodes.some((n) =>
      [...(n.effects ?? []), ...(n.choices ?? []).flatMap((ch) => ch.effects ?? [])]
        .some((e) => e.op === "companion" && e.companion === c.id && e.action === "join")))) {
      warn("unrecruitable", p, "no scene effect recruits this companion");
    }
  }
  for (const cr of t.bestiary) needAll("art_slots", cr.art_slot_ids, `bestiary[${cr.id}].art_slot_ids`);

  // Checks
  for (const c of t.checks) {
    const p = `checks[${c.id}]`;
    need("beats", c.beat_id, `${p}.beat_id`);
    if (c.opponent && !isChar(c.opponent)) err("missing_ref", `${p}.opponent`, `unknown character "${c.opponent}"`);
    c.stat_bonus?.forEach((s) => { if (!statIds.has(s)) err("missing_ref", `${p}.stat_bonus`, `unknown stat "${s}"`); });
  }

  // Encounters
  const crById = new Map(t.bestiary.map((c) => [c.id, c]));
  for (const e of t.encounters) {
    const p = `encounters[${e.id}]`;
    need("beats", e.beat_id, `${p}.beat_id`);
    need("locations", e.location_id, `${p}.location_id`);
    e.enemies.forEach((en, i) => {
      need("bestiary", en.creature_id, `${p}.enemies[${i}].creature_id`);
      need("npcs", en.npc_id, `${p}.enemies[${i}].npc_id`);
    });
    needAll("npcs", e.allies, `${p}.allies`);
    const xp = adjustedXp(e.enemies.map((en) => ({ xp: crById.get(en.creature_id)?.xp ?? 0, count: en.count })), e.party.size);
    if (xp.adjusted !== e.budget.adjusted_xp) {
      err("budget_mismatch", `${p}.budget.adjusted_xp`, `declared ${e.budget.adjusted_xp}, computed ${xp.adjusted}`);
    }
    const band = difficultyOf(xp.adjusted, e.party.size, e.party.level);
    if (band !== e.difficulty && e.budget.simulated_win === undefined) warn("difficulty_band", p, `declared ${e.difficulty} but adjusted XP ${xp.adjusted} is ${band} for party ${e.party.size}×L${e.party.level}`);
  }

  // Flags / relationships
  const flagType = new Map(t.flags.map((f) => [f.id, f.type]));
  for (const r of t.relationships) {
    const p = `relationships[${r.id}]`;
    if (r.a !== "pc" && r.a !== "party" && !isChar(r.a)) err("missing_ref", `${p}.a`, `unknown character "${r.a}"`);
    if (!isChar(r.b)) err("missing_ref", `${p}.b`, `unknown character "${r.b}"`);
    if (!(r.min <= r.initial && r.initial <= r.max)) err("rel_range", p, "initial must be within [min, max]");
    r.thresholds?.forEach((th, i) => need("flags", th.sets_flag, `${p}.thresholds[${i}].sets_flag`));
  }

  // NSFW
  for (const n of t.nsfw_beats) {
    const p = `nsfw_beats[${n.id}]`;
    need("beats", n.beat_id, `${p}.beat_id`);
    need("scenes", n.scene_id, `${p}.scene_id`);
    need("locations", n.location_id, `${p}.location_id`);
    for (const who of n.participants) {
      if (!isChar(who)) err("missing_ref", `${p}.participants`, `unknown character "${who}"`);
      // Female-only romance: a man is an error; a character whose gender can't be told is a warning.
      else if (isMale(rowOf(who), pack.manifest.language)) err("female_only", `${p}.participants`, `"${who}" is a man; intimate beats are female-only`);
      else if (!isFemale(rowOf(who), pack.manifest.language)) warn("gender_unknown", `${p}.participants`, `can't tell whether "${who}" is a woman; set pronouns "she/her"`);
    }
    need("checks", n.mechanic.check_id, `${p}.mechanic.check_id`);
    need("checks", n.alternate.check_id, `${p}.alternate.check_id`);
    n.mechanic.approaches?.forEach((a) => {
      need("checks", a.check_id, `${p}.mechanic.approaches[${a.id}].check_id`);
    });
    needAll("art_slots", n.art_slot_ids, `${p}.art_slot_ids`);
    const inScene = t.scenes.find((s) => s.id === n.scene_id)?.nodes.some((nd) => nd.nsfw_beat_id === n.id);
    if (!inScene) err("unplayable", p, `scene "${n.scene_id}" has no nsfw node for this beat`);
    if (n.module) {
      // docs/intimate-modules.md: an add-on never withholds plot, so every route sets what it carries.
      for (const o of n.module.observers) {
        if (!isChar(o)) err("missing_ref", `${p}.module.observers`, `unknown character "${o}"`);
        else if (isMale(rowOf(o), pack.manifest.language)) err("female_only", `${p}.module.observers`, `observer "${o}" is a man; only women knowingly watch an intimate scene`);
      }
      if (n.module.kinds.includes("exhibition") && !n.module.observers.length) err("module_observers", `${p}.module`, "exhibition needs at least one consenting observer");
      const routes: [string, Effect[]][] = [
        ["success", n.outcomes.success.effects], ["failure", n.outcomes.failure.effects], ["refusal", n.refusal.effects],
        ["alternate.success", n.alternate.success.effects], ["alternate.failure", n.alternate.failure.effects],
      ];
      for (const f of n.module.carries) {
        need("flags", f, `${p}.module.carries`);
        for (const [route, fx] of routes) {
          if (!fx.some((e) => e.op === "flag" && e.flag === f)) err("module_carries", `${p}.${route}`, `route must set carried flag "${f}" so skipping the add-on loses no plot`);
        }
      }
    }
  }

  // Art (contract: docs/art-slots.md)
  for (const a of t.art_slots) {
    const p = `art_slots[${a.id}]`;
    const expected = `${a.subject}.${a.type}${a.variant && a.id.split(".").length === 3 ? `.${a.variant}` : ""}`;
    if (a.id !== expected) warn("art_id", p, `slot id should be <subject>.<type>[.<variant>] (expected "${expected}")`);
    if (a.subject_table && a.subject_table !== "pc") need(a.subject_table, a.subject, `${p}.subject`);
    if (a.file) {
      const base = a.file.split("/").pop() ?? "";
      if (!new RegExp(`^${a.subject}__${a.type}(__[a-z0-9_]+)?__v\\d+\\.(png|jpg|webp)$`).test(base)) {
        warn("art_filename", `${p}.file`, `file name should be ${a.subject}__${a.type}[__variant]__v<N>.<ext>`);
      }
    }
  }

  // Morality: branches, alignment, reputation
  const statKind = new Map(pack.manifest.stat_defs.map((sd) => [sd.id, sd.kind ?? "score"]));
  if (statKind.get(pack.manifest.morality.axis_stat) !== "alignment") {
    err("morality_axis", "manifest.morality.axis_stat", `"${pack.manifest.morality.axis_stat}" must be a stat_def with kind=alignment`);
  }
  for (const f of pack.manifest.factions ?? []) {
    if (statKind.get(f.reputation_stat) !== "reputation") err("faction_stat", `manifest.factions[${f.id}]`, `"${f.reputation_stat}" must be a stat_def with kind=reputation`);
  }
  const factionIds = new Set((pack.manifest.factions ?? []).map((f) => f.id));
  for (const sd of pack.manifest.stat_defs) {
    if (sd.kind === "reputation" && (!sd.faction || !factionIds.has(sd.faction))) err("faction_stat", `manifest.stat_defs[${sd.id}]`, "reputation stat must name a declared faction");
  }
  const groupIds = new Set<string>();
  for (const g of pack.branch_groups) {
    const p = `branches.groups[${g.id}]`;
    if (groupIds.has(g.id)) err("duplicate_id", p, "duplicate branch group id");
    groupIds.add(g.id);
    need("beats", g.beat_id, `${p}.beat_id`);
    if (flagType.get(g.flag) !== "string") err("branch_flag", `${p}.flag`, `group flag "${g.flag}" must be a declared string flag`);
    const members = t.branches.filter((b) => b.group_id === g.id);
    if (members.length < 2) err("branch_group_size", p, "an exclusive group needs at least two branches");
    if (g.default_branch && !members.some((b) => b.id === g.default_branch)) err("missing_ref", `${p}.default_branch`, `"${g.default_branch}" is not in this group`);
  }
  const committed = new Set(collectSitesOnce().effects.filter((x) => x.effect.op === "branch").map((x) => (x.effect as { branch: string }).branch));
  for (const b of t.branches) {
    const p = `branches[${b.id}]`;
    if (!groupIds.has(b.group_id)) err("missing_ref", `${p}.group_id`, `unknown branch group "${b.group_id}"`);
    b.companion_reactions?.forEach((r, i) => need("companions", r.companion, `${p}.companion_reactions[${i}].companion`));
    if (!committed.has(b.id) && !pack.branch_groups.some((g) => g.default_branch === b.id)) warn("uncommittable_branch", p, "no effect commits this branch");
  }
  if (t.branches.length > 0 || pack.branch_groups.length > 0) {
    const hasMoralSplit = pack.branch_groups.some((g) => {
      const paths = new Set(t.branches.filter((b) => b.group_id === g.id).map((b) => b.path));
      return paths.has("heroic") && paths.has("evil");
    });
    if (!hasMoralSplit) warn("goal", "branches", "no decision offers both a heroic and an evil branch");
  } else {
    warn("goal", "branches", "pack has no moral branches");
  }
  for (const n of t.nsfw_beats) {
    if (n.consent !== true) err("consent", `nsfw_beats[${n.id}].consent`, "every adult beat must be consensual (consent: true)");
    if (n.framing === "dark" && !n.requires) {
      warn("ungated_dark", `nsfw_beats[${n.id}]`, "dark beat should be gated by a branch or path condition");
    }
    if (n.framing === "dark") {
      const fx = [...n.outcomes.success.effects, ...n.outcomes.failure.effects];
      const movesMorality = fx.some((e) => e.op === "stat" && (statKind.get(e.stat) === "alignment" || statKind.get(e.stat) === "reputation"));
      if (!movesMorality) err("dark_consequence", `nsfw_beats[${n.id}]`, "dark beat must move alignment or reputation");
    }
    if (n.victims_faction && !factionIds.has(n.victims_faction)) err("missing_ref", `nsfw_beats[${n.id}].victims_faction`, `unknown faction "${n.victims_faction}"`);
  }

  // Moral die
  const checkMoral = (md: MoralDie | undefined, path: string) => {
    if (!md) return;
    const w = md.weights;
    const positive = MORAL_ORDER.filter((k) => w[k] > 0).length;
    if (positive === 0) err("moral_weights", `${path}.weights`, "at least one weight must be positive");
    const n = sides(md.die ?? pack.manifest.moral_die.die);
    if (n < 4) err("moral_die_size", path, `d${n} is too small; the runtime's signed die needs d4 or larger`);
    for (const k of MORAL_ORDER) {
      if (w[k] > 0 && !md.table.some((r) => r.moral === k || r.moral === "any")) warn("moral_table", `${path}.table`, `no row handles a ${k} roll`);
    }
    md.table.forEach((r, i) => {
      if (r.moral === "grey" || r.moral === "any") return;
      const moves = r.effects?.some((e) => e.op === "stat" && (statKind.get(e.stat) === "alignment" || statKind.get(e.stat) === "reputation"));
      if (!moves) warn("moral_row_numbers", `${path}.table[${i}]`, `${r.moral} row should move alignment or reputation`);
    });
  };
  t.beats.forEach((b) => checkMoral(b.moral_die, `beats[${b.id}].moral_die`));
  t.checks.forEach((c) => checkMoral(c.moral_die, `checks[${c.id}].moral_die`));
  t.nsfw_beats.forEach((n) => checkMoral(n.moral_die, `nsfw_beats[${n.id}].moral_die`));
  const beatById = new Map(t.beats.map((b) => [b.id, b]));
  for (const sc of t.scenes) for (const n of sc.nodes) {
    checkMoral(n.moral_die, `scenes[${sc.id}].nodes[${n.id}].moral_die`);
    if (n.kind === "moral" && !n.moral_die && !beatById.get(sc.beat_id)?.moral_die) {
      err("moral_node", `scenes[${sc.id}].nodes[${n.id}]`, "moral node needs its own moral_die or one on the scene's beat");
    }
  }

  // Scenes
  const sceneById = new Map(t.scenes.map((s) => [s.id, s]));
  for (const s of t.scenes) {
    const p = `scenes[${s.id}]`;
    need("beats", s.beat_id, `${p}.beat_id`);
    need("locations", s.location_id, `${p}.location_id`);
    needArt(s.bg_art_slot, `${p}.bg_art_slot`);
    if (s.trigger?.npc_id && !isChar(s.trigger.npc_id)) err("missing_ref", `${p}.trigger.npc_id`, `unknown character "${s.trigger.npc_id}"`);
    const nodeIds = new Set<string>();
    for (const n of s.nodes) {
      if (nodeIds.has(n.id)) err("duplicate_id", `${p}.nodes[${n.id}]`, "duplicate node id");
      nodeIds.add(n.id);
    }
    if (!nodeIds.has(s.entry)) err("missing_ref", `${p}.entry`, `unknown node "${s.entry}"`);
    for (const n of s.nodes) {
      const np = `${p}.nodes[${n.id}]`;
      need("checks", n.check_id, `${np}.check_id`);
      need("encounters", n.encounter_id, `${np}.encounter_id`);
      need("nsfw_beats", n.nsfw_beat_id, `${np}.nsfw_beat_id`);
      needArt(n.portrait_slot, `${np}.portrait_slot`);
      if (n.speaker && n.speaker !== "pc" && n.speaker !== "narrator" && !isChar(n.speaker)) err("missing_ref", `${np}.speaker`, `unknown speaker "${n.speaker}"`);
      n.choices?.forEach((c) => need("checks", c.check_id, `${np}.choices[${c.id}].check_id`));
      if (n.kind === "end" && n.wrap) {
        const wrap = n.wrap;
        if (!String(wrap.recap ?? "").trim()) err("chapter_wrap", `${np}.wrap.recap`, "wrap.recap is empty");
        if (!String(wrap.handoff ?? "").trim()) err("chapter_wrap", `${np}.wrap.handoff`, "wrap.handoff is empty");
        if (!(wrap.closed?.length) && !(wrap.continuing?.length)) err("chapter_wrap", `${np}.wrap`, "wrap needs at least one closed or continuing beat");
        for (const b of wrap.closed ?? []) {
          if (!b.status) err("chapter_wrap", `${np}.wrap.closed[${b.id}]`, "wrap.closed needs status (resolved | failed | abandoned)");
        }
      }
    }
    for (const unreachable of unreachableNodes(s, pack)) warn("unreachable_node", `${p}.nodes[${unreachable}]`, "node not reachable from entry");
  }

  const resolveGoto = (g: Goto, from: string | undefined, path: string) => {
    if (g.end) return;
    const sceneId = g.scene ?? from;
    if (!sceneId) { err("bad_goto", path, "goto outside a scene must name a scene"); return; }
    const sc = sceneById.get(sceneId);
    if (!sc) { err("missing_ref", path, `unknown scene "${sceneId}"`); return; }
    if (g.node && !sc.nodes.some((n) => n.id === g.node)) err("missing_ref", path, `unknown node "${g.node}" in scene "${sceneId}"`);
  };

  const sites = collectSitesOnce();
  for (const g of sites.gotos) resolveGoto(g.goto, g.from_scene, g.path);
  for (const { effect: e, path } of sites.effects) {
    switch (e.op) {
      case "stat":
        if (!statIds.has(e.stat)) err("missing_ref", path, `unknown stat "${e.stat}"`);
        needTarget(e.target, path);
        break;
      case "modifier":
      case "advantage":
        needTarget(e.target, path);
        if (e.key.startsWith("stat:") && !statIds.has(e.key.slice(5))) err("missing_ref", path, `unknown stat "${e.key.slice(5)}"`);
        break;
      case "flag": {
        const ft = flagType.get(e.flag);
        if (!ft) err("missing_ref", path, `undeclared flag "${e.flag}"`);
        else if ((ft === "bool" && typeof e.value !== "boolean") || (ft === "int" && typeof e.value !== "number") || (ft === "string" && typeof e.value !== "string")) {
          err("flag_type", path, `flag "${e.flag}" is ${ft}`);
        } else if (e.mode === "add" && ft !== "int") err("flag_type", path, `mode=add on non-int flag "${e.flag}"`);
        break;
      }
      case "relationship": need("relationships", e.relationship, path); break;
      case "hp": needTarget(e.target, path); break;
      case "companion": need("companions", e.companion, path); break;
      case "branch": need("branches", e.branch, path); break;
    }
  }
  for (const { condition: c, path } of sites.conditions) {
    if ("flag" in c) need("flags", c.flag, path);
    else if ("stat" in c) { if (!statIds.has(c.stat)) err("missing_ref", path, `unknown stat "${c.stat}"`); }
    else if ("relationship" in c) need("relationships", c.relationship, path);
    else if ("companion_in_party" in c) need("companions", c.companion_in_party, path);
    else if ("branch" in c) need("branches", c.branch, path);
    else if ("branch_group" in c) { if (!groupIds.has(c.branch_group)) err("missing_ref", path, `unknown branch group "${c.branch_group}"`); }
  }

  // A gate on a flag nothing in this pack sets can only open through a carried (campaign) flag.
  const setFlags = new Set<string>([
    ...sites.effects.flatMap(({ effect: e }) => (e.op === "flag" ? [e.flag] : [])),
    ...t.beats.flatMap((b) => b.sets_flags ?? []),
    ...t.relationships.flatMap((r) => (r.thresholds ?? []).flatMap((th) => (th.sets_flag ? [th.sets_flag] : []))),
    ...pack.branch_groups.map((g) => g.flag),
    ...t.flags.filter((f) => f.scope === "campaign").map((f) => f.id),
  ]);
  const unset = new Map<string, string>();
  for (const { condition: c, path } of sites.conditions) if ("flag" in c && c.eq !== false && !setFlags.has(c.flag) && !unset.has(c.flag)) unset.set(c.flag, path);
  for (const [flag, path] of unset) warn("flag_never_set", path, `flag "${flag}" is never set in this pack and is not carried from a previous chapter; this gate never opens`);

  // Chapter-level goals from the plan: something to fight, someone to recruit, an adult line with numbers.
  if (t.encounters.length === 0) warn("goal", "encounters", "pack has no encounter");
  if (t.companions.length === 0) warn("goal", "companions", "pack has no recruitable companion");
  if (t.nsfw_beats.length === 0) warn("goal", "nsfw_beats", "pack has no adult beat");
  for (const s of unreachableScenes(pack)) warn("unreachable_scene", `scenes[${s}]`, "scene has no trigger and nothing jumps to it");

  const errors = issues.filter((i) => i.level === "error");
  return { ok: errors.length === 0, errors, warnings: issues.filter((i) => i.level === "warning") };
}

function targetsOf(scene: Scene): { node?: string; scene?: string }[] {
  const out: { node?: string; scene?: string }[] = [];
  const add = (g?: Goto) => { if (g && !g.end) out.push({ node: g.node, scene: g.scene }); };
  for (const n of scene.nodes) {
    add(n.next); add(n.on_success); add(n.on_failure);
    n.choices?.forEach((c) => { add(c.goto); add(c.on_success); add(c.on_failure); });
    n.cases?.forEach((c) => add(c.goto));
    n.moral_die?.table.forEach((row) => add(row.goto));
  }
  return out;
}

export function unreachableNodes(scene: Scene, pack: Pack): string[] {
  const byId = new Map(scene.nodes.map((n) => [n.id, n]));
  const seen = new Set<string>();
  const stack = [scene.entry];
  // Encounter exits and cross-scene jumps into this scene also count as entry points.
  for (const e of pack.tables.encounters) {
    for (const k of ["on_victory", "on_defeat", "on_flee"] as const) {
      const g = e[k]?.goto;
      if (g?.scene === scene.id && g.node) stack.push(g.node);
    }
  }
  for (const other of pack.tables.scenes) {
    if (other.id === scene.id) continue;
    for (const g of targetsOf(other)) if (g.scene === scene.id && g.node) stack.push(g.node);
  }
  while (stack.length) {
    const id = stack.pop() as string;
    if (seen.has(id)) continue;
    seen.add(id);
    const n = byId.get(id);
    if (!n) continue;
    const local = (g?: Goto) => { if (g && !g.end && (!g.scene || g.scene === scene.id)) stack.push(g.node ?? scene.entry); };
    local(n.next); local(n.on_success); local(n.on_failure);
    n.choices?.forEach((c) => { local(c.goto); local(c.on_success); local(c.on_failure); });
    n.cases?.forEach((c) => local(c.goto));
    n.moral_die?.table.forEach((row) => local(row.goto));
  }
  return scene.nodes.filter((n) => !seen.has(n.id)).map((n) => n.id);
}

export function unreachableScenes(pack: Pack): string[] {
  const jumped = new Set<string>([pack.manifest.entry.scene]);
  for (const s of pack.tables.scenes) for (const g of targetsOf(s)) if (g.scene) jumped.add(g.scene);
  for (const e of pack.tables.encounters) for (const k of ["on_victory", "on_defeat", "on_flee"] as const) {
    const sc = e[k]?.goto?.scene;
    if (sc) jumped.add(sc);
  }
  return pack.tables.scenes.filter((s) => !jumped.has(s.id) && (!s.trigger || s.trigger.type === "manual")).map((s) => s.id);
}

/**
 * Resolve an art slot reference with the fallback chain from docs/art-slots.md:
 * exact id → default variant (neutral / default) → same subject's `full` for bust/portrait.
 */
export function resolveArtSlot(pack: Pack, ref: string): string | undefined {
  const have = new Set(pack.tables.art_slots.map((a) => a.id));
  if (have.has(ref)) return ref;
  const [subject, type] = ref.split(".");
  for (const v of ["neutral", "default"]) if (have.has(`${subject}.${type}.${v}`)) return `${subject}.${type}.${v}`;
  if (have.has(`${subject}.${type}`)) return `${subject}.${type}`;
  if ((type === "bust" || type === "portrait") && have.has(`${subject}.full`)) return `${subject}.full`;
  return undefined;
}
