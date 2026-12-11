// Studio side of the moral-modifier die. The runtime (runtime/scripts/core/moral_die.gd) owns the
// roll; these helpers reproduce its arithmetic so Studio can turn authored good/grey/evil weights
// into band tables with the intended odds, and preview how alignment shifts them.
//
//   total = signed die + trunc(alignment / 25) + lean + "moral" modifiers + companion pull (±2)
//   branch = first band of the table with min <= total <= max (missing bound = open), else "grey"
import type { DieSize, MoralResult, MoralRow, MoralWeights } from "../ir/types";

export const MORAL_ORDER: readonly MoralResult[] = ["evil", "grey", "good"];
export const ALIGN_DIVISOR = 25;

export type RuntimeBranch = "heroic" | "grey" | "evil";
export interface Band {
  min?: number;
  max?: number;
  branch: RuntimeBranch;
}

export const DEFAULT_TABLE: readonly Band[] = [
  { max: -3, branch: "evil" },
  { min: -2, max: 2, branch: "grey" },
  { min: 3, branch: "heroic" },
];

export function sides(die: DieSize): number {
  return Number(die.slice(1));
}

export function toBranch(r: MoralResult): RuntimeBranch {
  return r === "good" ? "heroic" : r;
}

/** Runtime `signed()`: GDScript int() truncates toward zero, so d6 → -2,-1,0,0,+1,+2. */
export function signedValue(roll: number, n: number): number {
  return Math.trunc(roll - (n + 1) / 2) || 0;
}

export function signedFaces(n: number): number[] {
  return Array.from({ length: n }, (_, i) => signedValue(i + 1, n));
}

export function alignmentMod(alignment: number): number {
  return Math.trunc(alignment / ALIGN_DIVISOR) || 0;
}

export function pickBranch(table: readonly Band[], total: number): RuntimeBranch {
  for (const b of table) {
    if (total >= (b.min ?? -1000) && total <= (b.max ?? 1000)) return b.branch;
  }
  return "grey";
}

/** Probability of each branch for a bare die plus a flat shift (alignment mod + lean + pull). */
export function branchOdds(table: readonly Band[], n: number, shift = 0): Record<RuntimeBranch, number> {
  const out: Record<RuntimeBranch, number> = { heroic: 0, grey: 0, evil: 0 };
  for (const v of signedFaces(n)) out[pickBranch(table, v + shift)] += 1 / n;
  return out;
}

/**
 * Band table whose odds at shift 0 best match the weights. Bands are evil (low) / grey / heroic
 * (high); a zero-weight branch keeps a band just outside the die range so alignment, lean and
 * companions can still reach it.
 */
export function bandsForWeights(w: MoralWeights, n: number): Band[] {
  const total = w.good + w.grey + w.evil;
  const target = total > 0 ? { evil: w.evil / total, grey: w.grey / total, heroic: w.good / total } : { evil: 0, grey: 1, heroic: 0 };
  const faces = signedFaces(n);
  const lo = faces[0]!;
  const hi = faces[n - 1]!;
  const bias = target.heroic - target.evil;
  let best: { a: number; b: number; err: number; lean: number } | undefined;
  for (let a = lo - 1; a <= hi; a++) {
    for (let b = a + 1; b <= hi + 1; b++) {
      const p = { evil: 0, grey: 0, heroic: 0 };
      for (const v of faces) p[v <= a ? "evil" : v >= b ? "heroic" : "grey"] += 1 / n;
      const err = (p.evil - target.evil) ** 2 + (p.grey - target.grey) ** 2 + (p.heroic - target.heroic) ** 2;
      const lean = (p.heroic - p.evil - bias) ** 2;
      // Ties: keep the weights' heroic/evil lean, then prefer the more symmetric table.
      const better = !best || err < best.err - 1e-9 || (Math.abs(err - best.err) <= 1e-9
        && (lean < best.lean - 1e-9 || (Math.abs(lean - best.lean) <= 1e-9 && Math.abs(a + b) < Math.abs(best.a + best.b))));
      if (better) best = { a, b, err, lean };
    }
  }
  const { a, b } = best!;
  const bands: Band[] = [{ max: a, branch: "evil" }];
  if (a + 1 <= b - 1) bands.push({ min: a + 1, max: b - 1, branch: "grey" });
  bands.push({ min: b, branch: "heroic" });
  return bands;
}

/** Stable manifest.moral_tables key for a weight triple on a die. */
export function tableName(w: MoralWeights, die: DieSize): string {
  return `w${w.good}_${w.grey}_${w.evil}_${die}`;
}

export type CheckResult = "success" | "failure" | "crit_success" | "crit_failure";

/** First row whose check and moral columns match. Crits also match plain success/failure rows. */
export function pickRow(table: readonly MoralRow[], check: CheckResult | undefined, moral: MoralResult): MoralRow | undefined {
  const base = check === "crit_success" ? "success" : check === "crit_failure" ? "failure" : check;
  return table.find((r) => {
    const rc = r.check ?? "any";
    const checkOk = rc === "any" || check === undefined || rc === check || rc === base;
    const moralOk = r.moral === "any" || r.moral === moral;
    return checkOk && moralOk;
  });
}
