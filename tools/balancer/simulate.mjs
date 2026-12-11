#!/usr/bin/env node
// Monte Carlo encounter balancer (plan §4.5).
// Usage:
//   node tools/balancer/simulate.mjs packs/chapter01-tavern [--trials 5000] [--seed 1] [--check] [--report path.md] [--json path.json]
//   node tools/balancer/simulate.mjs packs/chapter01-tavern --class-builds [--trials 1000] [--check] [--report path.md]
// Scenarios live in <pack>/balance/scenarios.json. --check exits 1 if any gated scenario misses its encounter's balanceTargets
// (or, with --class-builds, if a class build, pick option or track falls outside the class-build ranges below).
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join, resolve, dirname } from 'node:path';
import { loadChain, mergeCharacters } from '../pack-common/chain.mjs';
import * as builds from './class-builds.mjs';

const args = process.argv.slice(2);
const opt = (name, dflt) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : dflt;
};
const VALUE_FLAGS = new Set(['--trials', '--seed', '--report', '--json']);
const packDir = resolve(args.find((a, i) => !a.startsWith('--') && !VALUE_FLAGS.has(args[i - 1])) ?? 'packs/ch01_elven_border_tavern/studio');
const TRIALS = Number(opt('trials', args.includes('--class-builds') ? 1000 : 5000));
const SEED = Number(opt('seed', 1));
const CHECK = args.includes('--check');

