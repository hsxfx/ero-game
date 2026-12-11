import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { readChainSource } from "../src/cli/fs-pack";
import { packToFiles } from "../src/export/pack-files";
import { importStudioSources, studioContinues } from "../src/import/studio-sources";
import { runPipeline } from "../src/pipeline/run";
import { chainSourceFromFiles } from "../src/chain/chain";
import { importFiles, newSession } from "../src/ui/session";

const PACKS = fileURLToPath(new URL("../../packs/", import.meta.url));

function readTree(root: string, dir = root, out: Record<string, string> = {}): Record<string, string> {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) readTree(root, p, out);
    else if (name.endsWith(".json")) out[relative(root, p).split("\\").join("/")] = readFileSync(p, "utf8");
  }
  return out;
}

const outline = `# 第二章 测试渡口
pack_id: ch02_test
language: zh-CN
continues: ../ch01_elven_border_tavern
carry_flags: path, lyria_lover

## [intro] 渡口
@loc(灰烬渡口:ford, exterior) 葳恩在船头等你。@companion(葳恩)
@variant(heroic: 你是来护人的。; evil: 你是来收账的。)

## [recruit] 老兵
@loc(渡口酒馆:ford_inn, interior, in=ford) @companion(布洛姆·霍尔特) 布洛姆在角落喝酒，像是早就在等你。@companion(新人:rookie, class=rogue, age=24)
@check(persuasion medium, label=拿旧交情压他一头)
@nsfw(romance; with=布洛姆·霍尔特)

## [hook] 税站
@loc(关税站:toll, interior, in=ford) @npc(税吏:taxman, human, tax_collector, age=40)
@check(persuasion medium, label=替船夫把税价砍下来)
@check(intimidation medium, label=当众掀了他的账本)
@branch(收税的事; heroic: 替船夫出头; evil: 帮税吏抽成)
@fight(medium, path=evil; 船夫 x2)

## [climax] 夜渡
@loc(渡口:ford) @npc(税吏)
@check(insight medium, label=盯住税吏的手看他藏了什么)
@fight(medium; 匪徒 x3)

## [resolution] 天亮
@loc(渡口:ford) 船靠岸了。
`;

