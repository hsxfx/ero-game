#!/usr/bin/env node
// Studio authoring format -> runtime content pack (packs/schema/content-pack.schema.json, schema_version 0.1).
// Usage: node tools/pack-export/export.mjs [studioDir] [--check]
//   Writes manifest.json + content files into the pack root (the studio dir's parent).
//   --check: exit 1 if the files on disk differ from a fresh export (CI staleness gate).
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { loadChain, mergeCharacters } from '../pack-common/chain.mjs';

const args = process.argv.slice(2);
const studioDir = resolve(args.find((a) => !a.startsWith('--')) ?? 'packs/ch01_elven_border_tavern/studio');
const outDir = resolve(studioDir, '..');
const CHECK = args.includes('--check');

const read = (rel) => JSON.parse(readFileSync(join(studioDir, rel), 'utf8'));
const asList = (v) => (Array.isArray(v) ? v : [v]);
const studio = read('manifest.json');
const F = studio.files;
const beats = read(F.beats);
const resources = read(F.rules);
const moralSpec = read(F.moralDie);
const chain = loadChain(studioDir, studio);
const characters = mergeCharacters(asList(F.characters).map(read), chain.characters.map((c) => c.data));
const monsters = read(F.monsters).monsters;
const encounters = asList(F.encounters).map(read);
const scenes = asList(F.scenes).map(read);
const codex = read(F.codex);
const itemsDoc = F.items ? read(F.items) : { items: [] };
const items = itemsDoc.items;

const errors = [];
const warnings = [];

const CH = studio.chapter;
const TOWN = CH.factions.find((f) => f.role === 'town').id;
const UNDERWORLD = CH.factions.find((f) => f.role === 'underworld').id;
const infamyTownPenalty = resources.reputation?.infamyTownPenalty ?? 0.5;
const CONTINUE = '继续';

const nid = (sceneId, nodeId) => `${sceneId}__${nodeId}`;
const target = (sceneId, ref) => (ref.includes(':') ? nid(...ref.split(':')) : nid(sceneId, ref));

// ---------- speakers ----------
const charIds = new Set(characters.map((c) => c.id));
const speakerIds = new Map();
for (const c of characters) {
  speakerIds.set(c.name, c.id);
  for (const a of c.aliases ?? []) speakerIds.set(a, c.id);
}
function speakerOf(line) {
  if (!line.speaker) return null;
  if (speakerIds.has(line.speaker)) return speakerIds.get(line.speaker);
  const subject = line.portrait?.split('.')[0];
  if (subject && charIds.has(subject)) return subject;
  const byName = characters.find((c) => c.name.length >= 2 && line.speaker.includes(c.name.replace(/「.*?」/g, '')));
  return byName?.id ?? null;
}

// ---------- requirements ----------
function cmp(c) {
  const out = [];
  if (c.gte !== undefined) out.push({ op: '>=', value: c.gte });
  if (c.lte !== undefined) out.push({ op: '<=', value: c.lte });
  return out;
}
function mapCondition(c) {
  if ('flag' in c) {
    if (c.gte !== undefined || c.lte !== undefined) return cmp(c).map((o) => ({ kind: 'flag', flag: c.flag, ...o }));
    if (c.eq === undefined || c.eq === true) return [{ kind: 'flag', flag: c.flag }];
    if (c.eq === false) return [{ kind: 'not_flag', flag: c.flag }];
    return [{ kind: 'flag', flag: c.flag, value: c.eq }];
  }
  if ('stat' in c) {
    const ops = cmp(c);
    switch (c.stat) {
      case 'charm':
      case 'stamina':
      case 'hp':
        return ops.map((o) => ({ kind: 'stat', stat: c.stat, ...o }));
      case 'gold':
        if (c.lte !== undefined) errors.push(`gold <= requirement is not supported by the runtime`);
        return [{ kind: 'gold', value: c.gte ?? 0 }];
      case 'renown':
        return ops.map((o) => ({ kind: 'reputation', faction: TOWN, ...o }));
      case 'infamy':
        return ops.map((o) => ({ kind: 'reputation', faction: UNDERWORLD, ...o }));
      case 'morality':
        return ops.map((o) => ({ kind: 'alignment', axis: 'good_evil', ...o }));
      default:
        errors.push(`unsupported stat requirement ${c.stat}`);
        return [];
    }
  }
  if ('companion' in c) return [{ kind: c.present === false ? 'not_in_party' : 'in_party', companion: c.companion }];
  if ('relationship' in c) return cmp(c).map((o) => ({ kind: 'relationship', npc: c.relationship, ...o }));
  if ('item' in c) return [{ kind: 'item', item: c.item, count: c.gte ?? 1 }];
  if ('bloodline' in c) return [{ kind: 'flag', flag: `bloodline_${c.bloodline}` }];
  if ('class' in c) return [{ kind: 'class', class: c.class, ...(c.gte ? { level: c.gte } : {}) }];
  if ('track' in c) return [{ kind: 'track', track: c.track }];
  if ('learnedSkill' in c) return [{ kind: 'learned_skill', skill: c.learnedSkill }];
  errors.push(`unsupported condition ${JSON.stringify(c)}`);
  return [];
}
const mapConditions = (list = []) => list.flatMap(mapCondition);
const negate = (reqs) => (reqs.length === 1 ? { kind: 'not', of: reqs[0] } : { kind: 'any', of: reqs.map((r) => ({ kind: 'not', of: r })) });

