import type { MoralRequest } from "../../analyzer/types";
import type { Effect, MoralDie, MoralRow, NsfwFraming } from "../../ir/types";
import type { InjectedContext } from "../contracts";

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
  return [
    { check: "success", moral: "good", text: "You succeed — and do it the decent way.", effects: [...stat(ctx, axis, 5), ...stat(ctx, good, 5)] },
    { check: "success", moral: "grey", text: "You succeed, no questions asked.", effects: [{ op: "gold", delta: 5 * lvl }] },
    { check: "success", moral: "evil", text: "You succeed by leaning on fear and leverage.", effects: [...stat(ctx, axis, -5), { op: "gold", delta: 15 * lvl }, ...stat(ctx, good, -5), ...stat(ctx, evil, 5)] },
    { check: "failure", moral: "good", text: "You fail, but people saw you try to do right.", effects: [...stat(ctx, axis, 3), { op: "stat", target: "pc", stat: "stamina", delta: -1 }] },
    { check: "failure", moral: "grey", text: "You fail and walk away tired.", effects: [{ op: "stat", target: "pc", stat: "stamina", delta: -1 }] },
    { check: "failure", moral: "evil", text: "You fail and lash out; it is remembered.", effects: [...stat(ctx, axis, -3), ...stat(ctx, good, -5)] },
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
  if (framing === "warm") {
    return [
      { moral: "good", text: "Tender and generous; trust deepens.", effects: [...stat(ctx, axis, 3), { op: "stat", target: "pc", stat: "charm", delta: 1 }] },
      { moral: "grey", text: "Pleasure for its own sake.", effects: [{ op: "stat", target: "pc", stat: "stamina", delta: 1 }] },
      { moral: "evil", text: "You keep score and take more than you give.", effects: [...stat(ctx, axis, -3), { op: "stat", target: "pc", stat: "charm", delta: 2 }] },
    ];
  }
  return [
    { moral: "good", text: "You stop short of using what they gave you.", effects: [...stat(ctx, axis, -2), ...stat(ctx, victimsRep, -3)] },
    { moral: "grey", text: "A fair trade, you tell yourself, and they agreed to it.", effects: [...stat(ctx, axis, -5), { op: "gold", delta: 10 * ctx.constraints.level }, ...stat(ctx, victimsRep, -5)] },
    {
      moral: "evil",
      text: "You turn their eager surrender into a hold over them, and word spreads.",
      effects: [
        ...stat(ctx, axis, -10), ...stat(ctx, victimsRep, -10), ...stat(ctx, evil, 5),
        { op: "modifier", id: "leverage_held", target: "pc", key: "skill:intimidation", delta: 1, duration: "long_rest", label: "Leverage" },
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
