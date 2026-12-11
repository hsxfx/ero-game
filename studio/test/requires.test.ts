import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { analyzeOutline, parseRequires } from "../src/analyzer/outline";
import { readChainSource } from "../src/cli/fs-pack";
import { packToFiles } from "../src/export/pack-files";
import { runPipeline } from "../src/pipeline/run";

const PACKS = fileURLToPath(new URL("../../packs/", import.meta.url));

const outline = `# 第二章 门槛
pack_id: ch02_gates
language: zh-CN
continues: ../ch01_elven_border_tavern
carry_flags: path, lyria_lover, chapter1_ending

## [intro] 渡口
@loc(灰烬渡口:ford, exterior) 葳恩在船头等你。@companion(葳恩)
@variant(heroic: 你是来护人的。; evil: 你是来收账的。; lyria_lover: 莉瑞娅的发带还系在你的手腕上。)
@check(insight medium, label=问葳恩昨夜去了哪里, requires=party:wren)

## [hook] 税站
@loc(关税站:toll, interior, in=ford) @npc(税吏:taxman, human, tax_collector, age=40)
@check(persuasion medium, label=替船夫把税价砍下来)
@branch(title=收税的事; heroic: 替船夫出头; evil: 帮税吏抽成)
@flag(toll_paid)

## [twist] 旧情
@requires(lyria_lover)
@loc(河岸:bank, exterior, in=ford) @companion(莉瑞娅) 莉瑞娅在河岸等你。
@nsfw(romance; with=莉瑞娅; requires=!wren_left)

## [climax] 夜渡
@loc(渡口:ford) @npc(税吏)
@check(intimidation medium, label=当众掀了他的账本, requires=toll_paid)
@check(deception medium, label=拿鬼话吓退税吏, requires=ghost_flag)
@fight(medium; 匪徒 x3)
@fight(hard; 税吏的打手 x2; requires=chapter1_ending=villain_caught)

## [resolution] 天亮
@loc(渡口:ford) 船靠岸了。
`;

describe("flag-gated beats", () => {
  it("parses the requirement grammar", () => {
    const warns: string[] = [];
    expect(parseRequires("a !b c=3 d!=x party:wren e=false", (m) => warns.push(m))).toEqual({
      all: [{ flag: "a" }, { flag: "b", eq: false }, { flag: "c", eq: 3 }, { not: { flag: "d", eq: "x" } }, { companion_in_party: "wren" }, { flag: "e", eq: false }],
    });
    expect(parseRequires("莉瑞娅", (m) => warns.push(m))).toBeUndefined();
    expect(warns).toHaveLength(1);
  });

  it("gates scenes, variants, checks, fights and adult beats on flags", async () => {
    const sheet = analyzeOutline(outline, { chain: readChainSource(join(PACKS, "ch01_elven_border_tavern"))! });
    const [intro, , twist, climax] = sheet.beats;
    expect(twist!.requires).toEqual({ flag: "lyria_lover" });
    expect(intro!.variants.find((v) => v.requires)).toMatchObject({ path: "neutral", requires: { flag: "lyria_lover" } });
    expect(intro!.checks[0]!.requires).toEqual({ companion_in_party: "wren" });
    expect(twist!.nsfw[0]!.requires).toEqual({ flag: "wren_left", eq: false });
    expect(climax!.fights[1]!.requires).toEqual({ flag: "chapter1_ending", eq: "villain_caught" });

    const res = await runPipeline(sheet, { seed: "gates", candidates: 1 });
    expect(res.issues.errors).toEqual([]);
    const never = res.issues.warnings.filter((w) => w.code === "flag_never_set");
    expect(never.map((w) => w.message.match(/"(\w+)"/)![1])).toEqual(["ghost_flag"]);
    // A bare `requires=flag` declares a bool; the runtime compares it with true.
    expect(res.pack.tables.flags.find((f) => f.id === "ghost_flag")).toMatchObject({ type: "bool", default: false });

    const { runtime, report } = packToFiles(res.pack);
    expect(report.errors).toEqual([]);
    // A gated twist leaves the main chain: the climax still unlocks after the hook.
    const hotspots = runtime.chapters[0]!.map!.hotspots!;
    expect(hotspots.find((h) => h.id === "hs_sc_b03")!.requires).toContainEqual({ kind: "flag", flag: "lyria_lover" });
    expect(hotspots.find((h) => h.id === "hs_sc_b04")!.requires).toContainEqual({ kind: "flag", flag: "b02_done" });

    const node = (id: string) => runtime.nodes.find((n) => n.id === id)!;
    const routes = node("sc_b01__intro").choices!;
    expect(routes[0]!.requires).toEqual([{ kind: "flag", flag: "lyria_lover" }]);
    expect(routes.every((c) => c.hidden_if_locked)).toBe(true);
    const gatedCheck = node("sc_b04__hub").choices!.find((c) => c.text.includes("当众掀了他的账本"))!;
    expect(gatedCheck.requires).toContainEqual({ kind: "flag", flag: "toll_paid" });
    expect(gatedCheck.hidden_if_locked).toBe(true);
    expect(node("sc_b01__hub").choices!.find((c) => c.text.includes("葳恩昨夜"))!.requires).toContainEqual({ kind: "in_party", companion: "wren" });
    expect(node("sc_b04__fight_enc_b04_1").choices!.map((c) => c.requires)).toEqual([
      [{ kind: "flag", flag: "chapter1_ending", value: "villain_caught" }],
      [{ kind: "not", of: { kind: "flag", flag: "chapter1_ending", value: "villain_caught" } }],
    ]);
    expect(node("sc_b03__hub").choices!.find((c) => c.id === "c_nsfw_b03_0")!.requires).toContainEqual({ kind: "not_flag", flag: "wren_left" });
  });
});