// ---------- effects ----------
// Standing tracks from intimate modules (packs/ch02_ashen_ford/module-notes.md): labeled flag counters, so the
// runtime prints them in the outcome log and journal like any other numeric change.
const STANDING = {
  discretion: { flag: 'standing_discretion', label: '口风' },
  notoriety: { flag: 'standing_notoriety', label: '艳名' },
};
const MOD_KEY = (applies) => {
  if (['attack', 'damage', 'ac', 'initiative'].includes(applies)) return applies;
  const [k, v] = applies.split(':');
  if (k === 'check') return 'check.all';
  if (k === 'skill') return `skill.${v}`;
  if (k === 'save') return `save.${v}`;
  if (k === 'ability') return `check.${v}`;
  return null;
};
const gatedList = (key, list) => (list?.length ? { [key]: list.map((b) => ({ ...(b.requires?.length ? { requires: mapConditions(b.requires) } : {}), delta: b.delta, ...(b.label ? { label: b.label } : {}) })) } : {});
function mapEffect(e, refs) {
  if (e.bonuses?.length && !(e.op === 'stat' && ['gold', 'xp'].includes(e.target))) errors.push(`bonuses only apply to gold / xp effects`);
  switch (e.op) {
    case 'stat':
      switch (e.target) {
        case 'charm':
        case 'stamina':
        case 'hp':
        case 'temp_hp':
          return [{ kind: 'stat', stat: e.target, delta: e.delta }];
        case 'gold':
          return [{ kind: 'gold', delta: e.delta, ...gatedList('bonuses', e.bonuses) }];
        case 'xp':
          return [{ kind: 'xp', amount: e.delta, ...gatedList('bonuses', e.bonuses) }];
        case 'renown':
          return [{ kind: 'reputation', faction: TOWN, delta: e.delta }];
        case 'infamy': {
          const town = -Math.round(e.delta * infamyTownPenalty);
          return [{ kind: 'reputation', faction: UNDERWORLD, delta: e.delta }, ...(town ? [{ kind: 'reputation', faction: TOWN, delta: town }] : [])];
        }
        case 'morality':
          return [{ kind: 'alignment', axis: 'good_evil', delta: e.delta }];
        default:
          errors.push(`unsupported stat effect ${e.target}`);
          return [];
      }
    case 'modifier': {
      const who = e.target ?? 'pc';
      if (e.applies === 'temp_hp') return [{ kind: 'stat', stat: 'temp_hp', delta: e.value ?? 0, target: who }];
      const key = MOD_KEY(e.applies);
      if (!key) {
        errors.push(`modifier ${e.id}: unsupported applies ${e.applies}`);
        return [];
      }
      const m = { id: e.id, key, label: e.label, duration: e.duration.unit };
      if (e.mode === 'advantage') m.mode = 'adv';
      else if (e.mode === 'disadvantage') m.mode = 'dis';
      else m.value = e.value ?? 0;
      if (e.duration.count > 1) m.uses = e.duration.count;
      return [{ kind: 'modifier', target: who, modifier: m }];
    }
    case 'flag':
      return [{ kind: 'flag', flag: e.id, value: e.value }];
    case 'standing':
      return [{ kind: 'flag', flag: STANDING[e.track].flag, add: e.delta, label: STANDING[e.track].label }];
    case 'journal':
      return [{ kind: 'journal', text: e.text }];
    case 'relationship':
      return [{ kind: 'relationship', npc: e.npc, delta: e.delta }];
    case 'recruit':
      return [{ kind: 'recruit', companion: e.companion }];
    case 'dismiss':
      return [{ kind: 'dismiss', companion: e.companion }];
    case 'dismiss':
      return [{ kind: 'dismiss', companion: e.companion }];
    case 'item':
      return [{ kind: 'item', item: e.id, count: e.qty }];
    case 'codex':
      refs.add(e.entry);
      return [];
    case 'learnSkill':
      return [{ kind: 'learn_skill', skill: e.skill }];
    case 'reward': {
      const out = { kind: 'reward' };
      for (const k of ['tier', 'label', 'gold', 'xp', 'items', 'loot']) if (e[k] !== undefined) out[k] = e[k];
      return [out];
    }
    default:
      errors.push(`unsupported effect op ${e.op}`);
      return [];
  }
}
const mapEffects = (list = [], refs) => list.flatMap((e) => mapEffect(e, refs));

// ---------- choices, checks, moral die ----------
const LEAN_SIGN = { good: 1, evil: -1, neutral: 0 };
const OPPOSITE = { good: 'evil', evil: 'good', neutral: 'grey' };
const LEAN_LABEL = { good: '善念', evil: '恶念', neutral: '' };

