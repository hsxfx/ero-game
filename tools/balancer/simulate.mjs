#!/usr/bin/env node
// Monte Carlo encounter balancer (plan §4.5).
// Usage:
//   node tools/balancer/simulate.mjs packs/chapter01-tavern [--trials 5000] [--seed 1] [--check] [--report path.md] [--json path.json]
// Scenarios live in <pack>/balance/scenarios.json. --check exits 1 if any gated scenario misses its encounter's balanceTargets.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join, resolve, dirname } from 'node:path';
import { loadChain, mergeCharacters } from '../pack-common/chain.mjs';

const args = process.argv.slice(2);
const opt = (name, dflt) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : dflt;
};
const VALUE_FLAGS = new Set(['--trials', '--seed', '--report', '--json']);
const packDir = resolve(args.find((a, i) => !a.startsWith('--') && !VALUE_FLAGS.has(args[i - 1])) ?? 'packs/ch01_elven_border_tavern/studio');
const TRIALS = Number(opt('trials', 5000));
const SEED = Number(opt('seed', 1));
const CHECK = args.includes('--check');

const readJson = (rel) => JSON.parse(readFileSync(join(packDir, rel), 'utf8'));
const manifest = readJson('manifest.json');
const rules = readJson(manifest.files.rules);
const characters = Object.fromEntries(mergeCharacters(manifest.files.characters.map((f) => readJson(f)), loadChain(packDir, manifest).characters.map((c) => c.data)).map((c) => [c.id, c]));
const monsters = Object.fromEntries(readJson(manifest.files.monsters).monsters.map((m) => [m.id, m]));
const encounters = Object.fromEntries(manifest.files.encounters.map((f) => readJson(f)).map((e) => [e.id, e]));
const scenarioFile = readJson('balance/scenarios.json');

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
  return {
    id: `${m.id}`,
    label,
    side: 'enemy',
    ac: m.ac,
    maxHp: m.hp,
    hp: m.hp,
    tempHp: 0,
    initMod: mod(m.abilities.dex),
    attacks: [rt ? m.attacks.reduce((a, b) => (avgDice(b.damage) > avgDice(a.damage) ? b : a)) : (m.attacks.find((a) => !a.ranged) ?? m.attacks[0])],
    damageBonus: 0,
    multiattack: rt ? 1 : (m.multiattack ?? 1),
    traits: m.traits ?? [],
    arrivesRound: arrivesRound ?? 1,
    down: false,
    dead: false,
    xp: m.xp,
  };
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
  const party = [fromCharacter(Object.values(characters).find((c) => c.kind === 'pc'), scenario, 'pc', rt)];
  let comp = null;
  if (scenario.companion) party.push((comp = fromCharacter(characters[scenario.companion], scenario, 'companion', rt)));
  if (scenario.companionOrder === 'defend' && comp) comp.defending = true;
  for (const id of startingParty(scenario)) party.push(fromCharacter(characters[id], scenario, 'retainer', rt));
  const enemies = enc.enemies.flatMap((e) => Array.from({ length: e.count }, () => fromMonster(monsters[e.monster], e.label, rt ? 1 : e.arrivesRound, rt)));
  const surrender = !rt && enc.surrender ? { id: enc.surrender.monster, frac: enc.surrender.hpFraction } : null;

  for (const c of [...party, ...enemies]) c.init = d(20) + c.initMod + rand() * 0.01;
  const order = [...party, ...enemies].sort((a, b) => b.init - a.init);

  let round = 0;
  let damageTakenPc = 0;
  while (round < settings.maxRounds) {
    round += 1;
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

      if (actor.side === 'party') {
        if (actor.rage && !actor.rage.active && actor.rage.uses > 0) {
          actor.rage.active = true;
          actor.rage.uses -= 1;
        }
        if (actor.secondWind?.uses > 0 && actor.hp <= actor.maxHp / 2) {
          actor.hp = Math.min(actor.maxHp, actor.hp + rollDice(actor.secondWind.dice));
          actor.secondWind.uses -= 1;
        }
        // Allies pick a downed friend up only via narrative; balancer keeps it pure combat.
        const target = pickPartyTarget(enemies, round);
        if (!target) break;
        for (const atk of actor.attacks) {
          const r = rollAttack(actor.advantage, actor.disadvantage);
          const crit = r === 20;
          if (crit || (r !== 1 && r + atk.toHit >= target.ac)) {
            let dmg = rollDice(atk.damage, crit) + actor.damageBonus;
            if (actor.rage?.active && !atk.ranged) dmg += actor.rage.damageBonus;
            applyDamage(target, dmg, atk.damageType);
            if (surrender && target.id === surrender.id && !target.down && target.hp <= target.maxHp * surrender.frac) target.down = true;
          }
        }
      } else {
        for (let i = 0; i < actor.multiattack; i++) {
          const target = pickEnemyTarget(party, settings);
          if (!target) break;
          const allies = standing(enemies).filter((e) => e !== actor && e.arrivesRound <= round).length;
          const adv = actor.traits.includes('pack_tactics') && allies > 0 && rand() < settings.packTacticsUptime;
          const atk = actor.attacks[0];
          const r = rollAttack(adv, false);
          const crit = r === 20;
          if (crit || (r !== 1 && r + atk.toHit >= target.ac)) {
            const before = target.hp + target.tempHp;
            applyDamage(target, rollDice(atk.damage, crit), atk.damageType);
            if (target === party[0]) damageTakenPc += Math.max(0, before - (target.hp + target.tempHp));
          }
        }
      }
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
