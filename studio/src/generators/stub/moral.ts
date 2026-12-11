import type { MoralRequest } from "../../analyzer/types";
import type { Effect, MoralDie, MoralRow, NsfwFraming } from "../../ir/types";
import type { InjectedContext } from "../contracts";
import { textOf } from "../../core/ids";
import { rot, strings } from "../../i18n/strings";
import { leastUsedIndex, packCorpus, poolStart } from "./util";

export const DEFAULT_MORAL_WEIGHTS = { good: 2, grey: 2, evil: 2 };

function factionFor(ctx: InjectedContext, path: "heroic" | "evil"): string | undefined {
  const m = ctx.constraints.morality;
  return m.factions.find((f) => m.favours[f.id] === path)?.reputation_stat
    ?? (path === "heroic" ? m.factions[0]?.reputation_stat : undefined);
}

function stat(ctx: InjectedContext, statId: string | undefined, delta: number): Effect[] {
  if (!statId || delta === 0) return [];
  return [{ op: "stat", target: "pc", stat: statId, delta }];
}

/**
 * One line per pool key, each the one this pack has used least. Once the base lines are spent, a
 * closing clause is appended (base × coda), so a long chapter still never repeats a sentence.
 */
function freshLines<K extends string>(ctx: InjectedContext, pools: Record<K, string[]>, codas: Partial<Record<K, string[]>>, key: string): Record<K, string> {
  const corpus = packCorpus(ctx);
  return Object.fromEntries(Object.entries<string[]>(pools).map(([k, pool]) => {
    const tails = ["", ...(codas[k as K] ?? [])];
    const start = poolStart(ctx, `${key}:${k}`);
    const at = (j: number): [string, string] => {
      const n = j - start;
      return [rot(pool, j), n < pool.length ? "" : rot(tails.slice(1), start + Math.floor(n / pool.length))];
    };
    const i = leastUsedIndex(at, start, corpus, pool.length * tails.length, (j) => at(j).join(""));
    const [base, tail] = at(i);
    return [k, `${base}${tail}`];
  })) as Record<K, string>;
}

const locName = (ctx: InjectedContext) => {
  const id = ctx.beat?.location_ids[0];
  const row = id ? ctx.canon.get("locations", id) : undefined;
  return row ? textOf(row.name, ctx.constraints.language) : ctx.sheet.locations.find((l) => l.id === id)?.name ?? "这里";
};

/** Moral-die table for a normal skill check: the d20 decides success, the moral die decides how. `key` names the slot. */
export function checkMoralTable(ctx: InjectedContext, key: string): MoralRow[] {
  const axis = ctx.constraints.morality.axis_stat;
  const good = factionFor(ctx, "heroic");
  const evil = factionFor(ctx, "evil");
  const lvl = ctx.constraints.level;
  const S = strings(ctx.constraints.language);
  const t = freshLines(ctx, S.checkMoral, S.moralCodas(locName(ctx)), key);
  return [
    { check: "success", moral: "good", text: t.good, effects: [...stat(ctx, axis, 5), ...stat(ctx, good, 5)] },
    { check: "success", moral: "grey", text: t.grey, effects: [{ op: "gold", delta: 5 * lvl }] },
    { check: "success", moral: "evil", text: t.evil, effects: [...stat(ctx, axis, -5), { op: "gold", delta: 15 * lvl }, ...stat(ctx, good, -5), ...stat(ctx, evil, 5)] },
    { check: "failure", moral: "good", text: t.failGood, effects: [...stat(ctx, axis, 3), { op: "stat", target: "pc", stat: "stamina", delta: -1 }] },
    { check: "failure", moral: "grey", text: t.failGrey, effects: [{ op: "stat", target: "pc", stat: "stamina", delta: -1 }] },
    { check: "failure", moral: "evil", text: t.failEvil, effects: [...stat(ctx, axis, -3), ...stat(ctx, good, -5)] },
  ];
}

/**
 * Moral-die table for adult beats. All beats are consensual; the die decides how the PC treats a
 * willing partner. Dark framing (manipulation, corruption, power play, leverage) always costs
 * alignment and the reputation of the faction that would be scandalised.
 */
export function nsfwMoralTable(ctx: InjectedContext, framing: NsfwFraming, victimsRep: string | undefined, key: string): MoralRow[] {
  const axis = ctx.constraints.morality.axis_stat;
  const evil = factionFor(ctx, "evil");
  const S = strings(ctx.constraints.language);
  if (framing === "warm") {
    const t = freshLines(ctx, S.warmMoral, S.nsfwMoralCodas, key);
    return [
      { moral: "good", text: t.good, effects: [...stat(ctx, axis, 3), { op: "stat", target: "pc", stat: "charm", delta: 1 }] },
      { moral: "grey", text: t.grey, effects: [{ op: "stat", target: "pc", stat: "stamina", delta: 1 }] },
      { moral: "evil", text: t.evil, effects: [...stat(ctx, axis, -3), { op: "stat", target: "pc", stat: "charm", delta: 2 }] },
    ];
  }
  const t = freshLines(ctx, S.darkMoral, S.nsfwMoralCodas, key);
  return [
    { moral: "good", text: t.good, effects: [...stat(ctx, axis, -2), ...stat(ctx, victimsRep, -3)] },
    { moral: "grey", text: t.grey, effects: [...stat(ctx, axis, -5), { op: "gold", delta: 10 * ctx.constraints.level }, ...stat(ctx, victimsRep, -5)] },
    {
      moral: "evil",
      text: t.evil,
      effects: [
        ...stat(ctx, axis, -10), ...stat(ctx, victimsRep, -10), ...stat(ctx, evil, 5),
        { op: "modifier", id: "leverage_held", target: "pc", key: "skill:intimidation", delta: 1, duration: "long_rest", label: S.leverage },
      ],
    },
  ];
}

export function moralDie(req: MoralRequest | undefined, table: MoralRow[]): MoralDie {
  return {
    ...(req?.die ? { die: req.die } : {}),
    weights: req?.weights ?? DEFAULT_MORAL_WEIGHTS,
    table,
  };
}
