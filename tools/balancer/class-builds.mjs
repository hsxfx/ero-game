// Class-build combatants for the balancer (`simulate.mjs --class-builds`).
// Builds a PC from runtime/data/classes.json the way character creation and level-up do (suggested
// point-buy spread + human +1, auto skills, chosen pick options, +2 primary at ASI levels) and maps
// the combat-relevant grants onto the balancer's runtime-mode combatant.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

export const catalog = JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/classes.json'), 'utf8'));
const spells = Object.fromEntries(
  JSON.parse(readFileSync(join(import.meta.dirname, '../../runtime/data/srd/spells.json'), 'utf8')).spells.map((s) => [s.id, s]),
);
export const classes = Object.fromEntries(catalog.classes.map((c) => [c.id, c]));

const mod = (score) => Math.floor((score - 10) / 2);
const prof = (level) => 2 + Math.floor((level - 1) / 4);
const avg = (expr) => {
  const m = /^(\d+)d(\d+)([+-]\d+)?$/.exec(expr);
  return m ? (Number(m[1]) * (Number(m[2]) + 1)) / 2 + Number(m[3] ?? 0) : Number(expr) || 0;
};
// Long-rest resources (slots, long-rest feature uses) are spread over this many fights; short-rest
// features come back every fight. Keeps slot-heavy picks from looking free in a single fight.
export const FIGHTS_PER_LONG_REST = 2;
const perFight = (n) => Math.ceil(n / FIGHTS_PER_LONG_REST);

/** "1d8+level" / "2d8+mod" → plain NdS+B for the fight loop. */
function healExpr(expr, level, m) {
  const [dice, ...rest] = expr.split('+');
  const bonus = rest.reduce((t, p) => t + (p === 'level' ? level : p === 'mod' ? m : Number(p) || 0), 0);
  return bonus ? `${dice}${bonus > 0 ? '+' : ''}${bonus}` : dice;
}

const trackOk = (track, s) => (s.track ?? 'common') === 'common' || s.track === track;

/** Skills on a choose-one set (class level `lv`) that fit `track`. */
export function pickOptions(cid, lv, track) {
  return classes[cid].skills.filter((s) => s.pick && s.level === lv && trackOk(track, s));
}

/** Options that change a fight (the rest are social / exploration picks and are not compared). */
export function combatRelevant(s) {
  const g = s.grants ?? {};
  const keys = new Set(['ac', 'attack', 'attack.dex', 'attack.str', 'damage', 'initiative', 'spell_dc']);
  return (g.modifiers ?? []).some((m) => keys.has(m.key)) || (g.features ?? []).length > 0 || (g.spells ?? []).length > 0 || !!g.hp_per_level || Object.keys(g.spell_slots ?? {}).length > 0;
}

/** The option a companion (or `auto_resolve`) takes: the track's own option first, else the first common one. */
export function recommended(cid, lv, track) {
  const opts = pickOptions(cid, lv, track);
  return opts.find((s) => s.track === track) ?? opts[0];
}

/**
 * Learned skills for a build: autos up to `level` on `track`, plus one option per pick level
 * (`chosen[lv]` id if given, else the recommended one).
 */
export function learnedSkills(cid, track, level, chosen = {}) {
  const c = classes[cid];
  const out = [];
  for (const s of c.skills) if (!s.pick && s.level <= level && trackOk(track, s)) out.push(s);
  const levels = [...new Set(c.skills.filter((s) => s.pick && s.level <= level).map((s) => s.level))];
  for (const lv of levels) {
    const opts = pickOptions(cid, lv, track);
    const pick = opts.find((s) => s.id === chosen[lv]) ?? recommended(cid, lv, track);
    if (pick) out.push(pick);
  }
  return out;
}

