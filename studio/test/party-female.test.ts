import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { companionGenderError, genderOf } from "../src/core/female-only";
import { validatePack } from "../src/ir/validate";
import { runPipeline } from "../src/pipeline/run";

describe("party companions are beautiful girls", () => {
  it("treats 布洛姆 as a woman when she/her is set", () => {
    expect(genderOf({ id: "brom", name: "布洛姆·霍尔特", pronouns: "she/her" }, "zh-CN")).toBe("female");
    expect(companionGenderError({ id: "brom", name: "布洛姆·霍尔特", pronouns: "she/her" }, "zh-CN")).toBeUndefined();
  });

  it("rejects a male party companion", () => {
    expect(companionGenderError({ id: "karan", name: "卡兰", pronouns: "he/him" }, "zh-CN")).toMatch(/beautiful girls/);
  });

  it("warns when an outline companion is a man", () => {
    const sheet = analyzeOutline(`# 测
pack_id: party_male
language: zh-CN

## [intro] 开场
@loc(酒馆:inn, interior) @companion(卡兰:karan) 卡兰在角落喝酒。
`);
    expect(sheet.warnings.some((w) => w.includes("beautiful girls"))).toBe(true);
  });

  it("fails pack validation when a companion is a man", async () => {
    const sheet = analyzeOutline(`# 测
pack_id: party_male
language: zh-CN

## [intro] 开场
@loc(酒馆:inn, interior) @companion(卡兰:karan) 卡兰在角落喝酒。

## [hook] 钩子
@loc(酒馆:inn) @npc(老板娘:maelis, elf, innkeeper, age=40)
@check(persuasion medium, label=把酒钱谈下来)

## [climax] 打
@loc(酒馆:inn) @fight(medium; 匪徒 x2)

## [resolution] 收
@loc(酒馆:inn) 天亮了。
`);
    const res = await runPipeline(sheet, { seed: "party-male", candidates: 1 });
    const karan = res.pack.tables.companions.find((c) => c.id === "karan");
    if (karan) karan.pronouns = "he/him";
    expect(validatePack(res.pack).errors.some((e) => e.code === "party_female")).toBe(true);
  });
});
