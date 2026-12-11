// Monte Carlo balance gate for exported encounters. It mirrors runtime/scripts/core/combat.gd closely
// enough to catch fights that don't match their declared difficulty: d20 initiative + DEX, attacks
// at to_hit (or ability mod + proficiency), damage dice + damage_bonus, crits double the dice, the
// PC's second wind, pack tactics, death saves, party focusing the weakest foe, monsters picking a random target.
import { textOf } from "../core/ids";
import { adjustedXp } from "../core/srd";
import { strings } from "../i18n/strings";
import type { Difficulty, Pack } from "../ir/types";
import { compileRuntimePack } from "../runtime/compile";
import type { RtAttack, RtCharacter, RuntimePack } from "../runtime/types";

/** Win-rate band per declared difficulty; hard and deadly fights must also not be walkovers. */
export const BALANCE_BANDS: Record<string, { minWin: number; maxWin?: number }> = {
  tutorial: { minWin: 0.95 },
  easy: { minWin: 0.93 },
  medium: { minWin: 0.8 },
  hard: { minWin: 0.6, maxWin: 0.97 },
  deadly: { minWin: 0.3, maxWin: 0.85 },
};

export interface BalanceStat {
  encounter: string;
  difficulty: string;
  party: string[];
  trials: number;
  winRate: number;
  pcDownRate: number;
  avgRounds: number;
  /** Why the fight fails its band; empty when it passes. */
  fails: string[];
}

interface Unit {
  id: string;
  party: boolean;
  ac: number;
  maxHp: number;
  hp: number;
  init: number;
  toHit: number;
  dice: { n: number; s: number; b: number };
  bonus: number;
  packTactics: boolean;
  secondWind?: { n: number; s: number; b: number; level: number; used: boolean };
  down: boolean;
  dead: boolean;
  saves: { s: number; f: number };
  everDown: boolean;
}

function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const hash = (s: string) => [...s].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261);
const mod = (score: number | undefined) => Math.floor(((score ?? 10) - 10) / 2);
const prof = (level: number | undefined) => 2 + Math.floor(((level ?? 1) - 1) / 4);
const parseDice = (d: string) => {
  const m = /^(\d+)d(\d+)([+-]\d+)?$/.exec(d.replace(/\s+/g, ""));
  if (m) return { n: Number(m[1]), s: Number(m[2]), b: Number(m[3] ?? 0) };
  return /^\d+$/.test(d.trim()) ? { n: 0, s: 0, b: Number(d) } : { n: 0, s: 0, b: 0 };
};
const avg = (a: RtAttack, c: RtCharacter) => {
  const d = parseDice(a.damage);
  return (d.n * (d.s + 1)) / 2 + d.b + (a.damage_bonus ?? (a.to_hit === undefined ? mod(c.abilities[(a.ability ?? "str") as "str"]) : 0));
};

function unitOf(c: RtCharacter, party: boolean): Unit {
  const attacks = c.attacks?.length ? c.attacks : [{ id: "unarmed", damage: "1d4", ability: "str" } as RtAttack];
  const a = attacks.reduce((x, y) => (avg(y, c) > avg(x, c) ? y : x));
  const ability = (a.ability ?? "str") as keyof RtCharacter["abilities"];
  const sw = c.features?.find((f) => f.id === "second_wind");
  const swDice = typeof sw?.heal === "string" ? parseDice(sw.heal) : undefined;
  return {
    id: c.id,
    party,
    ac: c.ac ?? 10,
    maxHp: c.hp,
    hp: c.hp,
    init: mod(c.abilities.dex),
    toHit: a.to_hit ?? mod(c.abilities[ability]) + (a.proficient === false ? 0 : prof(c.level)),
    dice: parseDice(a.damage),
    bonus: a.damage_bonus ?? (a.to_hit === undefined ? mod(c.abilities[ability]) : 0),
    packTactics: !!c.features?.some((f) => f.id === "pack_tactics"),
    ...(swDice ? { secondWind: { ...swDice, level: c.level ?? 1, used: false } } : {}),
    down: false,
    dead: false,
    saves: { s: 0, f: 0 },
    everDown: false,
  };
}

