import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { irSceneShape, priorFromRuntime, shapeKey, type PriorChapter } from "../src/chain/prior";
import { readChainSource, readPriorChain } from "../src/cli/fs-pack";
import { packToFiles } from "../src/export/pack-files";
import { crossChapterReport } from "../src/export/style-report";
import { markerClashZh } from "../src/i18n/zh-variety";
import { runPipeline } from "../src/pipeline/run";

const PACKS = fileURLToPath(new URL("../../packs/", import.meta.url));
const parent = readChainSource(join(PACKS, "ch01_elven_border_tavern"))!;

const chapterA = `# 第二章 灰烬渡口
pack_id: xc_ford
language: zh-CN
continues: ../ch01_elven_border_tavern

## [intro] 渡口
@loc(灰烬渡口:ford, exterior) 葳恩在船头等你，河面上浮着一层灰。@companion(葳恩)

## [recruit] 老兵
@loc(渡口酒馆:ford_inn, interior, in=ford) @companion(布洛姆·霍尔特) 布洛姆在角落喝酒。@companion(新人:rookie, class=rogue, age=24)
@check(persuasion medium, label=拿旧交情压她一头)
@nsfw(romance; with=布洛姆·霍尔特)

## [hook] 税站
@loc(关税站:toll, interior, in=ford) @npc(税吏:taxman, human, tax_collector, age=40) 税吏把账本摊在桌上。
@check(persuasion medium, label=替船夫把税价砍下来)
@nsfw(bargain; with=税吏)
@branch(收税的事; heroic: 替船夫出头; evil: 帮税吏抽成)

## [climax] 夜渡
@loc(渡口:ford) @npc(税吏) 渡船在夜里离岸。
@check(insight medium, label=盯住税吏的手看他藏了什么)
@fight(medium; 匪徒 x3)

## [resolution] 天亮
@loc(渡口:ford) 船靠岸了。
`;

/** The next chapter: same skeleton, new places and people, its own author lines. */
const chapterB = `# 第三章 盐雾码头
pack_id: xc_harbor
language: zh-CN
continues: ../ch01_elven_border_tavern

## [intro] 码头
@loc(盐雾码头:harbor, exterior) 葳恩蹲在缆桩上数船帆。@companion(葳恩)

## [recruit] 斗坑
@loc(断桅酒馆:mast_inn, interior, in=harbor) @companion(布洛姆·霍尔特) 布洛姆刚从斗坑里下来，指节还在流血。@companion(水手:deckhand, class=fighter, age=30)
@check(athletics medium, label=替她挡下坑主的打手)
@nsfw(romance; with=布洛姆·霍尔特)

## [hook] 灯塔
@loc(灯塔:tower, interior, in=harbor) @npc(守塔人:keeper, human, scholar, age=52) 守塔人在擦镜片。
@check(investigation medium, label=翻他的航海日志)
@nsfw(bargain; with=守塔人)
@branch(灯塔的事; heroic: 替守塔人保住灯; evil: 帮船主熄灯)

## [climax] 起锚
@loc(盐雾码头:harbor) @npc(守塔人) 黑船在三更起锚。
@check(perception medium, label=数清甲板上有几个人)
@fight(medium; 水手 x3)

## [resolution] 退潮
@loc(盐雾码头:harbor) 潮水退了。
`;

async function build(outline: string, seed: string, prior: PriorChapter[] = []) {
  const res = await runPipeline(analyzeOutline(outline, { chain: parent }), { seed, candidates: 1, prior });
  return { res, exp: packToFiles(res.pack, { prior }) };
}

