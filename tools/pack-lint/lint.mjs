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
  const items = new Set((pack.items?.items ?? []).map((i) => i.id));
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
      if (e.op === 'relationship' && !chars.has(e.npc)) errors.push(`${where}: relationship with unknown ${e.npc}`);
      if (e.op === 'codex' && !codex.has(e.entry)) errors.push(`${where}: unknown codex entry ${e.entry}`);
      if (e.op === 'flag') flagsUsed.add(e.id);
      if (e.op === 'item' && !items.has(e.id)) errors.push(`${where}: unknown item ${e.id}`);
      if (e.op === 'learnSkill' && !classSkillIds.has(e.skill)) errors.push(`${where}: unknown class skill ${e.skill}`);
    }
  };
  const condRefs = (where, conds = []) => {
    for (const c of conds) {
      if ('flag' in c) flagsUsed.add(c.flag);
      if ('companion' in c && chars.get(c.companion)?.kind !== 'companion') errors.push(`${where}: unknown companion ${c.companion}`);
      if ('relationship' in c && !chars.has(c.relationship)) errors.push(`${where}: unknown relationship ${c.relationship}`);
      if ('class' in c && !classIds.has(c.class)) errors.push(`${where}: unknown class ${c.class}`);
      if ('learnedSkill' in c && !classSkillIds.has(c.learnedSkill)) errors.push(`${where}: unknown class skill ${c.learnedSkill}`);
    }
  };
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
        if (line.portrait && !art.has(line.portrait)) errors.push(`${where}: unknown portrait ${line.portrait}`);
      }
      if (node.art && !art.has(node.art)) errors.push(`${where}: unknown art ${node.art}`);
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
  }
  for (const [id, b] of nsfwBeats) {
    if (!scenes.has(b.scene)) errors.push(`nsfw beat ${id}: unknown scene ${b.scene}`);
    for (const p of b.partners) if (!chars.has(p)) errors.push(`nsfw beat ${id}: unknown partner ${p}`);
    const nodes = nsfwNodes.get(id) ?? [];
    if (nodes.length === 0) errors.push(`nsfw beat ${id}: no scene node tagged with it`);
    for (const n of nodes) if (n.proposal && !n.numeric) errors.push(`nsfw node ${n.key}: proposal nodes need a numeric effect on a choice or its outcomes (runtime rule)`);
    if (!nodes.some((n) => reachable.has(n.key))) warnings.push(`nsfw beat ${id}: unreachable`);
  }
  const tagSet = new Set([...nsfwBeats.values()].flatMap((b) => b.tags));
  if (nsfwBeats.size >= 3 && tagSet.size < nsfwBeats.size) warnings.push(`nsfw variety low: ${tagSet.size} distinct tags for ${nsfwBeats.size} beats`);
  for (const f of flagsUsed) if (!flagsDeclared.has(f)) errors.push(`flag ${f} used but not declared in beats.flags`);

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