function mapOutcome(sceneId, o, refs) {
  if (!o) return undefined;
  const out = {};
  const effects = mapEffects(o.effects, refs);
  if (effects.length) out.effects = effects;
  if (o.goto) out.next = target(sceneId, o.goto);
  return out;
}
function moralConfig(c) {
  const lean = Math.round(LEAN_SIGN[c.moralDie.lean] * c.moralDie.weight);
  const cfg = { axis: 'good_evil', lean };
  if (LEAN_LABEL[c.moralDie.lean]) cfg.lean_label = LEAN_LABEL[c.moralDie.lean];
  return cfg;
}
function moralBranches(sceneId, c, row, refs) {
  const leanSide = c.moralDie.lean === 'neutral' ? 'grey' : c.moralDie.lean;
  const pick = {
    direct: { heroic: 'good', grey: 'grey', evil: 'evil' },
    success: { heroic: 'good', grey: leanSide, evil: 'evil' },
    failure: { heroic: 'grey', grey: OPPOSITE[c.moralDie.lean], evil: 'grey' },
  }[row];
  const out = {};
  for (const [band, studioBranch] of Object.entries(pick)) out[band] = mapOutcome(sceneId, c.branches[studioBranch], refs);
  return out;
}
function mapCheck(c) {
  const out = { id: c.id, dc: c.dc };
  if (c.skill) out.skill = c.skill;
  if (c.ability) out.ability = c.ability;
  if (c.save) Object.assign(out, { save: c.save, ability: c.save });
  if (c.mode === 'advantage') out.advantage = true;
  if (c.mode === 'disadvantage') out.disadvantage = true;
  if (c.target) out.target = c.target;
  return out;
}
function mapChoice(sceneId, ch, refs) {
  const out = { id: ch.id ?? undefined, text: ch.text };
  const reqs = mapConditions(ch.requires);
  if (reqs.length) out.requires = reqs;
  if (ch.hidden) out.hidden_if_locked = true;
  if (ch.price !== undefined) out.price = ch.price;
  if (ch.discounts?.length && ch.price === undefined) errors.push(`${sceneId}: choice ${ch.id ?? ch.text}: discounts need a price`);
  Object.assign(out, gatedList('discounts', ch.discounts));
  const effects = mapEffects(ch.effects, refs);
  if (effects.length) out.effects = effects;
  const c = ch.check;
  if (!c) {
    out.next = target(sceneId, ch.goto);
  } else if (c.moralOnly) {
    out.moral = moralConfig(c);
    out.moral_branches = moralBranches(sceneId, c, 'direct', refs);
  } else if (c.moralDie) {
    out.check = { ...mapCheck(c), moral: moralConfig(c) };
    out.on_success = { moral_branches: moralBranches(sceneId, c, 'success', refs) };
    out.on_failure = { moral_branches: moralBranches(sceneId, c, 'failure', refs) };
  } else {
    out.check = mapCheck(c);
    out.on_success = mapOutcome(sceneId, c.success, refs);
    out.on_failure = mapOutcome(sceneId, c.failure, refs);
  }
  if (!out.id) delete out.id;
  return out;
}

// ---------- nodes ----------
const nsfwBeats = new Map(beats.nsfw_beats.map((b) => [b.id, b]));
const segKey = (s) => JSON.stringify([s.requires ?? null, s.speaker, s.portrait ?? null]);
function segments(lines) {
  const segs = [];
  for (const line of lines) {
    const speaker = speakerOf(line);
    const text = line.speaker && !speaker ? `${line.speaker}：${line.text}` : line.text;
    const reqs = line.requires?.length ? mapConditions(line.requires) : null;
    const seg = { requires: reqs, speaker, portrait: line.portrait, text, onShow: line.onShow };
    const last = segs.at(-1);
    if (last && !reqs && !last.requires && segKey(last) === segKey(seg)) last.text += `\n${text}`;
    else segs.push(seg);
  }
  return segs;
}