function fight(proto: Unit[], rand: () => number, maxRounds = 20): { win: boolean; rounds: number; pcDown: boolean } {
  const d = (s: number) => 1 + Math.floor(rand() * s);
  const roll = (n: number, s: number) => { let t = 0; for (let i = 0; i < n; i++) t += d(s); return t; };
  const units = proto.map((u) => ({ ...u, hp: u.maxHp, down: false, dead: false, saves: { s: 0, f: 0 }, everDown: false, ...(u.secondWind ? { secondWind: { ...u.secondWind, used: false } } : {}) }));
  const order = units.map((u) => ({ u, r: d(20) + u.init + rand() * 0.01 })).sort((a, b) => b.r - a.r).map((x) => x.u);
  const up = (side: boolean) => units.filter((u) => u.party === side && !u.down && !u.dead);
  let round = 0;
  while (round < maxRounds && up(true).length && up(false).length) {
    round++;
    for (const a of order) {
      if (a.dead || (!a.party && a.down)) continue;
      if (a.party && a.down) {
        const r = d(20);
        if (r === 20) { a.down = false; a.hp = 1; a.saves = { s: 0, f: 0 }; } else if (r === 1) a.saves.f += 2; else if (r >= 10) a.saves.s += 1; else a.saves.f += 1;
        if (a.saves.f >= 3) a.dead = true;
        else if (a.saves.s >= 3) a.saves = { s: 0, f: 0 };
        continue;
      }
      if (a.secondWind && !a.secondWind.used && a.hp <= a.maxHp / 2) {
        a.hp = Math.min(a.maxHp, a.hp + roll(a.secondWind.n, a.secondWind.s) + a.secondWind.b + a.secondWind.level);
        a.secondWind.used = true;
      }
      const foes = up(!a.party);
      if (!foes.length) break;
      const t = a.party ? foes.reduce((x, y) => (y.hp < x.hp ? y : x)) : foes[Math.floor(rand() * foes.length)]!;
      const adv = a.packTactics && up(a.party).length > 1;
      const nat = adv ? Math.max(d(20), d(20)) : d(20);
      if (nat === 1 || (nat !== 20 && nat + a.toHit < t.ac)) continue;
      const dmg = Math.max(0, roll(nat === 20 ? a.dice.n * 2 : a.dice.n, a.dice.s) + a.dice.b + a.bonus);
      t.hp -= dmg;
      if (t.hp <= 0) {
        if (t.party && -t.hp >= t.maxHp) t.dead = true;
        t.hp = 0;
        t.down = true;
        if (t.party) t.everDown = true;
      }
    }
  }
  return { win: up(false).length === 0 && up(true).length > 0, rounds: round, pcDown: units.find((u) => u.party)!.everDown };
}

interface Sim { winRate: number; pcDownRate: number; avgRounds: number }

function simulate(units: Unit[], seed: string, trials: number): Sim {
  const rand = mulberry32(hash(seed));
  let wins = 0, downs = 0, rounds = 0;
  for (let i = 0; i < trials; i++) {
    const r = fight(units, rand);
    wins += Number(r.win);
    downs += Number(r.pcDown);
    rounds += r.rounds;
  }
  return { winRate: wins / trials, pcDownRate: downs / trials, avgRounds: rounds / trials };
}

const round3 = (x: number) => Math.round(x * 1000) / 1000;
const pct = (x: number) => `${(x * 100).toFixed(1)}%`;

function bandFails(difficulty: string, sim: Sim): string[] {
  const band = BALANCE_BANDS[difficulty] ?? BALANCE_BANDS.medium!;
  const fails: string[] = [];
  if (sim.winRate < band.minWin) fails.push(`win ${pct(sim.winRate)} < ${pct(band.minWin)}`);
  if (band.maxWin !== undefined && sim.winRate > band.maxWin) fails.push(`win ${pct(sim.winRate)} > ${pct(band.maxWin)}: a walkover, not ${difficulty}`);
  return fails;
}

