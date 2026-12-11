import { describe, expect, it } from "vitest";
import { bandsForWeights, branchOdds, DEFAULT_TABLE, pickBranch, pickRow, signedFaces, tableName } from "../src/core/moral-die";
import type { MoralRow } from "../src/ir/types";

describe("moral die (runtime arithmetic)", () => {
  it("signs dice like moral_die.gd (truncate toward zero)", () => {
    expect(signedFaces(4)).toEqual([-1, 0, 0, 1]);
    expect(signedFaces(6)).toEqual([-2, -1, 0, 0, 1, 2]);
    expect(signedFaces(8)).toEqual([-3, -2, -1, 0, 0, 1, 2, 3]);
  });

  it("picks bands like pick_branch, falling back to grey", () => {
    expect(pickBranch(DEFAULT_TABLE, -3)).toBe("evil");
    expect(pickBranch(DEFAULT_TABLE, 0)).toBe("grey");
    expect(pickBranch(DEFAULT_TABLE, 4)).toBe("heroic");
    expect(pickBranch([{ min: 5, branch: "heroic" }], 0)).toBe("grey");
  });

  it("turns even weights into centred thirds on a d6", () => {
    const t = bandsForWeights({ good: 2, grey: 2, evil: 2 }, 6);
    expect(t).toEqual([{ max: -1, branch: "evil" }, { min: 0, max: 0, branch: "grey" }, { min: 1, branch: "heroic" }]);
    const o = branchOdds(t, 6);
    expect(o.evil).toBeCloseTo(1 / 3);
    expect(o.heroic).toBeCloseTo(1 / 3);
  });

  it("keeps a zero-weight branch reachable through alignment", () => {
    const t = bandsForWeights({ good: 0, grey: 1, evil: 3 }, 4);
    expect(branchOdds(t, 4).heroic).toBe(0);
    expect(branchOdds(t, 4, 4).heroic).toBeGreaterThan(0);
  });

  it("biases toward the heavier side", () => {
    const evilLean = branchOdds(bandsForWeights({ good: 1, grey: 2, evil: 3 }, 6), 6);
    expect(evilLean.evil).toBeGreaterThan(evilLean.heroic);
    expect(tableName({ good: 1, grey: 2, evil: 3 }, "d6")).toBe("w1_2_3_d6");
  });

  it("matches table rows by check result and moral result", () => {
    const rows: MoralRow[] = [
      { check: "success", moral: "good", text: "a" },
      { check: "failure", moral: "any", text: "b" },
    ];
    expect(pickRow(rows, "crit_success", "good")?.text).toBe("a");
    expect(pickRow(rows, "failure", "evil")?.text).toBe("b");
    expect(pickRow(rows, "success", "evil")).toBeUndefined();
  });
});