const nodesOut = [];
function compileNode(scene, node) {
  const base = nid(scene.id, node.id);
  const refs = new Set();
  const segs = segments(node.lines ?? []);
  if (!segs.length) segs.push({ requires: null, speaker: null, text: '' });
  if (segs[0].requires || segs.at(-1).requires) errors.push(`${base}: first and last lines must be unconditional`);
  const ids = segs.map((_, i) => (i === 0 ? base : `${base}__${i + 1}`));
  const background = node.art ?? scene.art;
  const out = segs.map((s, i) => {
    const n = { id: ids[i], type: 'dialogue' };
    if (s.speaker) n.speaker = s.speaker;
    if (s.portrait) n.portrait = s.portrait;
    if (background) n.background = background;
    n.text = s.text;
    if (s.onShow?.length) {
      if (!s.requires) errors.push(`${base}: onShow only belongs on a conditional line (it fires when that line is shown)`);
      n.effects = mapEffects(s.onShow, refs);
    }
    return n;
  });
  // Route between segments: conditional segments are skipped with hidden "continue" choices.
  for (let i = 0; i < segs.length - 1; i++) {
    const routes = [];
    const skipped = [];
    for (let j = i + 1; j < segs.length; j++) {
      const guard = skipped.map(negate);
      if (!segs[j].requires) {
        routes.push({ requires: guard, next: ids[j] });
        break;
      }
      routes.push({ requires: [...guard, ...segs[j].requires], next: ids[j] });
      skipped.push(segs[j].requires);
    }
    if (routes.length === 1 && !routes[0].requires.length) out[i].next = routes[0].next;
    else out[i].choices = routes.map((r, k) => ({ id: `continue_${k + 1}`, text: CONTINUE, ...(r.requires.length ? { requires: r.requires, hidden_if_locked: true } : {}), next: r.next }));
  }
  const head = out[0];
  const last = out.at(-1);
  const onEnter = mapEffects(node.onEnter, refs);
  if (node.choices) last.choices = node.choices.map((ch) => mapChoice(scene.id, ch, refs));
  if (node.next) last.next = target(scene.id, node.next);
  if (node.encounter) {
    last.type = 'combat';
    last.encounter = node.encounter.id;
    last.on_victory = mapOutcome(scene.id, node.encounter.victory, refs);
    last.on_defeat = mapOutcome(scene.id, node.encounter.defeat, refs);
    const enc = encounters.find((e) => e.id === node.encounter.id);
    for (const step of enc?.tutorialSteps ?? []) if (step.codex) refs.add(step.codex);
  }
  if (node.shop) {
    last.type = 'shop';
    last.shop = node.shop;
  }
  if (node.end) {
    last.type = 'end';
    last.tags = [node.end];
    if (node.wrap) last.wrap = node.wrap;
    else if (node.end === 'chapter_complete') errors.push(`${scene.id}:${node.id}: chapter_complete needs a wrap (recap, closed/continuing beats, handoff)`);
  }
  // Only nsfw nodes that offer a real choice become runtime intimate (proposal) nodes; single-path
  // aftermath nodes stay dialogue. The scene's own effects apply on entry either way.
  if (node.nsfw && (node.choices?.length ?? 0) >= 2) {
    const beat = nsfwBeats.get(node.nsfw.beat);
    last.type = 'intimate';
    last.consent = true;
    last.participants = ['pc', ...beat.partners];
    const moduleTags = beat.module ? ['mod_side', ...beat.module.kinds.map((k) => `mod_${k}`)] : [];
    last.tags = [...new Set([...(node.nsfw.tags ?? []), ...moduleTags, beat.path === 'any' ? null : `path_${beat.path}`].filter(Boolean))];
    last.beat = node.nsfw.beat;
    node.choices.forEach((ch, i) => {
      if (ch.role) last.choices[i].role = ch.role;
    });
  }
  if (onEnter.length) head.effects = onEnter;
  if (refs.size) head.rules_refs = [...refs];
  nodesOut.push(...out);
}
for (const scene of scenes) for (const node of scene.nodes) compileNode(scene, node);