/** Runtime-mode combatant for a level-`level` PC of class `cid` on `track`. */
export function buildCombatant(cid, track, level, chosen = {}) {
  const c = classes[cid];
  const st = c.start;
  const ab = Object.fromEntries(Object.entries(st.suggested).map(([k, v]) => [k, v + 1]));
  for (const lv of catalog.asi_levels ?? [4, 8]) {
    if (lv > level) continue;
    const p = st.primary.find((a) => ab[a] + 2 <= 20);
    if (p) ab[p] += 2;
  }
  const skills = learnedSkills(cid, track, level, chosen);
  const sum = (key) => skills.flatMap((s) => s.grants?.modifiers ?? []).filter((m) => m.key === key && m.value !== undefined).reduce((t, m) => t + m.value, 0);
  const pb = prof(level);
  const castMod = mod(ab[c.spellcasting_ability ?? 'cha'] ?? 10);
  const dc = 8 + pb + castMod + sum('spell_dc');
  const spellToHit = pb + castMod + sum('attack');
  const features = skills.flatMap((s) => s.grants?.features ?? []);
  const known = [...new Set(skills.flatMap((s) => s.grants?.spells ?? []))];
  const slots = {};
  for (const s of skills) for (const [k, v] of Object.entries(s.grants?.spell_slots ?? {})) slots[k] = Math.max(slots[k] ?? 0, v);

  const armor = st.armor;
  const ac = armor.base + Math.min(mod(ab.dex), armor.dex_cap) + armor.shield + sum('ac');
  const hpPer = Math.max(c.hp_per_level + mod(ab.con), 1);
  const hpBonus = skills.reduce((t, s) => t + (s.grants?.hp_per_level ?? 0), 0);
  const hp = st.hit_die + mod(ab.con) + (level - 1) * hpPer + hpBonus * level;

  const weapon = (a) => {
    const m = mod(ab[a.ability]);
    return { name: a.name, toHit: m + pb + sum('attack') + sum(`attack.${a.ability}`), damage: a.damage, damageBonus: m + sum('damage'), damageType: a.damage_type, ranged: a.range > 5, weapon: true };
  };
  const ev = (a) => Math.max(0.05, Math.min(0.95, (21 + a.toHit - 13) / 20)) * (avg(a.damage) + a.damageBonus);
  const best = st.attacks.map(weapon).reduce((x, y) => (ev(y) > ev(x) ? y : x));
  const extra = features.find((f) => f.id === 'extra_attack');
  const attacks = extra ? Array(extra.count ?? 2).fill(best) : [best];

  const slotList = Object.entries(slots).flatMap(([lv, n]) => Array(perFight(n)).fill(Number(lv)));
  const usesOf = (f) => (f.recharge === 'long_rest' ? perFight(f.uses ?? 1) : (f.uses ?? 1));
  // Self buffs the fight loop does not cast: one concentration spell, paid up front from the lowest slot.
  const hitDice = [];
  let acBuff = 0;
  const hitBuff = known.map((id) => spells[id]).find((sp) => sp?.effect === 'buff' && (sp.modifiers ?? []).some((m) => m.key === 'damage' && m.die));
  if (slotList.length && (hitBuff || known.includes('shield_of_faith'))) {
    slotList.sort((a, b) => a - b).shift();
    if (hitBuff) hitDice.push({ die: hitBuff.modifiers.find((m) => m.key === 'damage').die, uses: Infinity });
    else acBuff = 2;
  }
  for (const f of features) {
    if (f.type === 'buff' && f.target === 'self') for (const m of f.modifiers ?? []) if (m.key === 'damage' && m.die) hitDice.push({ die: m.die, uses: usesOf(f) * (m.uses ?? 1) });
  }
  const scale = (d) => (level >= 5 ? d.replace(/^(\d+)d/, (_, n) => `${Number(n) * 2}d`) : d);
  const castable = known.map((id) => spells[id]).filter(Boolean).map((sp) => (sp.level === 0 && sp.cantrip_scaling ? { ...sp, damage: scale(sp.damage) } : sp));
  // Limited-use save features act like slotless spells with `uses`.
  for (const f of features) {
    if (f.type === 'save_attack') castable.push({ id: f.id, name: f.name, level: 0, effect: 'save_damage', save: f.save, damage: f.damage, damage_type: f.damage_type, half_on_save: !!f.half_on_save, targets: f.targets ?? 1, uses: usesOf(f) });
  }
  const slotMap = {};
  for (const lv of slotList) slotMap[lv] = (slotMap[lv] ?? 0) + 1;
  const heals = features.filter((f) => f.type === 'heal').map((f) => ({ dice: healExpr(f.heal, level, mod(ab[f.ability ?? 'wis'])), uses: usesOf(f) }));
  return {
    id: `build_${cid}_${track}_${level}`,
    side: 'party',
    ac: ac + acBuff,
    maxHp: hp,
    hp,
    tempHp: 0,
    initMod: mod(ab.dex) + sum('initiative'),
    attacks,
    hitDice,
    heals,
    damageBonus: 0,
    advantage: false,
    disadvantage: false,
    multiattack: attacks.length,
    ranged: best.ranged,
    secondWind: null,
    rage: null,
    relentless: false,
    traits: [],
    abilities: ab,
    saves: c.start.saves ?? [],
    prof: pb,
    role: st.role,
    spells: castable,
    slots: slotMap,
    castMod,
    spellDc: dc,
    spellAttack: spellToHit,
    down: false,
    dead: false,
    deathSaves: { s: 0, f: 0 },
    everDown: false,
  };
}