const readJson = (rel) => JSON.parse(readFileSync(join(packDir, rel), 'utf8'));
const manifest = readJson('manifest.json');
const rules = readJson(manifest.files.rules);
const characters = Object.fromEntries(mergeCharacters(manifest.files.characters.map((f) => readJson(f)), loadChain(packDir, manifest).characters.map((c) => c.data)).map((c) => [c.id, c]));
const monsters = Object.fromEntries(readJson(manifest.files.monsters).monsters.map((m) => [m.id, m]));
const encounters = Object.fromEntries(manifest.files.encounters.map((f) => readJson(f)).map((e) => [e.id, e]));
const scenarioFile = readJson('balance/scenarios.json');
const SPELLS = Object.fromEntries(JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/srd/spells.json'), 'utf8')).spells.map((sp) => [sp.id, sp]));

// ---------- rng ----------
function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
let rand = mulberry32(SEED);
const d = (n) => 1 + Math.floor(rand() * n);
function parseDice(expr) {
  const m = /^(\d+)d(\d+)([+-]\d+)?$/.exec(expr);
  if (!m) return { n: 0, s: 0, b: Number(expr) };
  return { n: Number(m[1]), s: Number(m[2]), b: Number(m[3] ?? 0) };
}
function rollDice(expr, crit = false) {
  const { n, s, b } = parseDice(expr);
  let t = b;
  for (let i = 0; i < (crit ? 2 * n : n); i++) t += d(s);
  return Math.max(0, t);
}
const mod = (score) => Math.floor((score - 10) / 2);

// ---------- XP budget heuristic (standard 5e table, levels 1-5) ----------
const THRESHOLDS = { 1: [25, 50, 75, 100], 2: [50, 100, 150, 200], 3: [75, 150, 225, 400], 4: [125, 250, 375, 500], 5: [250, 500, 750, 1100] };
function multiplier(count, partySize) {
  const steps = [1, 1.5, 2, 2.5, 3, 4];
  let idx = count <= 1 ? 0 : count === 2 ? 1 : count <= 6 ? 2 : count <= 10 ? 3 : count <= 14 ? 4 : 5;
  if (partySize < 3) idx = Math.min(idx + 1, steps.length - 1);
  if (partySize > 5) idx = Math.max(idx - 1, 0);
  return steps[idx];
}
function xpBudget(enc, partySize) {
  const list = enc.enemies.flatMap((e) => Array(e.count).fill(monsters[e.monster]));
  const raw = list.reduce((s, m) => s + m.xp, 0);
  const adjusted = raw * multiplier(list.length, partySize);
  const [easy, medium, hard, deadly] = THRESHOLDS[enc.budget.partyLevel].map((t) => t * partySize);
  const rating = adjusted >= deadly ? 'deadly' : adjusted >= hard ? 'hard' : adjusted >= medium ? 'medium' : adjusted >= easy ? 'easy' : 'trivial';
  return { raw, adjusted, rating, thresholds: { easy, medium, hard, deadly } };
}

// ---------- combatant construction ----------
function staminaEffects(stamina) {
  let attack = 0;
  let exhaustion = 0;
  for (const t of rules.stamina.thresholds) {
    if (stamina <= t.lte) {
      attack += t.attack ?? 0;
      exhaustion += t.exhaustion ?? 0;
    }
  }
  return { attack, exhaustion };
}

// Runtime mode mirrors today's Godot combat (runtime/scripts/core/combat.gd): no waves, surrender,
// multiattack, rage or relentless endurance; monsters pick the best-average attack and a random target.
// Both modes model boss phases, legendary/lair actions, terrain (fire, deep water, cover) and monster spells.
function fromCharacter(c, scenario, who, rt = false) {
  const mods = (scenario.modifiers ?? []).filter((m) => m.who === who || m.who === 'party');
  const sum = (applies) => mods.filter((m) => m.applies === applies && (m.mode ?? 'bonus') === 'bonus').reduce((s, m) => s + (m.value ?? 0), 0);
  const stamina = scenario.stamina?.[who] ?? c.resources?.stamina ?? 100;
  const st = staminaEffects(stamina);
  const prefersRanged = !!c.combat?.preferRanged;
  const attack = c.attacks.find((a) => !!a.ranged === prefersRanged) ?? c.attacks[0];
  return {
    id: c.id,
    side: 'party',
    ac: c.ac + sum('ac'),
    maxHp: c.hp,
    hp: c.hp,
    tempHp: sum('temp_hp'),
    initMod: mod(c.abilities.dex) + sum('initiative'),
    attacks: [{ ...attack, toHit: attack.toHit + sum('attack') + st.attack }],
    damageBonus: sum('damage'),
    advantage: mods.some((m) => m.applies === 'attack' && m.mode === 'advantage'),
    disadvantage: mods.some((m) => m.applies === 'attack' && m.mode === 'disadvantage'),
    multiattack: 1,
    ranged: prefersRanged,
    secondWind: c.combat?.secondWind ? { dice: c.combat.secondWind, uses: c.combat.secondWindUses ?? 1 } : null,
    rage: !rt && c.combat?.rage ? { ...c.combat.rage, active: false } : null,
    relentless: !rt && !!c.combat?.relentlessEndurance,
    traits: [],
    abilities: c.abilities,
    saves: c.saves ?? [],
    prof: c.proficiencyBonus ?? 2,
    role: c.role,
    down: false,
    dead: false,
    deathSaves: { s: 0, f: 0 },
    everDown: false,
  };
}

const avgDice = (expr) => {
  const m = /^(\d+)d(\d+)([+-]\d+)?$/.exec(expr.replace(/\s+/g, ''));
  return m ? (Number(m[1]) * (Number(m[2]) + 1)) / 2 + Number(m[3] ?? 0) : 0;
};
function fromMonster(m, label, arrivesRound, rt = false) {
  const castMod = m.spellcastingAbility ? mod(m.abilities[m.spellcastingAbility]) : 0;
  const attack = rt ? m.attacks.reduce((a, b) => (avgDice(b.damage) > avgDice(a.damage) ? b : a)) : (m.attacks.find((a) => !a.ranged) ?? m.attacks[0]);
  return {
    id: `${m.id}`,
    label,
    side: 'enemy',
    ac: m.ac,
    maxHp: m.hp,
    hp: m.hp,
    tempHp: 0,
    initMod: mod(m.abilities.dex),
    attacks: [attack],
    damageBonus: 0,
    multiattack: rt ? 1 : (m.multiattack ?? 1),
    traits: m.traits ?? [],
    ranged: !!attack.ranged,
    abilities: m.abilities,
    saves: m.saves ?? [],
    prof: 2,
    spells: (m.spells ?? []).map((id) => SPELLS[id]).filter(Boolean),
    slots: { ...(m.spellSlots ?? {}) },
    castMod,
    spellDc: 8 + 2 + castMod,
    spellAttack: 2 + castMod,
    arrivesRound: arrivesRound ?? 1,
    down: false,
    dead: false,
    xp: m.xp,
  };
}

// ---------- conditions, saves, terrain, spells, boss (mirrors combat.gd / monster_spells.gd) ----------
const INCAPACITATING = new Set(['paralyzed', 'stunned', 'incapacitated', 'petrified', 'unconscious']);
const ATTACK_DISADV = new Set(['blinded', 'restrained', 'poisoned', 'frightened', 'prone']);
const saveBonus = (c, ability) => mod(c.abilities?.[ability] ?? 10) + (c.saves?.includes(ability) ? c.prof ?? 2 : 0);
function coverOf(field, c) {
  if (!c.ranged) return 0;
  let best = 0;
  for (const t of field.terrain) {
    if (t.kind !== 'cover' || !t.active) continue;
    const side = t.side ?? 'both';
    if (side === 'both' || (side === 'party') === (c.side === 'party')) best = Math.max(best, t.grade === 'three_quarters' ? 5 : 2);
  }
  return best;
}
const hazard = (field, kind) => field.terrain.find((t) => t.kind === kind && t.active);
function rollSave(field, c, ability, dc, ignoresCover = false) {
  const cov = ability === 'dex' && !ignoresCover ? coverOf(field, c) : 0;
  return d(20) + saveBonus(c, ability) + cov >= dc;
}
function addCondition(c, cond) {
  if (c.down || c.dead) return;
  c.cond = cond;
}
function attackMode(attacker, target, adv0, dis0) {
  let adv = adv0;
  let dis = dis0;
  if (attacker.cond && ATTACK_DISADV.has(attacker.cond.kind)) dis = true;
  if (target.cond && (INCAPACITATING.has(target.cond.kind) || target.cond.kind === 'restrained')) adv = true;
  return { adv, dis };
}
// One attack roll against `target`, with cover vs ranged and auto-crits on paralyzed targets in melee.
function strike(field, attacker, target, atk, { adv = false, dis = false, toHitBonus = 0, damageBonus = 0, hitDice = [] } = {}) {
  const m = attackMode(attacker, target, adv, dis);
  const r = rollAttack(m.adv, m.dis);
  const ac = target.ac + (atk.ranged ? coverOf(field, target) : 0);
  const bless = attacker.blessedBy && !attacker.blessedBy.down && !attacker.blessedBy.dead ? d(4) : 0;
  const hit = r === 20 || (r !== 1 && r + atk.toHit + toHitBonus + bless >= ac);
  if (!hit) return 0;
  const crit = r === 20 || (!atk.ranged && target.cond && INCAPACITATING.has(target.cond.kind));
  const before = target.hp + target.tempHp;
  let extra = 0;
  for (const h of hitDice) {
    if (h.uses <= 0) continue;
    extra += rollDice(h.die, crit);
    h.uses -= 1;
  }
  applyDamage(target, rollDice(atk.damage, crit) + damageBonus + extra, atk.damageType);
  return Math.max(0, before - (target.hp + target.tempHp));
}
// Start of a creature's turn: climbing out of deep water or being incapacitated uses it up.
function turnLost(field, c) {
  if (c.inWater) {
    if (d(20) + mod(c.abilities?.str ?? 10) >= (hazard(field, 'deep_water')?.dc ?? 10)) c.inWater = false;
    return true;
  }
  if (c.cond?.caster && (c.cond.caster.down || c.cond.caster.dead)) c.cond = null;
  return !!(c.cond && INCAPACITATING.has(c.cond.kind));
}
function endTurn(field, c) {
  if (!c.cond) return;
  if (c.cond.save && rollSave(field, c, c.cond.save, c.cond.dc)) c.cond = null;
  else if (c.cond.rounds !== undefined && --c.cond.rounds <= 0) c.cond = null;
}
// Shove an engaged foe into active deep water or fire about a third of the time when Athletics clearly favours it.
function hazardShove(field, actor, target) {
  const water = hazard(field, 'deep_water');
  const fire = hazard(field, 'fire');
  if ((!water && !fire) || target.ranged || target.inWater || actor.ranged) return false;
  const mine = mod(actor.abilities?.str ?? 10);
  const theirs = Math.max(mod(target.abilities?.str ?? 10), mod(target.abilities?.dex ?? 10));
  if (mine - theirs < 2 || rand() >= 1 / 3) return false;
  if (d(20) + mine >= d(20) + theirs) {
    if (water) target.inWater = true;
    else {
      addCondition(target, { kind: 'prone', rounds: 1 });
      applyDamage(target, rollDice(fire.damage ?? '1d6'), fire.damageType ?? 'fire');
    }
  }
  return true;
}
function fireTick(field, fighters, round) {
  const fire = hazard(field, 'fire');
  if (!fire || round <= 1) return;
  const present = fighters.filter((c) => !c.down && !c.dead && !c.inWater && (c.side === 'party' || c.arrivesRound <= round));
  const melee = (side) => present.some((c) => c.side === side && !c.ranged);
  for (const c of present) {
    if (c.ranged || !melee(c.side === 'party' ? 'enemy' : 'party')) continue;
    if (!rollSave(field, c, fire.save ?? 'dex', fire.dc ?? 12)) applyDamage(c, rollDice(fire.damage ?? '1d6'), fire.damageType ?? 'fire');
  }
}
const failChance = (field, t, ability, dc) => Math.min(0.95, Math.max(0.05, (dc - saveBonus(t, ability) - (ability === 'dex' ? coverOf(field, t) : 0) - 1) / 20));
const spellDice = (sp, caster) => (sp.heal ?? sp.damage ?? '0').replace('mod', String(caster.castMod)).replace(/\+-/, '-');
// Class features that work like spells (limited uses per rest, no slot) carry `uses`.
const hasSlot = (c, sp) => (sp.uses !== undefined ? sp.uses > 0 : sp.level === 0 || Object.entries(c.slots).some(([lvl, n]) => Number(lvl) >= sp.level && n > 0));
function spendSlot(c, sp) {
  if (sp.uses !== undefined) {
    sp.uses -= 1;
    return;
  }
  if (sp.level === 0) return;
  const lvl = Object.keys(c.slots).map(Number).filter((l) => l >= sp.level && c.slots[l] > 0).sort((a, b) => a - b)[0];
  c.slots[lvl] -= 1;
}
const weaponEv = (actor, t) => {
  const atk = actor.attacks[0];
  const p = Math.min(0.95, Math.max(0.05, (21 + atk.toHit - t.ac) / 20));
  const onHit = atk.weapon ? (actor.hitDice ?? []).reduce((s, h) => s + (h.uses > 0 ? avgDice(h.die) : 0), 0) : 0;
  return p * (avgDice(atk.damage) + (atk.damageBonus ?? 0) + onHit) * actor.multiattack;
};
// Hostile caster turn: heal an ally under 40%, open with a buff, control by threat x fail chance, else
// the best damage spell when it beats the weapon (no leveled slots on targets the weapon will finish).
function castSpell(field, actor, allies, foes, round, settings) {
  const usable = actor.spells.filter((sp) => hasSlot(actor, sp));
  if (!usable.length) return false;
  const heal = usable.find((sp) => sp.effect === 'heal');
  const hurt = allies.filter((a) => a.hp < a.maxHp * 0.4).sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
  if (heal && hurt) {
    hurt.hp = Math.min(hurt.maxHp, hurt.hp + rollDice(spellDice(heal, actor)));
    spendSlot(actor, heal);
    return true;
  }
  const buff = usable.find((sp) => sp.effect === 'buff' && sp.modifiers?.some((m) => m.key === 'attack'));
  if (buff && round <= 2 && !actor.concentrating && allies.length >= 2) {
    for (const a of allies.slice(0, buff.targets ?? 3)) a.blessedBy = actor;
    actor.concentrating = true;
    spendSlot(actor, buff);
    return true;
  }
  const control = usable.find((sp) => sp.effect === 'save_condition');
  if (control && !actor.concentrating) {
    let best = null;
    let bestScore = 0;
    for (const t of foes) {
      if (t.cond?.kind === control.condition) continue;
      const score = (avgDice(t.attacks[0]?.damage ?? '1') + 1) * failChance(field, t, control.save, actor.spellDc);
      if (score > bestScore) [best, bestScore] = [t, score];
    }
    if (best && bestScore >= 0.5) {
      spendSlot(actor, control);
      actor.concentrating = true;
      if (!rollSave(field, best, control.save, actor.spellDc)) addCondition(best, { kind: control.condition, save: control.repeat_save ? control.save : undefined, dc: actor.spellDc, rounds: control.rounds, caster: actor });
      return true;
    }
  }
  const t = pickEnemyTarget(foes, settings);
  if (!t) return false;
  const plain = weaponEv(actor, t);
  let pick = null;
  let pickEv = plain;
  for (const sp of usable) {
    if (sp.level > 0 && t.hp <= plain * 1.5) continue;
    const avg = avgDice(spellDice(sp, actor));
    let ev = 0;
    if (sp.effect === 'attack') ev = Math.min(0.95, Math.max(0.05, (21 + actor.spellAttack - t.ac - coverOf(field, t)) / 20)) * avg;
    else if (sp.effect === 'save_damage') {
      const f = failChance(field, t, sp.save, actor.spellDc);
      ev = (f + (sp.half_on_save ? (1 - f) / 2 : 0)) * avg * Math.min(sp.targets ?? 1, foes.length);
    } else if (sp.effect === 'auto_damage') ev = (sp.darts ?? 1) * avg;
    if (ev > pickEv) [pick, pickEv] = [sp, ev];
  }
  if (!pick) return false;
  spendSlot(actor, pick);
  const avg = spellDice(pick, actor);
  if (pick.effect === 'attack') strike(field, actor, t, { toHit: actor.spellAttack, damage: avg, damageType: pick.damage_type, ranged: true });
  else if (pick.effect === 'auto_damage') applyDamage(t, Array.from({ length: pick.darts ?? 1 }, () => rollDice(avg)).reduce((a, b) => a + b, 0), pick.damage_type);
  else {
    for (const v of [t, ...foes.filter((f) => f !== t)].slice(0, pick.targets ?? 1)) {
      const dmg = rollDice(avg);
      if (!rollSave(field, v, pick.save, actor.spellDc, pick.ignores_cover)) applyDamage(v, dmg, pick.damage_type);
      else if (pick.half_on_save) applyDamage(v, Math.floor(dmg / 2), pick.damage_type);
    }
  }
  return true;
}
function bossAction(field, act, party, settings) {
  const b = field.boss;
  if (act.hazard) for (const t of field.terrain) if (t.id === act.hazard) t.active = act.active ?? true;
  if (act.attack) {
    const atk = monsters[b.id].attacks.find((x) => x.name === act.attack);
    const t = pickEnemyTarget(party, settings);
    if (atk && t) field.pcDamage(t, strike(field, b, t, atk, { adv: b.bossAdv, toHitBonus: b.toHitBonus ?? 0, damageBonus: b.damageBonus }));
  } else if (act.save) {
    const up = standing(party);
    const n = act.targets === 'all' ? up.length : Math.min(act.targets ?? 1, up.length);
    const pool = [...up];
    for (let i = 0; i < n; i++) {
      const t = pool.splice(Math.floor(rand() * pool.length), 1)[0];
      const ok = rollSave(field, t, act.save, act.dc ?? 12);
      if (act.damage && (!ok || act.halfOnSave)) {
        const before = t.hp + t.tempHp;
        applyDamage(t, ok ? Math.floor(rollDice(act.damage) / 2) : rollDice(act.damage), act.damageType);
        field.pcDamage(t, Math.max(0, before - (t.hp + t.tempHp)));
      }
      if (act.condition && !ok) {
        if (act.condition === 'in_water') t.inWater = true;
        else addCondition(t, { kind: act.condition, ...(act.rounds ? { rounds: act.rounds } : { save: act.save, dc: act.dc ?? 12 }) });
      }
    }
  } else if (act.kind === 'heal') b.hp = Math.min(b.maxHp, b.hp + rollDice(act.amount ?? '1d6'));
}
function checkPhases(field, enemies, order, round, rt) {
  const b = field.boss;
  if (!b || b.down || b.dead || b.arrivesRound > round) return;
  (field.def.phases ?? []).forEach((ph, i) => {
    if (field.phasesDone.has(i)) return;
    const due = ph.atHpFraction !== undefined ? b.hp <= b.maxHp * ph.atHpFraction : round >= ph.atRound;
    if (!due) return;
    field.phasesDone.add(i);
    for (const fx of ph.effects ?? []) {
      if (fx.kind === 'modifier') {
        if (fx.key === 'ac') b.ac += fx.value ?? 0;
        else if (fx.key === 'damage') b.damageBonus += fx.value ?? 0;
        else if (fx.key === 'attack' && fx.mode === 'advantage') b.bossAdv = true;
        else if (fx.key === 'attack') b.toHitBonus = (b.toHitBonus ?? 0) + (fx.value ?? 0);
      } else if (fx.kind === 'heal') b.hp = Math.min(b.maxHp, b.hp + rollDice(fx.amount ?? '1d6'));
      else if (fx.kind === 'summon') {
        for (let k = 0; k < (fx.count ?? 1); k++) {
          const s = fromMonster(monsters[fx.monster], fx.monster, round, rt);
          s.init = d(20) + s.initMod;
          enemies.push(s);
          order.push(s);
        }
      } else if (fx.kind === 'hazard') {
        for (const t of field.terrain) if (t.id === fx.hazard) t.active = fx.active ?? true;
      } else if (fx.kind === 'legendary') field.legendaryMax = field.legendaryPts = fx.perRound ?? 1;
      else if (fx.kind === 'cleanse') b.cond = null;
    }
  });
}

// ---------- combat ----------
function rollAttack(adv, dis) {
  const a = d(20);
  if (adv && !dis) return Math.max(a, d(20));
  if (dis && !adv) return Math.min(a, d(20));
  return a;
}

function applyDamage(target, amount, type) {
  if (target.rage?.active && target.rage.resist.includes(type)) amount = Math.floor(amount / 2);
  const absorbed = Math.min(target.tempHp, amount);
  target.tempHp -= absorbed;
  amount -= absorbed;
  if (target.down && target.side === 'party') {
    if (amount > 0) target.deathSaves.f += 1;
    if (target.deathSaves.f >= 3) target.dead = true;
    return;
  }
  target.hp -= amount;
  if (target.hp <= 0) {
    if (target.side === 'party' && target.relentless) {
      target.relentless = false;
      target.hp = 1;
      return;
    }
    if (target.side === 'party' && -target.hp >= target.maxHp) {
      target.hp = 0;
      target.down = target.everDown = target.dead = true;
      return;
    }
    target.hp = 0;
    target.down = true;
    if (target.side === 'party') target.everDown = true;
  }
}

function standing(list) {
  return list.filter((c) => !c.down && !c.dead);
}

function pickEnemyTarget(party, settings) {
  const up = standing(party);
  if (!up.length) return null;
  if (settings.runtime) return up[Math.floor(rand() * up.length)];
  const weights = up.map((c) => (c.ranged ? settings.rangedTargetWeight : 1) * (c.defending ? settings.defendTargetWeight : 1));
  let r = rand() * weights.reduce((a, b) => a + b, 0);
  for (let i = 0; i < up.length; i++) {
    r -= weights[i];
    if (r <= 0) return up[i];
  }
  return up[up.length - 1];
}

function pickPartyTarget(enemies, round) {
  const up = standing(enemies).filter((e) => e.arrivesRound <= round);
  if (!up.length) return null;
  return up.reduce((a, b) => (b.hp < a.hp ? b : a));
}

function startingParty(scenario) {
  if (scenario.retainers === false) return [];
  return Object.values(characters).filter((c) => c.startsInParty && c.id !== scenario.companion).map((c) => c.id);
}

function runFight(enc, scenario, settings) {
  const rt = !!settings.runtime;
  const party = [settings.pcBuild ? structuredClone(settings.pcBuild) : fromCharacter(Object.values(characters).find((c) => c.kind === 'pc'), scenario, 'pc', rt)];
  let comp = null;
  if (scenario.companion) party.push((comp = fromCharacter(characters[scenario.companion], scenario, 'companion', rt)));
  if (scenario.companionOrder === 'defend' && comp) comp.defending = true;
  for (const id of startingParty(scenario)) party.push(fromCharacter(characters[id], scenario, 'retainer', rt));
  const enemies = enc.enemies.flatMap((e) => Array.from({ length: e.count }, () => fromMonster(monsters[e.monster], e.label, rt ? 1 : e.arrivesRound, rt)));
  if (settings.stress) {
    for (const e of enemies) {
      e.maxHp = e.hp = Math.round(e.hp * settings.stress.hp);
      e.ac += settings.stress.ac;
      e.toHitBonus = (e.toHitBonus ?? 0) + settings.stress.toHit;
      e.damageBonus += settings.stress.damage;
    }
  }
  const surrender = !rt && enc.surrender ? { id: enc.surrender.monster, frac: enc.surrender.hpFraction } : null;

  for (const c of [...party, ...enemies]) c.init = d(20) + c.initMod + rand() * 0.01;
  const order = [...party, ...enemies].sort((a, b) => b.init - a.init);

  let round = 0;
  let damageTakenPc = 0;
  const field = {
    terrain: (enc.terrain ?? []).filter((t) => t.kind).map((t) => ({ ...t, active: t.active ?? true })),
    def: enc.boss ?? {},
    boss: enc.boss ? enemies.find((e) => e.id === enc.boss.monster) : null,
    phasesDone: new Set(),
    legendaryMax: enc.boss?.legendary?.perRound ?? 0,
    legendaryPts: enc.boss?.legendary?.perRound ?? 0,
    pcDamage: (t, n) => {
      if (t === party[0]) damageTakenPc += n;
    },
  };
  const bossUp = () => field.boss && !field.boss.down && !field.boss.dead && field.boss.arrivesRound <= round;
  const surrenderCheck = (target) => {
    if (surrender && target.id === surrender.id && !target.down && target.hp <= target.maxHp * surrender.frac) target.down = true;
  };
  while (round < settings.maxRounds) {
    round += 1;
    fireTick(field, [...party, ...enemies], round);
    for (const e of enemies) surrenderCheck(e);
    checkPhases(field, enemies, order, round, rt);
    const lair = field.def.lair?.actions ?? [];
    if (lair.length && bossUp() && !turnLostPeek(field.boss)) bossAction(field, lair[(round - 1) % lair.length], party, settings);
    if (!standing(enemies).length || !standing(party).length) break;
    for (const actor of order) {
      if (actor.dead) continue;
      if (actor.side === 'enemy' && (actor.arrivesRound > round || actor.down)) continue;
      if (round === 1 && scenario.surprised === actor.side) continue;

      if (actor.side === 'party' && actor.down) {
        const r = d(20);
        if (r === 20) {
          actor.down = false;
          actor.hp = 1;
          actor.deathSaves = { s: 0, f: 0 };
        } else if (r === 1) actor.deathSaves.f += 2;
        else if (r >= 10) actor.deathSaves.s += 1;
        else actor.deathSaves.f += 1;
        if (actor.deathSaves.f >= 3) actor.dead = true;
        continue;
      }
      if (actor === field.boss) field.legendaryPts = field.legendaryMax;
      const lost = turnLost(field, actor);

      if (actor.side === 'party') {
        if (!lost) {
          if (actor.rage && !actor.rage.active && actor.rage.uses > 0) {
            actor.rage.active = true;
            actor.rage.uses -= 1;
          }
          if (actor.secondWind?.uses > 0 && actor.hp <= actor.maxHp / 2) {
            actor.hp = Math.min(actor.maxHp, actor.hp + rollDice(actor.secondWind.dice));
            actor.secondWind.uses -= 1;
          }
          const heal = (actor.heals ?? []).find((h) => h.uses > 0);
          if (heal && actor.hp <= actor.maxHp / 2) {
            actor.hp = Math.min(actor.maxHp, actor.hp + rollDice(heal.dice));
            heal.uses -= 1;
          }
          // Allies pick a downed friend up only via narrative; balancer keeps it pure combat.
          const target = pickPartyTarget(enemies, round);
          if (!target) break;
          const foes = standing(enemies).filter((e) => e.arrivesRound <= round);
          if (actor.spells?.length && castSpell(field, actor, standing(party), foes, round, settings)) {
            for (const e of enemies) surrenderCheck(e);
          } else if (!(actor.role === 'tank' && hazardShove(field, actor, target))) {
            for (const atk of actor.attacks) {
              const bonus = actor.rage?.active && !atk.ranged ? actor.rage.damageBonus : 0;
              strike(field, actor, target, atk, { adv: actor.advantage, dis: actor.disadvantage, damageBonus: actor.damageBonus + bonus + (atk.damageBonus ?? 0), hitDice: atk.weapon ? actor.hitDice : [] });
              surrenderCheck(target);
            }
          }
        }
        endTurn(field, actor);
        checkPhases(field, enemies, order, round, rt);
        if (field.legendaryPts > 0 && bossUp() && !turnLostPeek(field.boss)) {
          const acts = (field.def.legendary?.actions ?? []).filter((a) => (a.cost ?? 1) <= field.legendaryPts);
          const act = acts.reduce((a, b) => ((b.cost ?? 1) > (a?.cost ?? 0) ? b : a), null);
          if (act) {
            field.legendaryPts -= act.cost ?? 1;
            bossAction(field, act, party, settings);
          }
        }
      } else if (!lost) {
        const allies = standing(enemies).filter((e) => e.arrivesRound <= round);
        if (!(actor.spells.length && castSpell(field, actor, allies, standing(party), round, settings))) {
          for (let i = 0; i < actor.multiattack; i++) {
            const target = pickEnemyTarget(party, settings);
            if (!target) break;
            if (i === 0 && !actor.spells.length && hazardShove(field, actor, target)) break;
            const adv = actor.traits.includes('pack_tactics') && allies.length > 1 && rand() < settings.packTacticsUptime;
            const atk = actor.attacks[0];
            field.pcDamage(target, strike(field, actor, target, atk, { adv: adv || (actor === field.boss && actor.bossAdv), toHitBonus: actor.toHitBonus ?? 0, damageBonus: actor.damageBonus }));
          }
        }
        endTurn(field, actor);
      } else endTurn(field, actor);
      for (const e of enemies) surrenderCheck(e);
      checkPhases(field, enemies, order, round, rt);
      if (!standing(enemies).length || !standing(party).length) break;
    }
    const enemiesLeft = standing(enemies).length;
    const partyLeft = standing(party).length;
    if (!enemiesLeft || !partyLeft) break;
  }
  const pc = party[0];
  const win = standing(enemies).length === 0 && standing(party).length > 0;
  return {
    win,
    rounds: round,
    pcDown: pc.everDown,
    pcDead: pc.dead,
    compDown: comp ? comp.everDown : false,
    pcHpFrac: win ? pc.hp / pc.maxHp : 0,
    damageTakenPc,
  };
}
const turnLostPeek = (c) => c.inWater || !!(c.cond && INCAPACITATING.has(c.cond.kind));

function simulate(enc, scenario, settings) {
  rand = mulberry32(SEED + hash(scenario.id));
  const res = [];
  for (let i = 0; i < TRIALS; i++) res.push(runFight(enc, scenario, settings));
  const rate = (k) => res.filter((r) => r[k]).length / res.length;
  const wins = res.filter((r) => r.win);
  const rounds = res.map((r) => r.rounds).sort((a, b) => a - b);
  return {
    winRate: rate('win'),
    pcDownRate: rate('pcDown'),
    pcDeathRate: rate('pcDead'),
    companionDownRate: rate('compDown'),
    avgRounds: rounds.reduce((a, b) => a + b, 0) / rounds.length,
    p90Rounds: rounds[Math.floor(rounds.length * 0.9)],
    pcHpLeftOnWin: wins.length ? wins.reduce((a, r) => a + r.pcHpFrac, 0) / wins.length : 0,
  };
}

function hash(s) {
  let h = 2166136261;
  for (const ch of s) h = Math.imul(h ^ ch.charCodeAt(0), 16777619);
  return h >>> 0;
}

function evaluate(stats, targets, slack = {}) {
  const fails = [];
  const t = { ...targets, ...slack };
  if (t.winRateMin !== undefined && stats.winRate < t.winRateMin) fails.push(`winRate ${pct(stats.winRate)} < ${pct(t.winRateMin)}`);
  if (t.pcDownRateMax !== undefined && stats.pcDownRate > t.pcDownRateMax) fails.push(`pcDownRate ${pct(stats.pcDownRate)} > ${pct(t.pcDownRateMax)}`);
  if (t.roundsMin !== undefined && stats.avgRounds < t.roundsMin) fails.push(`avgRounds ${stats.avgRounds.toFixed(2)} < ${t.roundsMin}`);
  if (t.roundsMax !== undefined && stats.avgRounds > t.roundsMax) fails.push(`avgRounds ${stats.avgRounds.toFixed(2)} > ${t.roundsMax}`);
  if (t.pcHpLeftMin !== undefined && stats.pcHpLeftOnWin < t.pcHpLeftMin) fails.push(`pcHpLeftOnWin ${pct(stats.pcHpLeftOnWin)} < ${pct(t.pcHpLeftMin)}`);
  return fails;
}

const pct = (x) => `${(x * 100).toFixed(1)}%`;

function conditionHolds(cond, scenario) {
  if ('companion' in cond) return (scenario.companion === cond.companion) === (cond.present ?? true);
  if ('flag' in cond) return (scenario.flags?.[cond.flag] ?? false) === (cond.eq ?? true);
  return false;
}

function resolveEncounter(base, scenario) {
  if (scenario.runtime) {
    if (!base.runtime) throw new Error(`${base.id}: runtime scenario needs encounter.runtime`);
    return { ...base, enemies: base.runtime.enemies, surrender: null, balanceTargets: base.runtime.balanceTargets ?? base.balanceTargets, variantId: 'runtime' };
  }
  let enc = base;
  const variant = (base.variants ?? []).find((v) => v.when.every((c) => conditionHolds(c, scenario)));
  if (variant) enc = { ...enc, ...Object.fromEntries(Object.entries(variant).filter(([k]) => !['id', 'when', 'note'].includes(k))), variantId: variant.id };
  if (scenario.encounterOverride) enc = { ...enc, ...scenario.encounterOverride, variantId: 'override' };
  return enc;
}

// ---------- class builds (--class-builds) ----------
// 1) Every class × allowed track, built as a level-1 PC, replaces the pack PC in each gated runtime
//    scenario. Its mean win rate must reach the scenarios' mean winRateMin minus CLASS_SLACK.winRate
//    (builds are generic creation defaults, not the hand-tuned pack PC). PC down rate is reported and
//    flagged (⚠) above pcDownRateMax + CLASS_SLACK.pcDownRate but not gated: light-armoured casters
//    go down more often by design and the companion usually finishes the fight. Only a chain's first
//    chapter is gated; chained chapters get the created PC from the previous one (level, picks), so
//    their level-1 rows are reported for information.
// 2) At each pick level the same encounters are scaled up (STRESS) and every fight-relevant option
//    of a choose-one set, and the good vs evil build of each class, are compared: the spread in win
//    rate must stay within PARITY so no option is a trap or a must-pick and no track is the "strong" one.
const CLASS_SLACK = { winRate: 0.1, pcDownRate: 0.1 };
const PARITY = { option: 0.15, track: 0.15 };
const stress = (lv) => ({ hp: 1 + 0.6 * (lv - 1), ac: Math.floor((lv - 1) / 2), toHit: Math.floor((lv - 1) / 2), damage: lv - 1 });

function runClassBuilds() {
  const base = { maxRounds: 20, packTacticsUptime: 0.6, rangedTargetWeight: 0.5, defendTargetWeight: 1.6, ...scenarioFile.settings };
  const scen = scenarioFile.scenarios.filter((s) => s.runtime && s.gate);
  if (!scen.length) {
    console.log('no gated runtime scenarios; nothing to check');
    return 0;
  }
  const run = (build, lv) => {
    const all = scen.map((s) => {
      const enc = resolveEncounter(encounters[s.encounter], s);
      const settings = { ...base, ...enc.simulation, ...s.settings, runtime: true, pcBuild: build, ...(lv > 1 ? { stress: stress(lv) } : {}) };
      return { s, enc, stats: simulate(enc, { ...s, id: `${s.id}:${build.id}` }, settings) };
    });
    const mean = (k) => all.reduce((t, r) => t + r.stats[k], 0) / all.length;
    return { all, winRate: mean('winRate'), pcDownRate: mean('pcDownRate') };
  };
  const fails = [];
  const out = ['### Level-1 builds in gated runtime scenarios', '', '| build | AC | HP | win | PC down | verdict |', '| --- | --- | --- | --- | --- | --- |'];
  const tracksOf = (c) => (c.allowed_tracks ?? ['good', 'evil']).filter((t) => t !== 'common');
  for (const c of Object.values(builds.classes)) {
    for (const track of tracksOf(c)) {
      const b = builds.buildCombatant(c.id, track, 1);
      const r = run(b, 1);
      const meanTarget = (k) => r.all.reduce((t, x) => t + (x.enc.balanceTargets?.[k] ?? 0), 0) / r.all.length;
      const winMin = meanTarget('winRateMin') - CLASS_SLACK.winRate;
      const downMax = meanTarget('pcDownRateMax') + CLASS_SLACK.pcDownRate;
      const ok = r.winRate >= winMin || !!manifest.continues;
      if (r.winRate < winMin && !manifest.continues) fails.push(`${c.id}/${track} L1: mean win ${pct(r.winRate)} < ${pct(winMin)}`);
      const note = r.pcDownRate > downMax ? ` ⚠ PC down > ${pct(downMax)}` : '';
      out.push(`| ${c.name} ${c.tracks?.[track]?.name ?? '中立'} | ${b.ac} | ${b.maxHp} | ${pct(r.winRate)} | ${pct(r.pcDownRate)} | ${r.winRate >= winMin ? 'pass' : ok ? `info: win < ${pct(winMin)} (chained chapter)` : `FAIL: win < ${pct(winMin)}`}${note} |`);
    }
  }
  out.push('', '### Pick parity (stressed encounters; win rate per option)', '', '| class | track | level | options | spread | verdict |', '| --- | --- | --- | --- | --- | --- |');
  const trackOut = ['', '### Good vs evil build parity (stressed; recommended picks)', '', '| class | level | good | evil | Δ | verdict |', '| --- | --- | --- | --- | --- | --- |'];
  for (const c of Object.values(builds.classes)) {
    const levels = [...new Set(c.skills.filter((s) => s.pick).map((s) => s.level))].sort((a, b) => a - b);
    for (const lv of levels) {
      const byTrack = {};
      for (const track of tracksOf(c)) {
        const opts = builds.pickOptions(c.id, lv, track).filter(builds.combatRelevant);
        const res = opts.map((o) => ({ o, r: run(builds.buildCombatant(c.id, track, lv, { [lv]: o.id }), lv) }));
        byTrack[track] = run(builds.buildCombatant(c.id, track, lv), lv).winRate;
        if (res.length < 2) continue;
        const w = res.map((x) => x.r.winRate);
        const spread = Math.max(...w) - Math.min(...w);
        const ok = spread <= PARITY.option;
        if (!ok) fails.push(`${c.id}/${track} L${lv} pick spread ${pct(spread)}`);
        out.push(`| ${c.name} | ${track} | ${lv} | ${res.map((x) => `${x.o.name} ${pct(x.r.winRate)}`).join('，')} | ${pct(spread)} | ${ok ? 'pass' : 'FAIL'} |`);
      }
      if (byTrack.good !== undefined && byTrack.evil !== undefined) {
        const delta = Math.abs(byTrack.good - byTrack.evil);
        const ok = delta <= PARITY.track;
        if (!ok) fails.push(`${c.id} L${lv} good/evil Δ ${pct(delta)}`);
        trackOut.push(`| ${c.name} | ${lv} | ${pct(byTrack.good)} | ${pct(byTrack.evil)} | ${pct(delta)} | ${ok ? 'pass' : 'FAIL'} |`);
      }
    }
  }
  const text = [...out, ...trackOut].join('\n');
  console.log(`class builds: trials=${TRIALS} seed=${SEED} scenarios=${scen.map((s) => s.id).join(',')}\n${text}`);
  const reportPath = opt('report');
  if (reportPath) {
    mkdirSync(dirname(resolve(reportPath)), { recursive: true });
    writeFileSync(resolve(reportPath), `<!-- generated by tools/balancer/simulate.mjs --class-builds; trials=${TRIALS} seed=${SEED} -->\n${text}\n`);
  }
  if (CHECK && fails.length) {
    console.error(`${fails.length} class-build check(s) out of range:\n  ${fails.join('\n  ')}`);
    return 1;
  }
  return 0;
}
if (args.includes('--class-builds')) process.exit(runClassBuilds());

// ---------- main ----------
const settingsBase = { maxRounds: 20, packTacticsUptime: 0.6, rangedTargetWeight: 0.5, defendTargetWeight: 1.6, ...scenarioFile.settings };
const results = [];
let failed = 0;
for (const scenario of scenarioFile.scenarios) {
  const enc = resolveEncounter(encounters[scenario.encounter], scenario);
  const settings = { ...settingsBase, ...enc.simulation, ...scenario.settings, ...(scenario.runtime ? { runtime: true } : {}) };
  const stats = simulate(enc, scenario, settings);
  const partySize = 1 + (scenario.companion ? 1 : 0) + startingParty(scenario).length;
  const budget = xpBudget(enc, partySize);
  const fails = scenario.gate ? evaluate(stats, enc.balanceTargets ?? {}, scenario.targetOverride) : [];
  if (fails.length) failed += 1;
  results.push({ id: scenario.id, label: scenario.label, gate: !!scenario.gate, encounter: enc.id, enemies: enc.enemies, budget, stats, fails });
}

const lines = [];
lines.push(`| scenario | gate | XP adj (rating) | win | PC down | PC dead | comp down | avg rnd | p90 rnd | PC HP left | verdict |`);
lines.push(`| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |`);
for (const r of results) {
  const s = r.stats;
  const verdict = !r.gate ? 'info' : r.fails.length ? `FAIL: ${r.fails.join('; ')}` : 'pass';
  lines.push(`| ${r.id} — ${r.label} | ${r.gate ? 'yes' : ''} | ${r.budget.adjusted} (${r.budget.rating}) | ${pct(s.winRate)} | ${pct(s.pcDownRate)} | ${pct(s.pcDeathRate)} | ${pct(s.companionDownRate)} | ${s.avgRounds.toFixed(2)} | ${s.p90Rounds} | ${pct(s.pcHpLeftOnWin)} | ${verdict} |`);
}
const table = lines.join('\n');
console.log(`trials=${TRIALS} seed=${SEED}\n${table}`);

const reportPath = opt('report');
if (reportPath) {
  mkdirSync(dirname(resolve(reportPath)), { recursive: true });
  writeFileSync(resolve(reportPath), `<!-- generated by tools/balancer/simulate.mjs; trials=${TRIALS} seed=${SEED} -->\n${table}\n`);
}
const jsonPath = opt('json');
if (jsonPath) {
  mkdirSync(dirname(resolve(jsonPath)), { recursive: true });
  writeFileSync(resolve(jsonPath), JSON.stringify({ trials: TRIALS, seed: SEED, settings: settingsBase, results }, null, 2) + '\n');
}
if (CHECK && failed) {
  console.error(`${failed} gated scenario(s) out of target`);
  process.exit(1);
}