/** The party the runtime would field: the PC, companions in the party at chapter start, then the chapter's other companions. */
function partyOf(runtime: RuntimePack, size: number): RtCharacter[] {
  const pc = runtime.characters.find((c) => c.kind === "pc");
  if (!pc) return [];
  const comp = runtime.characters.filter((c) => c.kind === "companion");
  const start = new Set(runtime.manifest.start?.party ?? []);
  return [pc, ...[...comp.filter((c) => start.has(c.id)), ...comp.filter((c) => !start.has(c.id))].slice(0, Math.max(0, size - 1))];
}

function unitsFor(party: RtCharacter[], chars: Map<string, RtCharacter>, monsters: { ref: string; count?: number }[]): Unit[] {
  const foes = monsters.flatMap((m) => Array.from({ length: m.count ?? 1 }, () => chars.get(m.ref))).filter((c): c is RtCharacter => !!c);
  return foes.length ? [...party.map((c) => unitOf(c, true)), ...foes.map((c) => unitOf(c, false))] : [];
}

const declared = (pack: Pack, id: string, fallback?: string) => {
  const ir = pack.tables.encounters.find((e) => e.id === id);
  return ir?.tutorial ? "tutorial" : ir?.difficulty ?? fallback ?? "medium";
};

/** Simulate every exported encounter against the party it was budgeted for. */
export function balanceReport(pack: Pack, runtime: RuntimePack, trials = 2000): BalanceStat[] {
  const chars = new Map(runtime.characters.map((c) => [c.id, c]));
  const out: BalanceStat[] = [];
  for (const enc of runtime.encounters) {
    const size = pack.tables.encounters.find((e) => e.id === enc.id)?.party.size ?? 1;
    const party = partyOf(runtime, size);
    const units = unitsFor(party, chars, enc.monsters);
    if (!party.length || !units.length) continue;
    const sim = simulate(units, `${runtime.manifest.id}:${enc.id}`, trials);
    const difficulty = declared(pack, enc.id, enc.difficulty);
    out.push({ encounter: enc.id, difficulty, party: party.map((c) => c.id), trials, ...sim, fails: bandFails(difficulty, sim) });
  }
  return out;
}

export function balanceErrors(stats: BalanceStat[]): string[] {
  return stats.filter((s) => s.fails.length).map((s) => `balance: ${s.encounter} (${s.difficulty}, party ${s.party.join("+")}) ${s.fails.join("; ")}`);
}

const TARGET_WIN: Record<string, number> = { tutorial: 0.985, easy: 0.97, medium: 0.9, hard: 0.78, deadly: 0.5 };
const DIFFICULTIES: Difficulty[] = ["easy", "medium", "hard", "deadly"];

/**
 * Bring generated encounters inside their band before export: search enemy counts near the
 * generated mix (every enemy type kept, named NPC foes fixed at their count) for the one closest to
 * the band's target win rate. When no mix fits, keep the closest one and declare the difficulty
 * the simulation supports. Encounters in `skip` (hand edits) are left for the export gate to report.
 * Mutates `pack.tables.encounters`; returns one note per changed encounter.
 */
