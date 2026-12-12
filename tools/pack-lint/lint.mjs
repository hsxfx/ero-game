#!/usr/bin/env node
// Usage: node tools/pack-lint/lint.mjs packs/chapter01-tavern [--schema path]
// Schema validation + cross-reference checks a JSON Schema cannot express.
import { readFileSync, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { validate } from './jsonschema-lite.mjs';
import { loadChain } from '../pack-common/chain.mjs';

const args = process.argv.slice(2);
const packDir = resolve(args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--schema') ?? 'packs/ch01_elven_border_tavern/studio');
const schemaFlag = args.indexOf('--schema');
const schemaPath = schemaFlag >= 0 ? resolve(args[schemaFlag + 1]) : join(import.meta.dirname, 'ero-pack.schema.json');

const errors = [];
const warnings = [];
const readJson = (rel) => {
  const p = join(packDir, rel);
  if (!existsSync(p)) {
    errors.push(`missing file ${rel}`);
    return null;
  }
  try {
    return JSON.parse(readFileSync(p, 'utf8'));
  } catch (e) {
    errors.push(`${rel}: invalid JSON (${e.message})`);
    return null;
  }
};

const schema = JSON.parse(readFileSync(schemaPath, 'utf8'));
// Class skills come from the runtime's default catalog (packs may extend it at runtime via `classes`).
const classCatalog = JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/classes.json'), 'utf8')).classes;
const classIds = new Set(classCatalog.map((c) => c.id));
const classSkillIds = new Set(classCatalog.flatMap((c) => c.skills.map((s) => s.id)));
const spellIds = new Set(JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/srd/spells.json'), 'utf8')).spells.map((s) => s.id));
const ZH = /[\u4e00-\u9fff]/;
const check = (rel, def, value) => {
  if (value == null) return;
  for (const e of validate(schema, { $ref: `#/$defs/${def}` }, value)) errors.push(`${rel} ${e}`);
};

export function loadPack() {
  const manifest = readJson('manifest.json');
  check('manifest.json', 'manifest', manifest);
  if (!manifest) return null;
  const f = manifest.files;
  const pack = {
    manifest,
    beats: readJson(f.beats),
    rules: readJson(f.rules),
    characters: f.characters.map((rel) => [rel, readJson(rel)]),
    monsters: readJson(f.monsters),
    encounters: f.encounters.map((rel) => [rel, readJson(rel)]),
    scenes: f.scenes.map((rel) => [rel, readJson(rel)]),
    artRequests: readJson(f.artRequests),
    artManifest: f.artManifest && existsSync(join(packDir, f.artManifest)) ? readJson(f.artManifest) : null,
    codex: readJson(f.codex),
    items: f.items ? readJson(f.items) : { items: [] },
    chain: loadChain(packDir, manifest),
  };
  check(f.beats, 'beatsTable', pack.beats);
  check(f.rules, 'rules', pack.rules);
  for (const [rel, c] of pack.characters) check(rel, 'character', c);
  if (pack.monsters) {
    if (!Array.isArray(pack.monsters.monsters)) errors.push(`${f.monsters}: expected { monsters: [] }`);
    else pack.monsters.monsters.forEach((m, i) => check(`${f.monsters}#${i}`, 'monster', m));
  }
  for (const [rel, e] of pack.encounters) check(rel, 'encounter', e);
  for (const [rel, s] of pack.scenes) check(rel, 'scene', s);
  check(f.artRequests, 'artRequests', pack.artRequests);
  if (f.artManifest && !pack.artManifest) warnings.push(`${f.artManifest} not present yet (art PR unmerged); resolving art ids against ${f.artRequests} only`);
  check(f.codex, 'codex', pack.codex);
  if (f.items) check(f.items, 'items', pack.items);
  return pack;
}

const checkOutcomes = (c) => [c.success, c.failure, ...Object.values(c.branches ?? {})].filter(Boolean);

function crossCheck(pack) {
  const chars = new Map([...pack.chain.characters.map((c) => c.data), ...pack.characters.filter(([, c]) => c).map(([, c]) => c)].map((c) => [c.id, c]));
  const monsters = new Set((pack.monsters?.monsters ?? []).map((m) => m.id));
  const encounters = new Map(pack.encounters.filter(([, e]) => e).map(([, e]) => [e.id, e]));
  const scenes = new Map(pack.scenes.filter(([, s]) => s).map(([, s]) => [s.id, s]));
  const codex = new Set((pack.codex?.entries ?? []).map((e) => e.id));
  const gearCatalog = JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/gear.json'), 'utf8')).items;
  const items = new Set([...(pack.items?.items ?? []).map((i) => i.id), ...gearCatalog.map((i) => i.id)]);
  const lootRefs = (where, loot) => {
    if (!loot) return;
    for (const l of loot.items ?? []) if (!items.has(l.item)) errors.push(`${where}: loot item ${l.item} unknown`);
    if (loot.tier === undefined && !(loot.items ?? []).length) errors.push(`${where}: loot needs a tier or items`);
  };
  const produced = new Set([...(pack.artManifest?.slots ?? []), ...pack.chain.art].map((s) => s.id));
  const requested = new Set((pack.artRequests?.slots ?? []).map((s) => s.id));
  for (const id of requested) if (produced.has(id)) warnings.push(`art request ${id} already produced; drop it from art-requests.json`);
  const art = new Set([...produced, ...requested]);
  const beats = pack.beats ?? {};
  const locations = new Set((beats.locations ?? []).map((l) => l.id));
  const flagsDeclared = new Set([...pack.chain.flags, ...(beats.flags ?? [])].map((f) => f.id));
  const ENDING = pack.manifest.chapter.endingFlag;
  for (const h of pack.manifest.chapter.map.hotspots) for (const c of h.requires ?? []) if ('flag' in c && !flagsDeclared.has(c.flag)) errors.push(`map hotspot ${h.id}: undeclared flag ${c.flag}`);
  const nsfwBeats = new Map((beats.nsfw_beats ?? []).map((b) => [b.id, b]));
  const checksInScenes = new Map();
  const nsfwNodes = new Map();
  const flagsUsed = new Set();
  const reachable = new Set();

  for (const c of chars.values()) if (c.age < 18) errors.push(`character ${c.id}: must be an adult`);
  const pcs = [...chars.values()].filter((c) => c.kind === 'pc');
  if (pcs.length !== 1) errors.push(`expected exactly one pc template, found ${pcs.length}`);
  for (const pc of pcs) {
    if (!pc.appearance.humanLooking) errors.push(`pc ${pc.id}: appearance.humanLooking must be true`);
    if (!/^(human|tiefling_bloodline)$/.test(pc.ancestry)) errors.push(`pc ${pc.id}: ancestry must be human or tiefling_bloodline`);
    if (pc.bloodline && pc.bloodline.appearance !== 'human') errors.push(`pc ${pc.id}: bloodline appearance must stay human`);
  }
  for (const c of chars.values()) {
    for (const slot of c.artSlots ?? []) if (!art.has(slot)) errors.push(`character ${c.id}: unknown art slot ${slot}`);
    for (const sid of c.class?.learned ?? []) if (!classSkillIds.has(sid)) errors.push(`character ${c.id}: unknown class skill ${sid}`);
    for (const [flag, t] of Object.entries(c.class?.trackFlags ?? {})) if (!['good', 'neutral', 'evil'].includes(t)) errors.push(`character ${c.id}: trackFlags.${flag} must be good, neutral or evil`);
  }

  const resolveGoto = (sceneId, target) => {
    const [s, n] = target.includes(':') ? target.split(':') : [sceneId, target];
    const scene = scenes.get(s);
    if (!scene) return `unknown scene "${s}"`;
    if (!scene.nodes.some((node) => node.id === n)) return `unknown node "${s}:${n}"`;
    return null;
  };

  const effectRefs = (where, effects = []) => {
    for (const e of effects) {
      if ((e.op === 'recruit' || e.op === 'dismiss') && chars.get(e.companion)?.kind !== 'companion') errors.push(`${where}: recruit of non-companion ${e.companion}`);
      if (e.op === 'dismiss' && chars.get(e.companion)?.devotionFloor) errors.push(`${where}: ${e.companion} is a devoted retainer and never leaves the party`);
      if (e.op === 'relationship' && !chars.has(e.npc)) errors.push(`${where}: relationship with unknown ${e.npc}`);
      if (e.op === 'codex' && !codex.has(e.entry)) errors.push(`${where}: unknown codex entry ${e.entry}`);
      if (e.op === 'flag') flagsUsed.add(e.id);
      if (e.op === 'item' && !items.has(e.id)) errors.push(`${where}: unknown item ${e.id}`);
      if (e.op === 'learnSkill' && !classSkillIds.has(e.skill)) errors.push(`${where}: unknown class skill ${e.skill}`);
      if (e.op === 'reward') {
        for (const id of Object.keys(e.items ?? {})) if (!items.has(id)) errors.push(`${where}: reward item ${id} unknown`);
        if (e.tier === 'major') majorRewards.push(where);
        lootRefs(where, e.loot);
      }
    }
  };
  const condRefs = (where, conds = []) => {
    for (const c of conds) {
      if ('flag' in c) flagsUsed.add(c.flag);
      if ('companion' in c && chars.get(c.companion)?.kind !== 'companion') errors.push(`${where}: unknown companion ${c.companion}`);
      if ('relationship' in c && !chars.has(c.relationship)) errors.push(`${where}: unknown relationship ${c.relationship}`);
      const floor = chars.get(c.relationship)?.devotionFloor;
      if (floor && c.lte !== undefined && c.lte < floor) errors.push(`${where}: ${c.relationship} never drops below ${floor} (devoted retainer); gate on a story flag instead of low affinity`);
      if ('class' in c && !classIds.has(c.class)) errors.push(`${where}: unknown class ${c.class}`);
      if ('learnedSkill' in c && !classSkillIds.has(c.learnedSkill)) errors.push(`${where}: unknown class skill ${c.learnedSkill}`);
    }
  };
  const majorRewards = [];
  const shops = new Map((pack.items?.shops ?? []).map((s) => [s.id, s]));
  const factionIds = new Set(pack.manifest.chapter.factions.map((f) => f.id));
  for (const s of shops.values()) {
    const where = `shop ${s.id}`;
    if (s.keeper && !chars.has(s.keeper)) errors.push(`${where}: keeper ${s.keeper} is not a character`);
    if (s.faction && !['town', 'underworld'].includes(s.faction) && !factionIds.has(s.faction)) errors.push(`${where}: unknown faction ${s.faction}`);
    const seen = new Set();
    for (const st of s.stock) {
      if (!items.has(st.item)) errors.push(`${where}: stock item ${st.item} unknown`);
      if (seen.has(st.item)) errors.push(`${where}: stock lists ${st.item} twice`);
      seen.add(st.item);
      condRefs(where, st.requires);
    }
  }
  for (const i of pack.items?.items ?? []) {
    condRefs(`item ${i.id}`, i.requires);
    condRefs(`item ${i.id}`, i.equipRequires);
    effectRefs(`item ${i.id}`, i.onEquip);
    if (i.mods && !i.slot) errors.push(`item ${i.id}: mods only apply to equipment (needs slot)`);
    if (i.twoHanded && i.slot !== 'weapon') errors.push(`item ${i.id}: only weapons can be twoHanded`);
  }
  for (const e of encounters.values()) lootRefs(`encounter ${e.id}`, e.rewards?.loot);
  const numeric = (effects = []) => effects.some((e) => e.op === 'stat' || e.op === 'modifier');
  const runtimeNumeric = (effects = []) => effects.some((e) => ['stat', 'modifier', 'relationship'].includes(e.op));
  const ROLES = ['accept', 'refuse', 'alternate'];
  const proposals = new Set();
  const refusals = [];

  // Graph walk for reachability and per-node checks.
  const edges = new Map();
  for (const scene of scenes.values()) {
    if (!locations.has(scene.location)) errors.push(`scene ${scene.id}: location ${scene.location} not in beats.locations`);
    if (scene.art && !art.has(scene.art)) errors.push(`scene ${scene.id}: unknown art slot ${scene.art}`);
    const ids = new Set();
    for (const node of scene.nodes) {
      const key = `${scene.id}:${node.id}`;
      const where = `scene ${key}`;
      if (ids.has(node.id)) errors.push(`${where}: duplicate node id`);
      ids.add(node.id);
      const outs = [];
      const addGoto = (target, ctx) => {
        const problem = resolveGoto(scene.id, target);
        if (problem) errors.push(`${where} ${ctx}: ${problem}`);
        else outs.push(target.includes(':') ? target : `${scene.id}:${target}`);
      };
      effectRefs(where, node.onEnter);
      const lines = node.lines ?? [];
      if (lines.length && (lines[0].requires?.length || lines.at(-1).requires?.length)) errors.push(`${where}: first and last lines must be unconditional (runtime export routes conditional lines between them)`);
      for (const line of lines) {
        condRefs(where, line.requires);
        effectRefs(where, line.onShow);
        if (line.onShow?.length && !line.requires?.length) errors.push(`${where}: onShow only belongs on a conditional line`);
        if (line.portrait && !art.has(line.portrait)) errors.push(`${where}: unknown portrait ${line.portrait}`);
      }
      if (node.art && !art.has(node.art)) errors.push(`${where}: unknown art ${node.art}`);
      if (node.shop && !shops.has(node.shop)) errors.push(`${where}: unknown shop ${node.shop}`);
      if (node.shop && (node.encounter || node.nsfw || node.end)) errors.push(`${where}: a shop node cannot also be an encounter, nsfw or end node`);
      if (node.next) addGoto(node.next, 'next');
      (node.choices ?? []).forEach((ch, i) => {
        const ctx = `choice[${i}]`;
        condRefs(where, ch.requires);
        effectRefs(where, ch.effects);
        if (!ch.goto && !ch.check) errors.push(`${where} ${ctx}: needs goto or check`);
        if (ch.goto) addGoto(ch.goto, ctx);
        if (ch.check) {
          const c = ch.check;
          const kinds = ['skill', 'ability', 'save'].filter((k) => c[k]);
          if (c.moralOnly) {
            if (kinds.length || c.dc !== undefined) errors.push(`${where} ${ctx}: moralOnly check must not have skill/ability/save/dc`);
            if (!c.moralDie) errors.push(`${where} ${ctx}: moralOnly check needs moralDie`);
          } else {
            if (kinds.length !== 1) errors.push(`${where} ${ctx}: check needs exactly one of skill/ability/save`);
            if (c.dc === undefined) errors.push(`${where} ${ctx}: check needs dc`);
          }
          const plain = c.success && c.failure;
          const moral = c.moralDie && c.branches;
          if (!!plain === !!moral) errors.push(`${where} ${ctx}: check ${c.id} needs either success+failure or moralDie+branches`);
          if (c.moralDie && !c.branches) errors.push(`${where} ${ctx}: moralDie without branches`);
          if (checksInScenes.has(c.id)) errors.push(`${where}: duplicate check id ${c.id}`);
          checksInScenes.set(c.id, { ...c, scene: scene.id });
          const outcomes = moral ? Object.entries(c.branches) : [['success', c.success], ['failure', c.failure]].filter(([, o]) => o);
          for (const [label, o] of outcomes) {
            addGoto(o.goto, `${ctx} check ${c.id}.${label}`);
            effectRefs(where, o.effects);
            if (moral && !numeric(o.effects)) errors.push(`${where}: moral branch ${c.id}.${label} has no numeric consequence`);
          }
        }
      });
      if (node.encounter) {
        if (!encounters.has(node.encounter.id)) errors.push(`${where}: unknown encounter ${node.encounter.id}`);
        addGoto(node.encounter.victory.goto, 'victory');
        addGoto(node.encounter.defeat.goto, 'defeat');
        const enc = encounters.get(node.encounter.id);
        for (const sur of [enc?.surrender, ...(enc?.variants ?? []).map((v) => v.surrender)].filter(Boolean)) addGoto(sur.goto, 'surrender');
        effectRefs(where, node.encounter.victory.effects);
        effectRefs(where, node.encounter.defeat.effects);
      }
      if (node.nsfw) {
        if (!nsfwBeats.has(node.nsfw.beat)) errors.push(`${where}: nsfw beat ${node.nsfw.beat} not in beats table`);
        const choices = node.choices ?? [];
        const proposal = choices.length >= 2;
        const list = nsfwNodes.get(node.nsfw.beat) ?? [];
        list.push({ key, proposal, numeric: choices.some((ch) => runtimeNumeric(ch.effects) || [ch.check?.success, ch.check?.failure, ...Object.values(ch.check?.branches ?? {})].some((o) => runtimeNumeric(o?.effects))) });
        nsfwNodes.set(node.nsfw.beat, list);
        if (proposal) {
          proposals.add(key);
          const roles = new Set();
          choices.forEach((ch, i) => {
            const ctx = `${where} choice[${i}]`;
            if (!ROLES.includes(ch.role)) return errors.push(`${ctx}: proposal choices need role accept/refuse/alternate`);
            roles.add(ch.role);
            if (ch.role !== 'refuse') return;
            if (!ch.effects?.length) errors.push(`${ctx}: refuse needs a consequence (relationship, flag or reputation effect)`);
            if (ch.requires?.length) errors.push(`${ctx}: refuse must always be available (no requires)`);
            if (ch.check) errors.push(`${ctx}: refuse must not depend on a roll`);
            if (ch.effects?.some((e) => e.op === 'stat' && e.target === 'stamina' && e.delta < 0)) errors.push(`${ctx}: refuse must not cost stamina`);
            if (ch.goto) refusals.push({ ctx, start: ch.goto.includes(':') ? ch.goto : `${scene.id}:${ch.goto}` });
          });
          for (const r of ROLES) if (!roles.has(r)) errors.push(`${where}: proposal node needs a ${r} choice`);
        } else if (choices.some((ch) => ch.role)) {
          errors.push(`${where}: role is only meaningful on proposal nodes (2+ choices)`);
        }
      }
      if (!node.end && outs.length === 0) errors.push(`${where}: dead end (no next/choices/encounter/end)`);
      edges.set(key, outs);
    }
  }

  if (!majorRewards.length) warnings.push('no reward with tier "major": the quality lock wants at least one hard, high-payout (gold + xp) node per chapter');

  const entry = `${pack.manifest.entry.scene}:${pack.manifest.entry.node}`;
  if (!edges.has(entry)) errors.push(`manifest entry ${entry} not found`);
  const stack = [entry];
  while (stack.length) {
    const k = stack.pop();
    if (reachable.has(k) || !edges.has(k)) continue;
    reachable.add(k);
    stack.push(...edges.get(k));
  }
  for (const k of edges.keys()) if (!reachable.has(k)) warnings.push(`unreachable node ${k}`);
  // Runtime rule: a refusal never routes into an intimate node, even through forced single-path nodes.
  for (const { ctx, start } of refusals) {
    const seen = new Set();
    for (let cur = start; cur && !seen.has(cur); ) {
      seen.add(cur);
      if (proposals.has(cur)) {
        errors.push(`${ctx}: refusal leads into proposal node ${cur}`);
        break;
      }
      const outs = edges.get(cur) ?? [];
      cur = outs.length === 1 ? outs[0] : null;
    }
  }
  const endings = [...reachable].filter((k) => {
    const [s, n] = k.split(':');
    return scenes.get(s).nodes.find((x) => x.id === n).end === 'chapter_complete';
  });
  if (endings.length === 0) errors.push('no reachable chapter_complete ending');

  const wrapBeat = (b, where, needStatus) => {
    if (!b || typeof b !== 'object') {
      errors.push(`${where}: beat must be an object`);
      return;
    }
    if (!b.id) errors.push(`${where}: beat needs id`);
    if (!String(b.summary ?? '').trim()) errors.push(`${where}: beat needs summary`);
    if (needStatus && !['resolved', 'failed', 'abandoned'].includes(b.status)) {
      errors.push(`${where}: wrap.closed needs status (resolved | failed | abandoned)`);
    }
  };
  for (const k of endings) {
    const [s, nid] = k.split(':');
    const n = scenes.get(s)?.nodes.find((x) => x.id === nid);
    const where = `scene ${k}`;
    const w = n?.wrap;
    if (!w) {
      errors.push(`${where}: chapter_complete needs a wrap (recap, closed/continuing beats, handoff)`);
      continue;
    }
    if (!String(w.recap ?? '').trim()) errors.push(`${where}.wrap.recap is empty`);
    if (!String(w.handoff ?? '').trim()) errors.push(`${where}.wrap.handoff is empty`);
    if (!(w.closed ?? []).length && !(w.continuing ?? []).length) {
      errors.push(`${where}.wrap needs at least one closed or continuing beat`);
    }
    for (const b of w.closed ?? []) wrapBeat(b, `${where}.wrap.closed`, true);
    for (const b of w.continuing ?? []) wrapBeat(b, `${where}.wrap.continuing`, false);
  }

  // Locked rule: only PC death ends the game. Endings are chapter_complete (story continues) or death,
  // and a lost fight must reach a real choice (soft failure) before any ending.
  const nodeAt = (k) => {
    const [s, n] = k.split(':');
    return scenes.get(s)?.nodes.find((x) => x.id === n);
  };
  for (const scene of scenes.values()) {
    for (const node of scene.nodes) {
      const where = `scene ${scene.id}:${node.id}`;
      if (node.end && !['chapter_complete', 'death'].includes(node.end)) errors.push(`${where}: end "${node.end}" is not allowed (only chapter_complete or death)`);
      if (!node.encounter) continue;
      const seen = new Set();
      for (let cur = edges.get(`${scene.id}:${node.id}`)?.find((k) => k === (node.encounter.defeat.goto.includes(':') ? node.encounter.defeat.goto : `${scene.id}:${node.encounter.defeat.goto}`)); cur && !seen.has(cur); ) {
        seen.add(cur);
        const n = nodeAt(cur);
        if (n?.end) {
          errors.push(`${where}: defeat runs straight into ending ${cur}; author a soft-failure choice first`);
          break;
        }
        const outs = edges.get(cur) ?? [];
        if (outs.length !== 1) break;
        cur = outs[0];
      }
    }
  }

  // Beats table <-> pack consistency.
  for (const b of beats.beats ?? []) if (!scenes.has(b.scene)) errors.push(`beat ${b.id}: unknown scene ${b.scene}`);
  for (const b of beats.beats ?? []) {
    if (b.kind !== 'branch') continue;
    if (!b.moral_die) {
      errors.push(`branch beat ${b.id}: must declare moral_die`);
      continue;
    }
    const impl = checksInScenes.get(b.moral_die.check);
    if (!impl || !impl.moralDie) errors.push(`branch beat ${b.id}: moral_die.check ${b.moral_die.check} is not a moralDie check in the pack`);
    else if (impl.scene !== b.scene) errors.push(`branch beat ${b.id}: moral_die.check lives in ${impl.scene}, beat scene is ${b.scene}`);
    else if (impl.moralDie.weight !== b.moral_die.weight || impl.moralDie.lean !== b.moral_die.lean) errors.push(`branch beat ${b.id}: moral_die weight/lean differ from pack`);
  }
  if ((beats.beats ?? []).filter((b) => b.kind === 'branch' && b.required).length < 2) errors.push('need at least two required branch (moral_die pivot) beats');
  for (const kind of pack.manifest.chapter.requiredBeatKinds ?? ['debut', 'hook', 'recruit', 'tutorial', 'nsfw', 'branch']) {
    if (!(beats.beats ?? []).some((b) => b.kind === kind && b.required)) errors.push(`beats table lacks a required "${kind}" beat`);
  }
  for (const id of [...(beats.npcs ?? []), ...(beats.companions ?? [])]) if (!chars.has(id)) errors.push(`beats table: unknown character ${id}`);
  for (const id of beats.companions ?? []) if (chars.get(id)?.kind !== 'companion') errors.push(`beats table: ${id} is not a companion`);
  for (const r of beats.relationships ?? []) if (!chars.has(r.npc)) errors.push(`relationship: unknown ${r.npc}`);
  for (const id of beats.art_slots ?? []) if (!art.has(id)) errors.push(`beats art_slots: unknown ${id}`);
  for (const l of beats.locations ?? []) if (l.art && !art.has(l.art)) errors.push(`location ${l.id}: unknown art ${l.art}`);
  for (const c of beats.checks ?? []) {
    const impl = checksInScenes.get(c.id);
    if (!impl) {
      errors.push(`beats check ${c.id}: not implemented in any scene`);
      continue;
    }
    if (impl.scene !== c.scene) errors.push(`beats check ${c.id}: table says scene ${c.scene}, pack has ${impl.scene}`);
    if ((impl.dc ?? null) !== (c.dc ?? null)) errors.push(`beats check ${c.id}: table DC ${c.dc} != pack DC ${impl.dc}`);
    for (const k of ['skill', 'ability', 'save']) if ((c[k] ?? null) !== (impl[k] ?? null)) errors.push(`beats check ${c.id}: ${k} mismatch`);
    if (!!c.moral_die !== !!impl.moralDie) errors.push(`beats check ${c.id}: moral_die declared in only one of table/pack`);
    else if (c.moral_die && (c.moral_die.weight !== impl.moralDie.weight || c.moral_die.lean !== impl.moralDie.lean)) errors.push(`beats check ${c.id}: moral_die weight/lean mismatch`);
  }
  for (const id of checksInScenes.keys()) {
    if (!(beats.checks ?? []).some((c) => c.id === id)) warnings.push(`check ${id} in scenes but not in beats table`);
  }
  for (const e of beats.encounters ?? []) {
    const impl = encounters.get(e.id);
    if (!impl) errors.push(`beats encounter ${e.id}: no encounter file`);
    else if (impl.budget.target !== e.target) errors.push(`beats encounter ${e.id}: target mismatch`);
  }
  for (const enc of encounters.values()) {
    for (const en of enc.enemies) if (!monsters.has(en.monster)) errors.push(`encounter ${enc.id}: unknown monster ${en.monster}`);
    for (const step of enc.tutorialSteps ?? []) if (step.codex && !codex.has(step.codex)) errors.push(`encounter ${enc.id}: unknown codex ${step.codex}`);
    battlefieldCheck(`encounter ${enc.id}`, enc.boss, enc.terrain, enc.enemies, enc.surrender);
    for (const v of enc.variants ?? []) if (v.boss || v.terrain) battlefieldCheck(`encounter ${enc.id} variant ${v.id}`, v.boss ?? enc.boss, v.terrain ?? enc.terrain, v.enemies ?? enc.enemies, v.surrender ?? enc.surrender);
  }
  for (const m of pack.monsters?.monsters ?? []) {
    for (const sp of m.spells ?? []) if (!spellIds.has(sp)) errors.push(`monster ${m.id}: unknown spell ${sp} (see runtime/data/srd/spells.json)`);
    if (m.spells?.length && !m.spellcastingAbility) errors.push(`monster ${m.id}: spells need spellcastingAbility`);
  }
  function battlefieldCheck(where, boss, terrain = [], enemies = [], surrender) {
    const hazards = new Set();
    for (const t of terrain ?? []) {
      if (!t.kind) continue;
      hazards.add(t.id);
      if (!t.name || !ZH.test(t.name)) errors.push(`${where}: terrain ${t.id} needs a zh-CN name`);
      if (t.kind === 'fire' && (!t.damage || t.dc == null)) errors.push(`${where}: fire ${t.id} needs damage and dc`);
      if (t.kind === 'deep_water' && t.dc == null) errors.push(`${where}: deep_water ${t.id} needs a dc`);
    }
    if (!boss) return;
    const mon = (pack.monsters?.monsters ?? []).find((m) => m.id === boss.monster);
    if (!mon) errors.push(`${where}: boss monster ${boss.monster} unknown`);
    if (!enemies.some((e) => e.monster === boss.monster)) errors.push(`${where}: boss ${boss.monster} is not in the roster`);
    if (boss.introBark && !ZH.test(boss.introBark)) errors.push(`${where}: introBark must be zh-CN`);
    const floor = surrender?.monster === boss.monster ? surrender.hpFraction : 0;
    for (const ph of boss.phases ?? []) {
      const pw = `${where} phase ${ph.id}`;
      if (!ph.bark || !ZH.test(ph.bark)) errors.push(`${pw}: needs a zh-CN bark`);
      if (('atHpFraction' in ph) === ('atRound' in ph)) errors.push(`${pw}: set exactly one of atHpFraction or atRound`);
      if ('atHpFraction' in ph && (ph.atHpFraction <= floor || ph.atHpFraction >= 1)) errors.push(`${pw}: atHpFraction must be below 1 and above the surrender hpFraction ${floor}`);
      for (const fx of ph.effects ?? []) {
        if (fx.kind === 'summon' && !monsters.has(fx.monster)) errors.push(`${pw}: summon monster ${fx.monster} unknown`);
        if (fx.kind === 'hazard' && !hazards.has(fx.hazard)) errors.push(`${pw}: hazard ${fx.hazard} is not a terrain feature with a kind`);
        if (fx.kind === 'modifier' && !fx.key) errors.push(`${pw}: modifier needs a key`);
      }
    }
    for (const group of ['legendary', 'lair']) {
      for (const act of boss[group]?.actions ?? []) {
        const aw = `${where} ${group} ${act.id}`;
        if (!ZH.test(act.name)) errors.push(`${aw}: name must be zh-CN`);
        if (act.attack && mon && !mon.attacks.some((x) => x.name === act.attack)) errors.push(`${aw}: attack "${act.attack}" is not in ${mon.id}'s attacks`);
        if (!act.attack && !act.save && !act.kind && !act.hazard) errors.push(`${aw}: needs attack, save, kind or hazard`);
        if (act.hazard && !hazards.has(act.hazard)) errors.push(`${aw}: hazard ${act.hazard} is not a terrain feature with a kind`);
      }
    }
  }
  // Romance and erotic content is female-only: every partner is a woman, and so is anyone who knowingly watches.
  const isFemale = (c) => (c?.appearance?.tags ?? []).includes('female') && !(c.appearance.tags ?? []).includes('male');
  for (const c of chars.values()) {
    if (c.kind === 'companion' && !isFemale(c)) errors.push(`character ${c.id}: party companions must be beautiful girls (appearance.tags "female", not "male")`);
    if ((c.tags ?? []).some((t) => t === 'romanceable' || t === 'nsfw_partner') && !isFemale(c)) errors.push(`character ${c.id}: romanceable / nsfw_partner must be a woman (appearance.tags "female")`);
  }
  for (const [id, b] of nsfwBeats) {
    if (!scenes.has(b.scene)) errors.push(`nsfw beat ${id}: unknown scene ${b.scene}`);
    for (const p of b.partners) if (!chars.has(p)) errors.push(`nsfw beat ${id}: unknown partner ${p}`);
    for (const p of b.partners) if (chars.has(p) && !isFemale(chars.get(p))) errors.push(`nsfw beat ${id}: partner ${p} must be a woman (appearance.tags "female")`);
    for (const o of b.module?.observers ?? []) if (chars.has(o) && !isFemale(chars.get(o))) errors.push(`nsfw beat ${id}: observer ${o} must be a woman (appearance.tags "female")`);
    if ((b.tags ?? []).includes('male_partner')) errors.push(`nsfw beat ${id}: male_partner content is not allowed`);
    const nodes = nsfwNodes.get(id) ?? [];
    if (nodes.length === 0) errors.push(`nsfw beat ${id}: no scene node tagged with it`);
    for (const n of nodes) if (n.proposal && !n.numeric) errors.push(`nsfw node ${n.key}: proposal nodes need a numeric effect on a choice or its outcomes (runtime rule)`);
    if (!nodes.some((n) => reachable.has(n.key))) warnings.push(`nsfw beat ${id}: unreachable`);
  }
  const tagSet = new Set([...nsfwBeats.values()].flatMap((b) => b.tags));
  if (nsfwBeats.size >= 3 && tagSet.size < nsfwBeats.size) warnings.push(`nsfw variety low: ${tagSet.size} distinct tags for ${nsfwBeats.size} beats`);
  for (const f of flagsUsed) if (!flagsDeclared.has(f)) errors.push(`flag ${f} used but not declared in beats.flags`);
  checkNyxFateRegroup(scenes, pack.manifest.continues?.flags ?? []);

  // Branching: both paths must exist, be committed somewhere, and reach an ending.
  const pathIds = new Set((beats.paths ?? []).map((p) => p.id));
  for (const p of ['hero', 'villain']) if (!pathIds.has(p)) errors.push(`beats.paths lacks "${p}"`);
  const commits = new Set();
  const endingsByPath = new Set();
  for (const scene of scenes.values()) {
    for (const node of scene.nodes) {
      const all = [...(node.onEnter ?? []), ...(node.choices ?? []).flatMap((c) => [...(c.effects ?? []), ...(c.check ? checkOutcomes(c.check).flatMap((o) => o.effects ?? []) : [])])];
      for (const e of all) if (e.op === 'flag' && e.id === 'path') commits.add(e.value);
      if (node.end === 'chapter_complete' && reachable.has(`${scene.id}:${node.id}`)) {
        const p = (node.onEnter ?? []).find((e) => e.op === 'flag' && e.id === ENDING);
        if (p) endingsByPath.add(String(p.value).split('_')[0]);
      }
    }
  }
  for (const p of ['hero', 'villain']) {
    if (!commits.has(p)) errors.push(`no effect commits path="${p}"`);
    if (!endingsByPath.has(p)) errors.push(`no reachable chapter_complete ending tagged ${ENDING}=${p}_*`);
  }
  const DARK_TAGS = new Set(['demonic', 'predatory', 'surrender', 'overwhelm', 'humiliation', 'corruption']);
  const choiceAt = (ref) => {
    const [k, cid] = ref.split('#');
    const node = nodeAt(k);
    return node && { node, key: k, choice: (node.choices ?? []).find((c) => c.id === cid) };
  };
  for (const [id, b] of nsfwBeats) {
    const o = b.options ?? {};
    if (!o.ask?.length && !(o.accept?.length && o.refuse?.length)) errors.push(`nsfw beat ${id}: options need a player ask, or accept + refuse when the NPC asks first`);
    if (!o.refuse?.length) errors.push(`nsfw beat ${id}: options need a refuse path`);
    for (const [kind, refs] of Object.entries(o)) {
      for (const ref of refs) {
        const hit = choiceAt(ref);
        if (!hit?.choice) {
          errors.push(`nsfw beat ${id}: ${kind} ${ref} does not resolve`);
          continue;
        }
        if (kind !== 'ask') continue;
        const c = hit.choice.check;
        if (c) {
          const targets = new Set(checkOutcomes(c).map((x) => x.goto));
          if (targets.size < 2) errors.push(`nsfw beat ${id}: ask ${ref} must let the NPC say no (outcomes lead to one node)`);
        } else if (nodeAt(hit.choice.goto.includes(':') ? hit.choice.goto : `${hit.key.split(':')[0]}:${hit.choice.goto}`)?.nsfw && (nodeAt(hit.choice.goto.includes(':') ? hit.choice.goto : `${hit.key.split(':')[0]}:${hit.choice.goto}`).choices?.length ?? 0) < 2) {
          errors.push(`nsfw beat ${id}: ask ${ref} jumps straight into a scene; route it through a check or an NPC answer`);
        }
      }
    }
    if (b.path === 'any' && b.tags.some((t) => DARK_TAGS.has(t)) && !b.gate) errors.push(`nsfw beat ${id}: dark tags on path "any" need a gate`);
    if (b.path === 'villain' && !/consent|自愿|同意/i.test(b.consent)) errors.push(`nsfw beat ${id}: villain beat must state how adult consent is established`);
  }
  for (const kind of ['hero', 'villain']) {
    if (!(beats.nsfw_beats ?? []).some((b) => b.path === kind)) errors.push(`no nsfw beat for path ${kind}`);
  }
  const regions = checkModules({ nsfwBeats, nodeAt, edges, proposals, chars, flagsDeclared });
  checkModuleConsequences({ regions, scenes, nodeAt, flagsDeclared, hotspots: pack.manifest.chapter.map.hotspots, nsfwBeats });

  return {
    scenes: scenes.size,
    nodes: edges.size,
    reachable: reachable.size,
    checks: checksInScenes.size,
    nsfwBeats: nsfwBeats.size,
    nsfwTags: tagSet.size,
    choices: [...scenes.values()].reduce((n, s) => n + s.nodes.reduce((m, x) => m + (x.choices?.length ?? 0), 0), 0),
    lines: [...scenes.values()].reduce((n, s) => n + s.nodes.reduce((m, x) => m + (x.lines?.length ?? 0), 0), 0),
  };
}

// Intimate modules (docs/intimate-modules.md): optional side branches that never replace a main beat.
const WATCHED_KINDS = new Set(['exhibition', 'discreet', 'observed']);
const OBSERVER_CONSENT = /同意|自愿|看不见|看不清|consent/i;
const truthy = (v) => v !== false && v !== 0 && v !== '' && v != null;
const fullKey = (sceneId, target) => (target.includes(':') ? target : `${sceneId}:${target}`);

const NYX_FATE_FLAGS = ['nyx_leashed', 'nyx_sold', 'nyx_freed'];

function condMatches(c, ctx) {
  if ('companion' in c) {
    const present = ctx.party.has(c.companion);
    return c.present === false ? !present : present;
  }
  if ('flag' in c) {
    const v = Object.hasOwn(ctx.flags, c.flag) ? ctx.flags[c.flag] : false;
    if (c.eq === undefined || c.eq === true) return !!v;
    if (c.eq === false) return !v;
    return v === c.eq;
  }
  if ('anyOf' in c) return c.anyOf.some((x) => condMatches(x, ctx));
  if ('not' in c) return !condMatches(c.not, ctx);
  return true;
}

/** regroup_nyx that reads Nyx fate flags must carry them and show exactly one choice per state. */
function checkNyxFateRegroup(scenes, continuesFlags) {
  const carried = new Set(continuesFlags);
  for (const scene of scenes.values()) {
    for (const node of scene.nodes) {
      if (node.id !== 'regroup_nyx') continue;
      const choices = node.choices ?? [];
      const readsFate = choices.some((ch) => (ch.requires ?? []).some((c) => 'flag' in c && NYX_FATE_FLAGS.includes(c.flag)));
      if (!readsFate) continue;
      const where = `scene ${scene.id}:${node.id}`;
      for (const f of NYX_FATE_FLAGS) {
        if (!carried.has(f)) errors.push(`${where}: Nyx fate flag ${f} must be in continues.flags so it carries from the previous chapter`);
      }
      let importedFlag = null;
      for (const ch of choices) {
        for (const c of ch.requires ?? []) {
          if ('flag' in c && /_imported$/.test(c.flag)) importedFlag = c.flag;
        }
      }
      const axes = [
        ['nyxPresent', [false, true]],
        ['nyx_leashed', [false, true]],
        ['nyx_freed', [false, true]],
        ['nyx_sold', [false, true]],
        ['nyx_coup', [false, true]],
        ['path', ['hero', 'villain']],
      ];
      if (importedFlag) axes.push([importedFlag, [false, true]]);
      const holes = [];
      const overlaps = [];
      const importedRecruit = [];
      const freshMiss = [];
      const recruits = (hits) => hits.some((h) => (h.effects ?? []).some((e) => e.op === 'recruit' && e.companion === 'nyx'));
      const walk = (i, acc) => {
        if (i === axes.length) {
          const flags = {
            nyx_leashed: acc.nyx_leashed,
            nyx_freed: acc.nyx_freed,
            nyx_sold: acc.nyx_sold,
            nyx_coup: acc.nyx_coup,
            path: acc.path,
          };
          if (importedFlag) flags[importedFlag] = acc[importedFlag];
          const ctx = { party: acc.nyxPresent ? new Set(['nyx']) : new Set(), flags };
          const hits = choices.filter((ch) => (ch.requires ?? []).every((c) => condMatches(c, ctx)));
          const label = axes.map(([k]) => `${k}=${acc[k]}`).join(' ');
          if (hits.length !== 1) (hits.length === 0 ? holes : overlaps).push(`${label} → ${hits.map((h) => h.id).join(',') || 'none'}`);
          if (importedFlag && acc[importedFlag] && recruits(hits)) importedRecruit.push(`${label} → ${hits.map((h) => h.id).join(',')}`);
          const freshVillain = !acc.nyxPresent && !acc.nyx_sold && !acc.nyx_freed && acc.nyx_coup && acc.path === 'villain' && (!importedFlag || !acc[importedFlag]);
          if (freshVillain && !recruits(hits)) freshMiss.push(`${label} → ${hits.map((h) => h.id).join(',') || 'none'}`);
          return;
        }
        const [k, vals] = axes[i];
        for (const v of vals) walk(i + 1, { ...acc, [k]: v });
      };
      walk(0, {});
      if (holes.length) errors.push(`${where}: Nyx regroup has no visible choice for ${holes.length} state(s); e.g. ${holes[0]}`);
      if (overlaps.length) errors.push(`${where}: Nyx regroup has overlapping choices for ${overlaps.length} state(s); e.g. ${overlaps[0]}`);
      if (importedRecruit.length) errors.push(`${where}: imported run recruited Nyx; e.g. ${importedRecruit[0]}`);
      if (freshMiss.length) errors.push(`${where}: fresh-start villain Nyx run did not recruit; e.g. ${freshMiss[0]}`);
    }
  }
}

function flagsSetBy(effects = []) {
  return effects.filter((e) => e.op === 'flag' && truthy(e.value)).map((e) => e.id);
}

function nodeEffects(node) {
  return [
    ...(node.onEnter ?? []),
    ...(node.choices ?? []).flatMap((c) => [...(c.effects ?? []), ...(c.check ? checkOutcomes(c.check).flatMap((o) => o.effects ?? []) : [])]),
  ];
}

function choiceTargets(sceneId, ch) {
  return [ch.goto, ...(ch.check ? checkOutcomes(ch.check).map((o) => o.goto) : [])].filter(Boolean).map((t) => fullKey(sceneId, t));
}

function checkModules({ nsfwBeats, nodeAt, edges, proposals, chars, flagsDeclared }) {
  const regions = new Map();
  for (const [id, b] of nsfwBeats) {
    const m = b.module;
    if (!m) continue;
    const where = `nsfw beat ${id} module`;
    if (new Set(m.kinds).size !== m.kinds.length) errors.push(`${where}: duplicate kinds`);
    const host = nodeAt(m.host);
    if (!host) {
      errors.push(`${where}: host ${m.host} does not resolve`);
      continue;
    }
    if (!nodeAt(m.rejoin)) {
      errors.push(`${where}: rejoin ${m.rejoin} does not resolve`);
      continue;
    }
    const [entryKey, entryId] = m.entry.split('#');
    const entry = entryKey === m.host ? (host.choices ?? []).find((c) => c.id === entryId) : undefined;
    if (!entry) {
      errors.push(`${where}: entry ${m.entry} is not a choice on host ${m.host}`);
      continue;
    }
    if (/^〔附加/.test(entry.text)) errors.push(`${where}: entry is a cut-in menu tag; write an in-scene action (no 〔附加〕 prefix). Optional is already clear because the host has a skip choice`);
    if (entry.check || !entry.goto) {
      errors.push(`${where}: entry must go straight to the beat's proposal node (no roll on the way in)`);
      continue;
    }
    const hostScene = m.host.split(':')[0];
    const startKey = fullKey(hostScene, entry.goto);
    const start = nodeAt(startKey);
    if (start?.nsfw?.beat !== id || !proposals.has(startKey)) errors.push(`${where}: entry must lead to a proposal node (accept/refuse/alternate) of ${id}`);
    const skips = (host.choices ?? []).filter((c) => c !== entry);
    if (!skips.length) errors.push(`${where}: host ${m.host} needs a choice that skips the module`);

    // Everything reachable from the entry, up to the rejoin node or back at the host.
    const stops = new Set([m.rejoin, m.host]);
    const region = new Set();
    for (const stack = [startKey]; stack.length; ) {
      const k = stack.pop();
      if (stops.has(k) || region.has(k)) continue;
      region.add(k);
      stack.push(...(edges.get(k) ?? []));
    }
    if (region.size > 60) {
      errors.push(`${where}: ${region.size} nodes reachable before ${m.rejoin}; the module leaks into the main flow`);
      continue;
    }
    for (const k of region) {
      const node = nodeAt(k);
      const ctx = `${where}: node ${k}`;
      if (node.end) errors.push(`${ctx} ends the chapter; modules must return to the main flow`);
      if (node.encounter) errors.push(`${ctx} starts a fight; modules never replace main beats`);
      const fx = nodeEffects(node);
      if (fx.some((e) => e.op === 'flag' && e.id === 'path')) errors.push(`${ctx} commits a path; leave moral pivots to the main beat`);
      if (fx.some((e) => e.op === 'recruit' || e.op === 'dismiss')) errors.push(`${ctx} recruits or dismisses a companion`);
      if (node.nsfw && node.nsfw.beat !== id) errors.push(`${ctx} belongs to another nsfw beat (${node.nsfw.beat})`);
      const seen = new Set();
      let back = false;
      for (const stack = [k]; stack.length && !back; ) {
        const cur = stack.pop();
        if (stops.has(cur)) back = true;
        else if (!seen.has(cur) && region.has(cur)) {
          seen.add(cur);
          stack.push(...(edges.get(cur) ?? []));
        }
      }
      if (!back) errors.push(`${ctx} never returns to ${m.rejoin}`);
    }

    // A carried plot flag must also be reachable by a player who skips the module.
    const shared = new Set([...flagsSetBy(host.onEnter), ...flagsSetBy(nodeAt(m.rejoin).onEnter)]);
    const inside = new Set([...region].flatMap((k) => flagsSetBy(nodeEffects(nodeAt(k)))));
    const outside = new Set(skips.flatMap((c) => [...flagsSetBy(c.effects), ...(c.check ? checkOutcomes(c.check).flatMap((o) => flagsSetBy(o.effects)) : [])]));
    const visited = new Set();
    for (const stack = skips.flatMap((c) => choiceTargets(hostScene, c)); stack.length && visited.size < 200; ) {
      const k = stack.pop();
      if (stops.has(k) || visited.has(k) || region.has(k)) continue;
      visited.add(k);
      const node = nodeAt(k);
      if (!node) continue;
      for (const f of flagsSetBy(nodeEffects(node))) outside.add(f);
      stack.push(...(edges.get(k) ?? []));
    }
    for (const f of m.carries ?? []) {
      if (!flagsDeclared.has(f)) errors.push(`${where}: carried flag ${f} is not declared in beats.flags`);
      if (!inside.has(f) && !shared.has(f)) warnings.push(`${where}: carries ${f} but no module route sets it`);
      if (!outside.has(f) && !shared.has(f)) errors.push(`${where}: ${f} is only reachable through the module; players who skip it must get it too`);
    }

    for (const o of m.observers ?? []) if (!chars.has(o)) errors.push(`${where}: unknown observer ${o}`);
    if (m.kinds.some((k) => WATCHED_KINDS.has(k)) && !OBSERVER_CONSENT.test(m.observer_consent ?? '')) {
      errors.push(`${where}: ${m.kinds.filter((k) => WATCHED_KINDS.has(k)).join('/')} needs observer_consent stating who agreed to watch or why nobody can see`);
    }
    if (m.kinds.includes('exhibition') && !(m.observers ?? []).length) errors.push(`${where}: exhibition needs at least one consenting observer`);
    regions.set(id, { m, where, region, start, startKey, hostScene });
  }
  return regions;
}

// Module consequences (packs/ch02_ashen_ford/module-notes.md): small, temporary numbers per kind, reaction
// lines afterwards, and nothing a module changes may ever be what a main-plot choice waits on.
const MODULE_STATS = { charm: 3, stamina: 3, hp: 3, temp_hp: 3 };
const MODULE_REL_CAP = 4;
const MODULE_MOD_CAP = 2;
const STANDING_FLAGS = { discretion: 'standing_discretion', notoriety: 'standing_notoriety' };
const lineEffects = (node) => (node.lines ?? []).flatMap((l) => l.onShow ?? []);
const condFlags = (conds = []) => conds.filter((c) => 'flag' in c).map((c) => c.flag);

function acceptOutcomes(sceneId, proposal) {
  const out = { success: [], failure: [] };
  for (const ch of (proposal?.choices ?? []).filter((c) => c.role === 'accept')) {
    if (ch.check?.success) out.success.push(fullKey(sceneId, ch.check.success.goto));
    if (ch.check?.failure) out.failure.push(fullKey(sceneId, ch.check.failure.goto));
    if (!ch.check && ch.goto) out.success.push(fullKey(sceneId, ch.goto));
  }
  return out;
}

function checkModuleConsequences({ regions, scenes, nodeAt, flagsDeclared, hotspots, nsfwBeats }) {
  const inModule = new Set([...regions.values()].flatMap((r) => [...r.region]));
  const relTouched = new Set();
  const statTouched = new Set();
  const moduleFlags = new Set(Object.values(STANDING_FLAGS));
  const carried = new Set([...regions.values()].flatMap((r) => r.m.carries ?? []));
  const standingUsed = new Set();

  for (const [id, { m, where, region, startKey }] of regions) {
    // Budget: every number a module moves is small, and nothing outlives a long rest except
    // affinity, charm and the two standings (which only optional content may read).
    for (const k of region) {
      const node = nodeAt(k);
      for (const e of [...nodeEffects(node), ...lineEffects(node)]) {
        const ctx = `${where}: node ${k}`;
        if (e.op === 'flag') {
          if (!carried.has(e.id)) moduleFlags.add(e.id);
        } else if (e.op === 'relationship') {
          relTouched.add(e.npc);
          if (Math.abs(e.delta) > MODULE_REL_CAP) errors.push(`${ctx}: relationship ${e.npc} ${e.delta} is more than a module may move (±${MODULE_REL_CAP})`);
        } else if (e.op === 'stat') {
          if (!(e.target in MODULE_STATS)) errors.push(`${ctx}: modules may not change ${e.target}; keep gold, xp, renown, infamy and morality on the main beats`);
          else if (Math.abs(e.delta) > MODULE_STATS[e.target]) errors.push(`${ctx}: ${e.target} ${e.delta} is more than a module may move (±${MODULE_STATS[e.target]})`);
          statTouched.add(e.target);
        } else if (e.op === 'modifier') {
          if (e.duration?.unit === 'permanent') errors.push(`${ctx}: modifier ${e.id} is permanent; module buffs and debuffs must wear off`);
          if (Math.abs(e.value ?? 0) > MODULE_MOD_CAP) errors.push(`${ctx}: modifier ${e.id} ${e.value} is more than a module may grant (±${MODULE_MOD_CAP})`);
        } else if (e.op === 'standing') {
          standingUsed.add(STANDING_FLAGS[e.track]);
        } else if (!['journal', 'codex'].includes(e.op)) {
          errors.push(`${ctx}: ${e.op} effects are not optional; modules may only move affinity, charm, stamina, hp, temporary modifiers and standing`);
        }
      }
    }

    // Kind signatures: each kind leaves its own mark on the accept routes.
    const sceneId = startKey.split(':')[0];
    const { success, failure } = acceptOutcomes(sceneId, nodeAt(startKey));
    const fxOf = (keys) => keys.map((k) => [k, nodeAt(k) ? nodeEffects(nodeAt(k)) : []]);
    const has = (keys, pred, what) => {
      for (const [k, fx] of fxOf(keys)) if (!fx.some(pred)) errors.push(`${where}: ${k} needs ${what}`);
    };
    const standing = (track, sign) => (e) => e.op === 'standing' && e.track === track && Math.sign(e.delta) === sign;
    if (!success.length) errors.push(`${where}: no accept outcome found on ${startKey}`);
    if (m.kinds.includes('exhibition')) has(success, standing('notoriety', 1), 'a 艳名 (standing notoriety +1) effect: being seen is what exhibition costs and earns');
    if (m.kinds.includes('discreet')) {
      has(success, standing('discretion', 1), 'a 口风 (standing discretion +1) effect for getting away with it');
      has(failure, standing('discretion', -1), 'a 口风 (standing discretion -1) effect for nearly being caught');
    }
    if (m.kinds.includes('mid_task')) has(success, (e) => e.op === 'modifier' || (e.op === 'stat' && e.target === 'temp_hp'), 'a temporary modifier or temp_hp: the task went on and you carry it into the next scene');
    if (m.kinds.includes('quest_tease')) has(success, (e) => e.op === 'modifier', 'a temporary check modifier from the errand she finished with you in her ear');
    has([...success, ...failure], (e) => e.op === 'journal', 'a journal line so the outcome reads in context later');

    // Reactions: aftertalk 1 -> witness line (sets 2) -> heard line in a later hub (sets 3).
    const a = m.aftertalk;
    if (!a) {
      errors.push(`${where}: needs aftertalk (reaction flag) so witnesses and companions react in the next hubs`);
      continue;
    }
    if (!flagsDeclared.has(a)) errors.push(`${where}: aftertalk ${a} is not declared in beats.flags`);
    moduleFlags.add(a);
    has([...success, ...failure], (e) => e.op === 'flag' && e.id === a && e.value === 1, `aftertalk ${a} = 1 on entry`);
    for (const [stage, next] of [[1, 2], [2, 3]]) {
      const lines = [...scenes.values()].flatMap((s) => s.nodes.flatMap((n) => (n.lines ?? []).map((l) => ({ l, key: `${s.id}:${n.id}` }))));
      const shown = lines.filter(({ l }) => (l.requires ?? []).some((c) => c.flag === a && c.eq === stage));
      if (!shown.length) errors.push(`${where}: no reaction line requires ${a} = ${stage}`);
      else if (!shown.some(({ l }) => (l.onShow ?? []).some((e) => e.op === 'flag' && e.id === a && e.value === next))) errors.push(`${where}: a ${a} = ${stage} reaction line must set ${a} = ${next} (onShow) so it fires once`);
      for (const { key } of shown) if (inModule.has(key)) errors.push(`${where}: reaction line in ${key} sits inside a module; put it in a hub the player returns to`);
    }
  }

  // Never gates main plot: module-only flags, standings and anything a module moves may only be
  // read by lines and by other optional 〔附加〕 choices, or by a choice that has an ungated sibling.
  for (const f of standingUsed) if (!flagsDeclared.has(f)) errors.push(`standing flag ${f} is not declared in beats.flags (declare it once, carry it through continues.flags)`);
  const touchesModule = (conds = []) =>
    conds.some((c) => ('flag' in c && moduleFlags.has(c.flag)) || ('relationship' in c && relTouched.has(c.relationship)) || ('stat' in c && statTouched.has(c.stat)));
  for (const h of hotspots ?? []) if (condFlags(h.requires).some((f) => moduleFlags.has(f))) errors.push(`map hotspot ${h.id}: gated on module-only flag; modules never gate main plot`);
  for (const scene of scenes.values()) {
    for (const node of scene.nodes) {
      const key = `${scene.id}:${node.id}`;
      if (inModule.has(key)) continue;
      for (const e of [...nodeEffects(node), ...lineEffects(node)]) if (e.op === 'standing') errors.push(`scene ${key}: standing changes belong inside intimate modules`);
      const choices = node.choices ?? [];
      for (const ch of choices) {
        const isModuleEntry = nsfwBeats && [...nsfwBeats.values()].some((b) => b.module?.entry === `${key}#${ch.id}`);
        if (isModuleEntry || /^〔附加/.test(ch.text)) continue;
        const gated = condFlags(ch.requires).filter((f) => moduleFlags.has(f));
        if (gated.length) errors.push(`scene ${key} choice ${ch.id ?? ch.text.slice(0, 12)}: gated on module-only flag ${gated.join(', ')}; only lines and module-entry choices may read it`);
        else if (touchesModule(ch.requires) && !choices.some((o) => o !== ch && !touchesModule(o.requires))) {
          errors.push(`scene ${key} choice ${ch.id ?? ch.text.slice(0, 12)}: needs a sibling not gated on affinity or stats that modules move, so skipping modules never blocks the plot`);
        }
      }
    }
  }
}

const pack = loadPack();
let stats = null;
if (pack && errors.length === 0) stats = crossCheck(pack);

for (const w of warnings) console.warn(`warn: ${w}`);
for (const e of errors) console.error(`error: ${e}`);
if (stats) console.log(`pack ${pack.manifest.id}@${pack.manifest.version}: ${JSON.stringify(stats)}`);
if (errors.length) {
  console.error(`${errors.length} error(s)`);
  process.exit(1);
}
console.log('ok');
