import type { MoralRequest } from "../../analyzer/types";
import type { Effect, MoralDie, MoralRow, NsfwFraming } from "../../ir/types";
import type { InjectedContext } from "../contracts";
import { rot, strings } from "../../i18n/strings";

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

/** Moral-die table for a normal skill check: the d20 decides success, the moral die decides how. */
export function checkMoralTable(ctx: InjectedContext): MoralRow[] {
  const axis = ctx.constraints.morality.axis_stat;
  const good = factionFor(ctx, "heroic");
  const evil = factionFor(ctx, "evil");
  const lvl = ctx.constraints.level;
  const all = strings(ctx.constraints.language).checkMoral;
  const i = ctx.beat?.order ?? 0;
  const t = Object.fromEntries(Object.entries(all).map(([k, v]) => [k, rot(v, i)])) as Record<keyof typeof all, string>;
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
export function nsfwMoralTable(ctx: InjectedContext, framing: NsfwFraming, victimsRep: string | undefined): MoralRow[] {
  const axis = ctx.constraints.morality.axis_stat;
  const evil = factionFor(ctx, "evil");
  const S = strings(ctx.constraints.language);
  if (framing === "warm") {
    return [
      { moral: "good", text: S.warmMoral.good, effects: [...stat(ctx, axis, 3), { op: "stat", target: "pc", stat: "charm", delta: 1 }] },
      { moral: "grey", text: S.warmMoral.grey, effects: [{ op: "stat", target: "pc", stat: "stamina", delta: 1 }] },
      { moral: "evil", text: S.warmMoral.evil, effects: [...stat(ctx, axis, -3), { op: "stat", target: "pc", stat: "charm", delta: 2 }] },
    ];
  }
  return [
    { moral: "good", text: S.darkMoral.good, effects: [...stat(ctx, axis, -2), ...stat(ctx, victimsRep, -3)] },
    { moral: "grey", text: S.darkMoral.grey, effects: [...stat(ctx, axis, -5), { op: "gold", delta: 10 * ctx.constraints.level }, ...stat(ctx, victimsRep, -5)] },
    {
      moral: "evil",
      text: S.darkMoral.evil,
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