export function rebalanceEncounters(pack: Pack, skip: ReadonlySet<string> = new Set(), searchTrials = 400): Map<string, string> {
  const notes = new Map<string, string>();
  if (!pack.tables.encounters.length) return notes;
  const runtime = compileRuntimePack(pack).pack;
  const chars = new Map(runtime.characters.map((c) => [c.id, c]));
  const xpOf = new Map(pack.tables.bestiary.map((c) => [c.id, c.xp]));
  for (const enc of pack.tables.encounters) {
    if (skip.has(enc.id)) continue;
    const party = partyOf(runtime, enc.party.size);
    const seed = `${runtime.manifest.id}:${enc.id}`;
    const difficulty = enc.tutorial ? "tutorial" : enc.difficulty;
    const cache = new Map<string, Sim>();
    const simOf = (counts: number[], trials: number) => {
      const key = `${counts.join(",")}@${trials}`;
      if (!cache.has(key)) cache.set(key, simulate(unitsFor(party, chars, enc.enemies.map((e, k) => ({ ref: e.creature_id, count: counts[k]! }))), seed, trials));
      return cache.get(key)!;
    };
    const current = enc.enemies.map((e) => e.count);
    if (!party.length) continue;
    const now = simOf(current, 2000);
    if (!bandFails(difficulty, now).length) {
      enc.budget = { ...enc.budget, simulated_win: round3(now.winRate) };
      continue;
    }
    const target = TARGET_WIN[difficulty] ?? 0.9;
    const search = (floor: number) => {
      const combos: number[][] = [];
      const rec = (k: number, acc: number[]) => {
        if (k === enc.enemies.length) return void (acc.some((n) => n > 0) && combos.push(acc));
        const e = enc.enemies[k]!;
        const hi = e.npc_id ? e.count : Math.min(8, e.count + 2);
        for (let n = e.npc_id ? e.count : floor; n <= hi; n++) rec(k + 1, [...acc, n]);
      };
      rec(0, []);
      return combos.slice(0, 400).map((c) => ({ c, sim: simOf(c, searchTrials) }))
        .sort((a, b) => Math.abs(a.sim.winRate - target) - Math.abs(b.sim.winRate - target) || b.c.filter((n) => n > 0).length - a.c.filter((n) => n > 0).length);
    };
    // Keep every enemy type when some mix fits; drop types only when none does.
    let ranked = search(1);
    if (!ranked.some((r) => !bandFails(difficulty, simOf(r.c, 2000)).length)) ranked = search(0);
    let chosen = ranked.find((r) => !bandFails(difficulty, simOf(r.c, 2000)).length);
    let label: string = difficulty;
    const misfit = !chosen;
    if (!chosen) {
      // No mix fits the requested band: keep the closest mix and declare what it plays as.
      chosen = ranked[0]!;
      const sim = simOf(chosen.c, 2000);
      const fits = DIFFICULTIES.filter((d) => !bandFails(d, sim).length);
      const want = DIFFICULTIES.indexOf(enc.difficulty);
      const best = fits.sort((a, b) => Math.abs(DIFFICULTIES.indexOf(a) - want) - Math.abs(DIFFICULTIES.indexOf(b) - want))[0];
      if (best && !enc.tutorial) {
        enc.difficulty = best;
        label = best;
      }
    }
    if (enc.tutorial && enc.difficulty !== "easy") {
      enc.difficulty = "easy";
      label = "easy";
    }
    const counts = chosen.c;
    if (counts.every((n, k) => n === current[k]) && label === difficulty) continue;
    const fin = simOf(counts, 2000);
    const dropped = counts.some((n) => n === 0);
    enc.enemies = enc.enemies.map((e, k) => ({ ...e, count: counts[k]! })).filter((e) => e.count > 0);
    if (dropped) {
      const S = strings(pack.manifest.language);
      const names = [...new Set(enc.enemies.map((e) => e.creature_id))].map((id) => textOf(pack.tables.bestiary.find((c) => c.id === id)?.name, pack.manifest.language));
      enc.name = `${enc.tutorial ? S.tutorialPrefix : ""}${names.join(S.and)}`;
    }
    const xp = adjustedXp(enc.enemies.map((e) => ({ xp: xpOf.get(e.creature_id) ?? 0, count: e.count })), enc.party.size);
    enc.budget = { ...enc.budget, adjusted_xp: xp.adjusted, raw_xp: xp.raw, multiplier: xp.multiplier, simulated_win: round3(fin.winRate) };
    const total = enc.enemies.reduce((a, e) => a + e.count, 0);
    enc.on_victory = {
      ...enc.on_victory,
      effects: (enc.on_victory.effects ?? []).map((f) => (f.op === "xp" ? { ...f, amount: Math.max(1, xp.raw) } : f.op === "gold" ? { ...f, delta: 5 * enc.party.level * total } : f)),
    };
    notes.set(enc.id, `balance: ${current.join("/")} → ${counts.join("/")} enemies${label !== difficulty ? `, declared ${label}${misfit ? ` (no mix fits ${difficulty})` : ""}` : ""}; simulated win ${pct(fin.winRate)}`);
  }
  return notes;
}