// ---------- characters ----------
const TRAIT_NAMES = {
  pack_tactics: '群体战术',
  keen_smell: '敏锐嗅觉',
  surrenders_at_half_hp: '半血求饶',
  surrenders_at_quarter_hp: '残血求饶',
};
const ROLE = { tank: 'tank', dps: 'damage', support: 'support', control: 'control', none: '' };
const HP_PER_LEVEL = {
  barbarian: 7, druid: 5, monk: 5,
  ...Object.fromEntries(JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/classes.json'), 'utf8')).classes.map((k) => [k.id, k.hp_per_level])),
};
function mapAttacks(list = [], ownerId) {
  return list.map((a, i) => {
    const ranged = !!a.ranged;
    const out = { id: `${ownerId}_${ranged ? 'ranged' : 'melee'}_${i + 1}`, name: a.name, to_hit: a.toHit, damage: a.damage.replace(/\s+/g, ''), damage_type: a.damageType, range: ranged ? parseInt(String(a.range), 10) || 30 : 5 };
    return out;
  });
}
function mapFeatures(c) {
  const out = [];
  if (c.combat?.secondWind) out.push({ id: 'second_wind', name: '复苏之风', type: 'heal', action: 'bonus', heal: '1d10+level', uses: c.combat.secondWindUses ?? 1, recharge: 'short_rest', target: 'self' });
  if (c.combat?.rage) out.push({ id: 'rage', name: '狂暴', type: 'passive', uses: c.combat.rage.uses, damage_bonus: c.combat.rage.damageBonus, resist: c.combat.rage.resist });
  if (c.combat?.relentlessEndurance) out.push({ id: 'relentless_endurance', name: '坚韧不屈', type: 'passive' });
  return out;
}
const charsOut = characters.map((c) => {
  const pc = c.kind === 'pc';
  const out = {
    id: c.id,
    kind: c.kind,
    name: c.name,
    age: c.age,
    ancestry: c.ancestry,
    appearance: pc || c.appearance.humanLooking ? 'human' : c.ancestry,
  };
  if (c.class) Object.assign(out, { class: c.class.id, level: c.class.level, hp_per_level: HP_PER_LEVEL[c.class.id] ?? 5 });
  if (c.class?.track && c.class.track !== 'auto') out.alignment_track = c.class.track;
  if (c.class?.trackFlags && Object.keys(c.class.trackFlags).length) out.track_flags = c.class.trackFlags;
  if (c.class?.learned?.length) out.learned_skills = c.class.learned;
  if (c.proficiencyBonus) out.proficiency_bonus = c.proficiencyBonus;
  out.abilities = c.abilities;
  if (c.skills || c.saves) out.proficiencies = { skills: c.skills ?? [], saves: c.saves ?? [] };
  Object.assign(out, { ac: c.ac, hp: c.hp });
  if (c.attacks) out.attacks = mapAttacks(c.attacks, c.id);
  const features = mapFeatures(c);
  if (features.length) out.features = features;
  if (c.resources) out.resources = { charm: c.resources.charm ?? 0, stamina: c.resources.stamina ?? 10, stamina_max: c.resources.staminaMax ?? 10 };
  if (c.kind === 'companion' || pc) out.combat_role = ROLE[c.role] ?? '';
  if (c.kind === 'companion') out.default_mode = c.defaultMode ?? 'follow';
  if (c.kind === 'companion' && c.devotionFloor) out.devotion_floor = c.devotionFloor;
  const tags = c.appearance?.tags ?? [];
  if (tags.includes('female') && !tags.includes('male')) out.sex = 'female';
  else if (tags.includes('male') && !tags.includes('female')) out.sex = 'male';
  if (c.faction) out.faction = c.faction;
  if (c.values) out.values = c.values;
  out.bio = [c.appearance.summary, c.personality].filter(Boolean).join('\n\n');
  if (c.storybook?.length) {
    out.storybook = c.storybook.map((st) => ({
      stage: st.stage,
      text: st.text,
      ...(st.requires?.length ? { requires: mapConditions(st.requires) } : {}),
    }));
  }
  if (pc && c.bloodline) out.bloodline = { id: c.bloodline.id, flag: `bloodline_${c.bloodline.id}`, appearance: c.bloodline.appearance, grants: c.bloodline.grants };
  return out;
});
const monsterId = new Map(monsters.map((m) => [m.id, charIds.has(m.id) ? `${m.id}_foe` : m.id]));
const monstersOut = monsters.map((m) => {
  const out = { id: monsterId.get(m.id), kind: 'monster', name: m.name, level: 1, proficiency_bonus: 2, xp: m.xp, abilities: m.abilities, ac: m.ac, hp: m.hp, attacks: mapAttacks(m.attacks, monsterId.get(m.id)) };
  const feats = (m.traits ?? []).map((t) => ({ id: t, name: TRAIT_NAMES[t] ?? t, type: 'passive' }));
  if (feats.length) out.features = feats;
  if (m.multiattack) out.multiattack = m.multiattack;
  if (m.spells?.length) Object.assign(out, { spells: m.spells, spell_slots: m.spellSlots ?? {}, spellcasting_ability: m.spellcastingAbility });
  if (m.saves?.length) out.proficiencies = { skills: [], saves: m.saves };
  if (m.conditionImmunities?.length) out.condition_immunities = m.conditionImmunities;
  if (m.creatureType) out.creature_type = m.creatureType;
  out.srd = `${m.srdName} (SRD 5.1)`;
  const artOf = m.character ?? (charIds.has(m.id) ? m.id : null);
  if (m.character && !charIds.has(m.character)) throw new Error(`monster ${m.id}: character "${m.character}" is not a pack character`);
  if (artOf) out.art = { portrait: `${artOf}.portrait`, token: `${artOf}.token` };
  return out;
});

// ---------- encounters ----------
const refs0 = new Set();
const mapEnemies = (list) => list.map((en) => ({ ref: monsterId.get(en.monster), count: en.count, ...(en.arrivesRound ? { arrives_round: en.arrivesRound } : {}) }));
const mapSurrender = (sceneId, s) => s && { ref: monsterId.get(s.monster), hp_fraction: s.hpFraction, next: target(sceneId, s.goto) };
// Boss and terrain blocks: camelCase studio fields -> the runtime's $defs/boss and $defs/terrain.
const snake = (k) => k.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`);
const ACTION_KEYS = ['id', 'name', 'bark', 'cost', 'save', 'dc', 'damage', 'damageType', 'halfOnSave', 'condition', 'rounds', 'targets', 'kind', 'amount', 'hazard', 'active'];
function mapBossAction(a, mon) {
  const out = {};
  for (const k of ACTION_KEYS) if (a[k] !== undefined) out[snake(k)] = a[k];
  if (a.attack) {
    const i = mon.attacks.findIndex((x) => x.name === a.attack);
    if (i < 0) throw new Error(`boss action ${a.id}: attack "${a.attack}" not in ${mon.id}`);
    out.attack = mapAttacks(mon.attacks, monsterId.get(mon.id))[i].id;
  }
  return out;
}
function mapBoss(b) {
  if (!b) return undefined;
  const mon = monsters.find((m) => m.id === b.monster);
  if (!mon) throw new Error(`boss monster ${b.monster} unknown`);
  const out = { ref: monsterId.get(b.monster) };
  if (b.introBark) out.intro_bark = b.introBark;
  if (b.phases?.length) {
    out.phases = b.phases.map((ph) => ({
      id: ph.id,
      ...(ph.name ? { name: ph.name } : {}),
      ...(ph.atHpFraction !== undefined ? { at_hp_fraction: ph.atHpFraction } : { at_round: ph.atRound }),
      bark: ph.bark,
      effects: (ph.effects ?? []).map((fx) => {
        const o = {};
        for (const [k, v] of Object.entries(fx)) o[k === 'monster' ? 'ref' : snake(k)] = k === 'monster' ? monsterId.get(v) : v;
        return o;
      }),
    }));
  }
  if (b.legendary) out.legendary = { per_round: b.legendary.perRound, actions: b.legendary.actions.map((a) => mapBossAction(a, mon)) };
  if (b.lair) out.lair = { actions: b.lair.actions.map((a) => mapBossAction(a, mon)) };
  return out;
}
const TERRAIN_KEYS = ['id', 'kind', 'name', 'active', 'damage', 'damageType', 'save', 'dc', 'grade', 'side'];
function mapTerrain(list) {
  const out = (list ?? []).filter((t) => t.kind).map((t) => Object.fromEntries(TERRAIN_KEYS.filter((k) => t[k] !== undefined).map((k) => [snake(k), t[k]])));
  return out.length ? out : undefined;
}
const encounterScene = new Map(scenes.flatMap((s) => s.nodes.filter((n) => n.encounter).map((n) => [n.encounter.id, s.id])));
const encountersOut = encounters.map((e) => {
  const sceneId = encounterScene.get(e.id);
  const roster = e.runtime?.enemies ?? e.enemies;
  const out = {
    id: e.id,
    name: e.title,
    difficulty: e.budget.target,
    xp: e.rewards?.xp ?? 0,
    monsters: roster.map((en) => ({ ref: monsterId.get(en.monster), count: en.count })),
    rewards: mapEffects(e.rewards?.effects, refs0),
    ...(e.rewards?.loot ? { loot: e.rewards.loot } : {}),
    rules_refs: [...new Set((e.tutorialSteps ?? []).map((s) => s.codex).filter(Boolean))],
  };
  // Forward-compatible extension: the staged design (waves, surrender, companion variants) for when the runtime supports it.
  out.staged = {
    monsters: mapEnemies(e.enemies),
    ...(e.surrender ? { surrender: mapSurrender(sceneId, e.surrender) } : {}),
    ...(e.variants?.length ? { variants: e.variants.map((v) => ({ id: v.id, requires: mapConditions(v.when), monsters: mapEnemies(v.enemies ?? e.enemies), ...(v.surrender ? { surrender: mapSurrender(sceneId, v.surrender) } : {}), ...(v.boss ? { boss: mapBoss(v.boss) } : {}), ...(v.terrain ? { terrain: mapTerrain(v.terrain) ?? [] } : {}) })) } : {}),
  };
  const boss = mapBoss(e.boss);
  const terrain = mapTerrain(e.terrain);
  if (boss) out.boss = boss;
  if (terrain) out.terrain = terrain;
  return out;
});

// ---------- rules entries ----------
const rulesOut = codex.entries
  .filter((e) => !e.runtime)
  .map((e) => ({ id: e.id, title: e.title, category: e.source === 'srd-5.1' ? 'srd' : 'house', source: e.source === 'srd-5.1' ? 'srd5.1' : studio.title, body: e.text, license: e.source === 'srd-5.1' ? 'CC-BY-4.0' : 'pack' }));

// ---------- chapter + manifest ----------
const entry = nid(studio.entry.scene, studio.entry.node);
// ---------- journal (quest log, bond lines, ending titles) ----------
// Journal conditions are Studio conditions plus { seen: 'scene:node' }, { flag, ne }, { anyOf: [...] } and { not: {...} }.
const journalSeen = [];
function mapJournalCondition(c) {
  if ('seen' in c) {
    const node = target(studio.entry.scene, c.seen);
    journalSeen.push(node);
    return [{ kind: 'seen', node }];
  }
  if ('anyOf' in c) return [{ kind: 'any', of: c.anyOf.flatMap(mapJournalCondition) }];
  if ('not' in c) return [negate(mapJournalCondition(c.not))];
  if ('flag' in c && 'ne' in c) return [{ kind: 'not', of: { kind: 'flag', flag: c.flag, value: c.ne } }];
  return mapCondition(c);
}
const journalConds = (list = []) => list.flatMap(mapJournalCondition);
const withConds = (obj, keys) => Object.fromEntries(Object.entries(obj).map(([k, v]) => [keys[k] ?? k, keys[k] ? journalConds(v) : v]));
const QUEST_KEYS = { showIf: 'show_if', doneIf: 'done_if', failedIf: 'failed_if' };
function mapJournal(j) {
  const out = {};
  if (j.quests) out.quests = j.quests.map((q) => ({ ...withConds(q, QUEST_KEYS), ...(q.steps ? { steps: q.steps.map((st) => withConds(st, QUEST_KEYS)) } : {}) }));
  if (j.bonds) {
    out.bonds = {};
    for (const [cid, lines] of Object.entries(j.bonds)) {
      if (!charIds.has(cid)) errors.push(`journal: bond lines for unknown character ${cid}`);
      out.bonds[cid] = lines.map((b) => withConds(b, { requires: 'requires' }));
    }
  }
  if (j.endings) out.endings = j.endings;
  return out;
}
const journal = F.journal ? mapJournal(read(F.journal)) : null;

const wrapEnds = nodesOut.filter((n) => n.type === 'end' && (n.tags ?? []).includes('chapter_complete'));
const wrapNode = wrapEnds.at(-1)?.id;
const chapter = {
  id: CH.id,
  title: studio.title,
  entry_node: entry,
  ...(wrapNode ? { wrap_node: wrapNode } : {}),
  ...(CH.endingFlag ? { ending_flag: CH.endingFlag } : {}),
  ...(journal ? { journal } : {}),
  map: {
    ...CH.map,
    hotspots: CH.map.hotspots.map((h) => {
      const n = target(studio.entry.scene, h.node);
      const { requiresSeen, ...rest } = { ...h, node: n, requires: [...(h.requiresSeen ? [{ kind: 'seen', node: n }] : []), ...mapConditions(h.requires)] };
      return rest;
    }),
  },
};
const startFlags = Object.fromEntries([...chain.flags, ...beats.flags].map((f) => [f.id, f.default ?? false]));
const pcChar = characters.find((c) => c.kind === 'pc');
if (pcChar.bloodline) startFlags[`bloodline_${pcChar.bloodline.id}`] = !!pcChar.bloodline.enabled;
const manifest = {
  schema_version: '0.1.0',
  id: studio.id,
  version: studio.version,
  title: studio.title,
  description: studio.description,
  adult_only: true,
  ...(studio.flow ? { flow: studio.flow } : {}),
  ...(studio.campaign ? { campaign: studio.campaign } : {}),
  language: studio.locale,
  authors: studio.authors ?? ['ero-game (Studio export)'],
  license: { content: 'pack', srd: 'CC-BY-4.0 (SRD 5.1) - see ATTRIBUTION.md' },
  entry: { chapter: chapter.id },
  start: { pc: pcChar.id, party: characters.filter((c) => c.startsInParty).map((c) => c.id), inventory: {}, gold: pcChar.resources?.gold ?? 0, flags: startFlags, alignment: { good_evil: 0, law_chaos: 0 }, ...(studio.continues ? { carry: { from_pack: studio.continues.pack, flags: chain.flags.map((f) => f.id), characters: chain.characters.map((c) => c.data.id) } } : {}) },
  moral_die: '1d6',
  moral_tables: { default: moralSpec.table },
  factions: CH.factions.map(({ role, ...f }) => f),
  content: ['characters.json', 'chapters.json', 'nodes.json', 'encounters.json', 'items.json', 'rules.json'],
};

// ---------- cross-checks ----------
const nodeIds = new Set(nodesOut.map((n) => n.id));
if (nodeIds.size !== nodesOut.length) errors.push('duplicate runtime node ids');
const visitNext = (where, o) => {
  if (o?.next && !nodeIds.has(o.next)) errors.push(`${where}: next ${o.next} missing`);
  for (const [k, b] of Object.entries(o?.moral_branches ?? {})) visitNext(`${where}.${k}`, b);
};
const itemUse = (i) => ({
  ...(i.use.action ? { action: i.use.action } : {}),
  ...(i.use.heal ? { heal: i.use.heal } : {}),
  ...(i.use.modifiers?.length ? { modifiers: i.use.modifiers.flatMap((m) => mapEffect({ op: 'modifier', ...m }, null)).filter((x) => x.kind === 'modifier').map((x) => x.modifier) } : {}),
});
const gearCatalog = JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/gear.json'), 'utf8')).items;
const itemIds = new Set([...items.map((i) => i.id), ...gearCatalog.map((i) => i.id)]);
const scanLoot = (where, loot) => {
  for (const l of loot?.items ?? []) if (!itemIds.has(l.item)) errors.push(`${where}: loot item ${l.item} not in items.json or the gear catalog`);
};
const scanEffects = (where, list = []) => {
  for (const e of list) if (e.kind === 'item' && !itemIds.has(e.item)) errors.push(`${where}: item ${e.item} not in items.json`);
  for (const e of list) for (const id of Object.keys(e.kind === 'reward' ? e.items ?? {} : {})) if (!itemIds.has(id)) errors.push(`${where}: reward item ${id} not in items.json`);
  for (const e of list) if (e.kind === 'reward' || e.kind === 'loot') scanLoot(where, e.kind === 'loot' ? e : e.loot);
};
const SHOP_FACTION = { town: TOWN, underworld: UNDERWORLD };
const itemsOut = items.map((i) => {
  const out = { id: i.id, name: i.name, description: i.description, value: i.value ?? 0, ...(i.use ? { use: itemUse(i) } : {}) };
  if (i.sellable !== undefined) out.sellable = i.sellable;
  if (i.requires?.length) out.requires = mapConditions(i.requires);
  if (i.lockedText) out.locked_text = i.lockedText;
  for (const [k, v] of [['slot', i.slot], ['tier', i.tier], ['mods', i.mods], ['aligned', i.aligned], ['two_handed', i.twoHanded]]) if (v !== undefined) out[k] = v;
  if (i.equipRequires?.length) out.equip_requires = mapConditions(i.equipRequires);
  if (i.onEquip?.length) out.on_equip = mapEffects(i.onEquip, refs0);
  return out;
});
const shopsOut = (itemsDoc.shops ?? []).map((s) => {
  const out = { id: s.id, name: s.name };
  if (s.keeper) out.keeper = s.keeper;
  if (s.faction) out.faction = SHOP_FACTION[s.faction] ?? s.faction;
  if (s.prefers) out.prefers = s.prefers;
  if (s.markup !== undefined) out.markup = s.markup;
  if (s.sellRate !== undefined) out.sell_rate = s.sellRate;
  if (s.buys !== undefined) out.buys = s.buys;
  if (s.tier !== undefined) out.tier = s.tier;
  out.stock = s.stock.map((st) => {
    const e = { item: st.item };
    if (st.count !== undefined) e.count = st.count;
    if (st.price !== undefined) e.price = st.price;
    if (st.requires?.length) e.requires = mapConditions(st.requires);
    if (st.lockedText) e.locked_text = st.lockedText;
    if (st.hidden) e.hidden_if_locked = true;
    if (!itemIds.has(st.item)) errors.push(`shop ${s.id}: stock item ${st.item} not in items.json`);
    return e;
  });
  return out;
});
const shopIds = new Set(shopsOut.map((s) => s.id));
for (const n of nodesOut) if (n.type === 'shop' && !shopIds.has(n.shop)) errors.push(`${n.id}: shop ${n.shop} not in items.json shops`);
for (const n of nodesOut) {
  visitNext(n.id, n);
  scanEffects(n.id, n.effects);
  scanEffects(n.id, n.afterglow);
  for (const ch of n.choices ?? []) {
    visitNext(`${n.id}.${ch.id ?? ch.text}`, ch);
    visitNext(`${n.id}.${ch.id}.on_success`, ch.on_success);
    visitNext(`${n.id}.${ch.id}.on_failure`, ch.on_failure);
    scanEffects(n.id, ch.effects);
  }
  visitNext(`${n.id}.on_victory`, n.on_victory);
  visitNext(`${n.id}.on_defeat`, n.on_defeat);
  if (n.id.length > 96) warnings.push(`${n.id}: long id`);
}
for (const e of encountersOut) scanEffects(e.id, e.rewards);
if (!nodeIds.has(entry)) errors.push(`entry ${entry} missing`);
for (const n of journalSeen) if (!nodeIds.has(n)) errors.push(`journal: seen node ${n} does not exist`);

// Locked rule: every player-visible string is Simplified Chinese. Dice notation (1d6, d20) is the only Latin allowed.
const VISIBLE = new Set(['text', 'name', 'title', 'label', 'description', 'body', 'bio', 'lean_label', 'locked_text', 'bark', 'intro_bark']);
const latin = (s) => (s.match(/[A-Za-z0-9]+/g) ?? []).filter((w) => /[A-Za-z]/.test(w) && !/^\d*d\d+$/i.test(w));
const scanVisible = (where, o) => {
  if (Array.isArray(o)) return o.forEach((v, i) => scanVisible(`${where}[${i}]`, v));
  if (!o || typeof o !== 'object') return;
  for (const [k, v] of Object.entries(o)) {
    if (VISIBLE.has(k) && typeof v === 'string') {
      const words = latin(v);
      if (words.length) errors.push(`${where}.${k}: player-visible English "${words.slice(0, 4).join(' ')}" (text must be zh-CN)`);
    } else scanVisible(`${where}.${k}`, v);
  }
};
for (const [where, data] of Object.entries({ nodes: nodesOut, characters: [...charsOut, ...monstersOut], encounters: encountersOut, items: itemsOut, shops: shopsOut, rules: rulesOut, chapter, factions: manifest.factions, manifest: { title: manifest.title, description: manifest.description } })) scanVisible(where, data);

if (errors.length) {
  for (const e of errors) console.error(`error: ${e}`);
  process.exit(1);
}

const files = {
  'manifest.json': manifest,
  'characters.json': { characters: [...charsOut, ...monstersOut] },
  'chapters.json': { chapters: [chapter] },
  'nodes.json': { nodes: nodesOut },
  'encounters.json': { encounters: encountersOut },
  'items.json': { items: itemsOut, ...(shopsOut.length ? { shops: shopsOut } : {}) },
  'rules.json': { rules_entries: rulesOut },
};
let stale = 0;
for (const [name, data] of Object.entries(files)) {
  const p = join(outDir, name);
  // nodes.json is the bulk of the Web build's index.pck (40 MiB budget), so it ships unindented.
  const text = `${JSON.stringify(data, null, name === 'nodes.json' ? undefined : 1)}\n`;
  if (CHECK) {
    if (!existsSync(p) || readFileSync(p, 'utf8') !== text) {
      console.error(`stale: ${relative(process.cwd(), p)} (run node tools/pack-export/export.mjs)`);
      stale++;
    }
  } else writeFileSync(p, text);
}
for (const w of warnings) console.warn(`warning: ${w}`);
const intimate = nodesOut.filter((n) => n.type === 'intimate').length;
console.log(`${CHECK ? 'checked' : 'exported'} ${studio.id}: ${nodesOut.length} runtime nodes (${intimate} intimate), ${charsOut.length + monstersOut.length} characters, ${encountersOut.length} encounters, ${rulesOut.length} rules entries -> ${relative(process.cwd(), outDir)}`);
if (stale) process.exit(1);