describe("chapter chaining", () => {
  const parent = readChainSource(join(PACKS, "ch01_elven_border_tavern"))!;

  it("carries characters, flags and the party; carried companions get no recruit scene", async () => {
    const sheet = analyzeOutline(outline, { chain: parent });
    expect(sheet.meta.continues?.from_pack).toBe("ch01_elven_border_tavern");
    expect(sheet.meta.pc_name).toBe("旅人");
    const brom = sheet.companions.find((c) => c.id === "brom")!;
    expect(brom.existing).toBe(true);
    expect(sheet.companions.find((c) => c.id === "rookie")?.existing).toBeUndefined();
    expect(sheet.beats[1]!.nsfw[0]!.with).toEqual(["brom"]);

    const res = await runPipeline(sheet, { seed: "chain", candidates: 1 });
    expect(res.issues.errors).toEqual([]);
    expect(res.pack.tables.companions.find((c) => c.id === "brom")!.recruit.carried).toBe(true);
    expect(res.issues.warnings.filter((w) => w.code === "unrecruitable")).toEqual([]);
    expect(res.pack.tables.flags.find((f) => f.id === "lyria_lover")).toMatchObject({ type: "bool", scope: "campaign" });

    const exp = packToFiles(res.pack);
    expect(exp.report.errors).toEqual([]);
    const { manifest, characters, nodes } = exp.runtime;
    expect(manifest.start?.party).toEqual(["wren"]);
    expect(manifest.start?.carry).toEqual({
      from_pack: "ch01_elven_border_tavern",
      flags: ["path", "lyria_lover"],
      characters: parent.pack.characters.filter((c) => c.kind === "pc" || c.kind === "companion").map((c) => c.id),
    });
    expect(manifest.start?.flags).toHaveProperty("lyria_lover", false);
    const lyria = parent.pack.characters.find((c) => c.id === "lyria")!;
    expect(characters.find((c) => c.id === "lyria")).toEqual(lyria);
    expect(characters.find((c) => c.id === "pc_default")).toEqual(parent.pack.characters.find((c) => c.id === "pc_default"));
    const effects = nodes.flatMap((n) => [...(n.effects ?? []), ...(n.choices ?? []).flatMap((c) => c.effects ?? [])]);
    expect(effects.filter((e) => e.kind === "recruit").map((e) => (e as { companion: string }).companion)).toEqual(["rookie"]);
  });

  it("warns when the previous chapter is not loaded", () => {
    const sheet = analyzeOutline(outline);
    expect(sheet.warnings.some((w) => w.startsWith("continues:") && w.includes("not loaded"))).toBe(true);
    expect(sheet.meta.continues?.from_pack).toBe("");
  });

  it("marks @companion(…, existing) without a chain", async () => {
    const sheet = analyzeOutline(outline.replace(/^continues:.*$/m, "").replace("@companion(布洛姆·霍尔特)", "@companion(布洛姆:brom, existing, class=fighter)"));
    expect(sheet.companions.find((c) => c.id === "brom")).toMatchObject({ existing: true, class: "fighter" });
    const res = await runPipeline(sheet, { seed: "existing", candidates: 1 });
    expect(res.pack.tables.scenes.flatMap((s) => s.nodes).some((n) => n.id === "recruit_brom")).toBe(false);
  });

  it("imports a studio/ tree that continues another pack (CLI and dropped packs/ folder)", () => {
    const files = readTree(join(PACKS, "ch02_ashen_ford/studio"));
    const cont = studioContinues(files)!;
    expect(cont.runtime_dir).toBe("../../ch01_elven_border_tavern");
    const { sheet } = importStudioSources(files, { parent: chainSourceFromFiles(readTree(join(PACKS, "ch01_elven_border_tavern"))) });
    expect(sheet.meta.continues?.from_pack).toBe("ch01_elven_border_tavern");
    for (const id of ["wren", "lyria", "brom", "aldina", "nyx"]) expect(sheet.companions.find((c) => c.id === id)?.existing).toBe(true);

    const dropped: Record<string, string> = {};
    for (const [p, t] of Object.entries(readTree(join(PACKS, "ch01_elven_border_tavern")))) dropped[`packs/ch01_elven_border_tavern/${p}`] = t;
    for (const [p, t] of Object.entries(files)) dropped[`packs/ch02_ashen_ford/studio/${p}`] = t;
    const s = newSession("1");
    const { kind } = importFiles(s, dropped);
    expect(kind).toBe("studio_sources");
    expect(s.sheet!.meta.pack_id).toBe("ch02_ashen_ford");
    expect(s.sheet!.companions.filter((c) => c.existing).length).toBeGreaterThanOrEqual(5);
  });

  it("loads a runtime pack as the previous chapter for outlines in the UI", () => {
    const s = newSession("1");
    s.source = outline;
    const runtimeOnly = Object.fromEntries(Object.entries(readTree(join(PACKS, "ch01_elven_border_tavern"))).filter(([p]) => !p.startsWith("studio/")));
    const { kind } = importFiles(s, runtimeOnly);
    expect(kind).toBe("chain_parent");
    expect(s.sheet?.meta.continues?.from_pack).toBe("ch01_elven_border_tavern");
  });
});

describe("no generic choices", () => {
  it("gives every exit, hub, outro and route its own line, and intimate accepts a stanced move", async () => {
    const sheet = analyzeOutline(outline, { chain: readChainSource(join(PACKS, "ch01_elven_border_tavern"))! });
    const exp = packToFiles((await runPipeline(sheet, { seed: "generic", candidates: 1 })).pack);
    const choices = exp.runtime.nodes.flatMap((n) => n.choices ?? []);
    expect(choices.map((c) => c.text)).not.toContain("继续");
    const counts = new Map<string, number>();
    for (const c of choices) counts.set(c.text, (counts.get(c.text) ?? 0) + 1);
    expect([...counts].filter(([, n]) => n > 1)).toEqual([]);
    for (const n of exp.runtime.nodes.filter((x) => x.type === "intimate")) {
      const accept = n.choices!.find((c) => c.role === "accept" || c.id?.endsWith("_go"))!;
      expect((n.text ?? "").startsWith(accept.text)).toBe(false);
    }
    expect(exp.style).toEqual([]);
  });

  it("varies intimate titles per partner instead of one template", async () => {
    const two = outline.replace("@nsfw(romance; with=布洛姆·霍尔特)", "@nsfw(romance; with=布洛姆·霍尔特) @nsfw(romance; with=葳恩)");
    const res = await runPipeline(analyzeOutline(two, { chain: readChainSource(join(PACKS, "ch01_elven_border_tavern"))! }), { seed: "titles", candidates: 1 });
    const titles = res.pack.tables.nsfw_beats.map((n) => n.title as string);
    expect(titles).toHaveLength(2);
    expect(titles[0]!.replace("布洛姆·霍尔特", "X")).not.toBe(titles[1]!.replace("葳恩", "X"));
  });
});