describe("cross-chapter variety", () => {
  it("reads a hand-authored chain oldest first", () => {
    expect(readPriorChain(join(PACKS, "ch04_sunken_bell")).map((p) => p.pack_id)).toEqual(["ch01_elven_border_tavern", "ch02_ashen_ford", "ch03_saltmist_harbor", "ch04_sunken_bell"]);
    const ch01 = readPriorChain(join(PACKS, "ch01_elven_border_tavern"))[0]!;
    expect(ch01.lines.length).toBeGreaterThan(500);
    expect(ch01.openers.length).toBeGreaterThan(5);
    expect(ch01.shapes.every((s) => /^[BCNRM]*\|f\d+\|[m-]$/.test(s))).toBe(true);
  });

  it("measures a Studio scene's shape the same before and after compiling", async () => {
    const { res, exp } = await build(chapterA, "shape");
    const compiled = priorFromRuntime(exp.runtime).shapes;
    for (const s of res.pack.tables.scenes) expect(compiled).toContain(irSceneShape(s));
  });

  it("generates the next chapter without reusing the last one's pooled lines, or a shape it could vary", async () => {
    const a = await build(chapterA, "a");
    const prior = [priorFromRuntime(a.exp.runtime)];
    const without = crossChapterReport((await build(chapterB, "b")).exp.runtime, prior);
    const b = await build(chapterB, "b", prior);
    const report = b.exp.style.filter((w) => w.includes("xc_ford"));
    // Whatever repeats is the author's own outline text, never a line Studio picked from a pool.
    const repeated = report.filter((w) => w.includes("cross-chapter repeat")).map((w) => /"(.*)"$/.exec(w)![1]!);
    for (const line of repeated) expect(chapterB.includes(line.slice(0, 12)), line).toBe(true);
    expect(report.filter((w) => w.includes("opener echoes"))).toEqual([]);
    expect(report.length).toBeLessThan(without.length);
    // Beats with more than one kind of play get an order no earlier beat used.
    const before = new Set(prior[0]!.shapes);
    for (const s of b.res.pack.tables.scenes) {
      const menu = irSceneShape(s).split("|")[0]!.replace(/[BM]/g, "");
      if (new Set(menu).size > 1) expect(before.has(irSceneShape(s)), `${s.id} ${irSceneShape(s)}`).toBe(false);
    }
  });

  it("reports copied lines, openers with new names, and runs of identical beat shapes", async () => {
    const { exp } = await build(chapterA, "self");
    const me = priorFromRuntime(exp.runtime);
    const prior: PriorChapter = { pack_id: "older", lines: [me.lines[0]!], openers: me.openers.slice(1, 2).map((o) => o.replace("葳恩", "某人")), shapes: me.shapes };
    const r = crossChapterReport(exp.runtime, [prior]);
    expect(r.some((w) => w.startsWith("style: cross-chapter repeat of older"))).toBe(true);
    expect(r.some((w) => w.startsWith("style: beat shapes repeat older"))).toBe(true);
    expect(crossChapterReport(exp.runtime, [])).toEqual([]);
    expect(crossChapterReport(exp.runtime, [{ pack_id: "far", lines: [], openers: [], shapes: [shapeKey(["N"], 9, true)] }])).toEqual([]);
  });

  it("never pins the same weather or hour twice in one intimate passage", async () => {
    expect(markerClashZh("雨点敲着屋檐。", "后半夜下起了雨。")).toBe(true);
    expect(markerClashZh("天快亮时她睡着了。", "天亮前谁也没提离开。")).toBe(true);
    expect(markerClashZh("炉火压得很低。", "后半夜下起了雨。")).toBe(false);
    const rainy = chapterA.replace("布洛姆在角落喝酒。", "外面下着大雨，布洛姆在角落喝酒。");
    for (const seed of ["r1", "r2", "r3", "r4", "r5", "r6"]) {
      const { res } = await build(rainy, seed);
      for (const n of res.pack.tables.nsfw_beats) {
        const parts = String(n.outcomes.success.text).split(/(?<=[。！？」])/).filter(Boolean);
        for (let i = 0; i < parts.length; i++) {
          for (let j = i + 1; j < parts.length; j++) expect(markerClashZh(parts[i]!, parts[j]!), `${seed} ${n.id}: ${parts[i]} / ${parts[j]}`).toBe(false);
        }
        if (n.id.includes("recruit") || n.location_id === "ford_inn") expect(String(n.outcomes.success.text)).not.toContain("下起了雨");
      }
    }
  });

  it("keeps every pooled zh line pool free of duplicates", () => {
    const src = readFileSync(fileURLToPath(new URL("../src/i18n/strings.ts", import.meta.url)), "utf8") + readFileSync(fileURLToPath(new URL("../src/i18n/zh-variety.ts", import.meta.url)), "utf8");
    const lines = [...src.matchAll(/[`"]([^`"\n]*[\u4e00-\u9fff][^`"\n]{6,})[`"]/g)].map((m) => m[1]!);
    const seen = new Map<string, number>();
    for (const l of lines) seen.set(l, (seen.get(l) ?? 0) + 1);
    expect([...seen].filter(([, n]) => n > 1).map(([l]) => l)).toEqual([]);
  });
});
