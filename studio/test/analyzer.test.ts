import { describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";

describe("analyzeOutline", () => {
  it("parses headings, kinds and inline tags", () => {
    const sheet = analyzeOutline(`# Test Chapter
level: 2
party_size: 3

## [intro] Arrival
@loc(Inn:the_inn, interior) Meet @npc(Mira:mira, elf, bard, age=150).
@check(persuasion DC14, label=Charm her)

## [recruit] Joins
@companion(Tor:tor, class=fighter, role=tank, leaning=evil) @fight(hard: bandit x3; wolf)
@nsfw(dance; with=Mira; intensity=3)
`);
    expect(sheet.meta).toMatchObject({ title: "Test Chapter", level: 2, party_size: 3, pack_id: "test_chapter" });
    expect(sheet.beats.map((b) => b.kind)).toEqual(["intro", "recruit"]);
    const [b1, b2] = sheet.beats;
    expect(b1!.location_ids).toEqual(["the_inn"]);
    expect(b1!.checks[0]).toMatchObject({ skill: "persuasion", dc: 14, label: "Charm her" });
    expect(sheet.npcs[0]).toMatchObject({ id: "mira", ancestry: "elf", role: "bard", age: 150 });
    expect(sheet.companions[0]).toMatchObject({ id: "tor", class: "fighter", roles: ["tank"], leaning: "evil" });
    expect(b2!.location_ids).toEqual(["the_inn"]);
    expect(b2!.fights[0]).toEqual({ difficulty: "hard", enemies: [{ hint: "bandit", count: 3 }, { hint: "wolf" }] });
    expect(b2!.nsfw[0]).toMatchObject({ tags: ["dance"], with: ["mira"], intensity: 3, framing: "warm" });
  });

  it("parses moral branches, path locks, variants and the moral die", () => {
    const sheet = analyzeOutline(`# M
## [hook] Offer
@loc(Hall:hall) @faction(Guard:guard, favours=heroic)
@branch(title=The offer; heroic: Refuse; evil/chaotic: Accept)
@variant(heroic: The guard salutes; evil: The guard spits)
@moral(d8, good=1, grey=2, evil=5)
@check(intimidation hard, evil=4, good=1)

## [side] Dark deed
@path(evil)
@npc(Kerr:kerr)
@nsfw(leverage; with=Kerr)
`);
    const [hook, deed] = sheet.beats;
    expect(sheet.meta.factions).toEqual([{ id: "guard", name: "Guard", favours: "heroic" }]);
    expect(hook!.branches[0]).toEqual({
      title: "The offer",
      options: [
        { path: "heroic", alignment: [], title: "Refuse" },
        { path: "evil", alignment: ["chaotic"], title: "Accept" },
      ],
    });
    expect(hook!.variants).toEqual([{ path: "heroic", summary: "The guard salutes" }, { path: "evil", summary: "The guard spits" }]);
    expect(hook!.moral).toEqual({ die: "d8", weights: { good: 1, grey: 2, evil: 5 } });
    expect(hook!.checks[0]).toMatchObject({ skill: "intimidation", difficulty: "hard", moral: { weights: { good: 1, grey: 2, evil: 4 } } });
    expect(hook!.checks[0]!.dc).toBeUndefined();
    expect(deed!.path).toBe("evil");
    expect(deed!.nsfw[0]).toMatchObject({ framing: "dark", path: "evil" });
  });

  it("rejects non-consensual adult content instead of rerouting it", () => {
    const sheet = analyzeOutline(`## [side] X\n@loc(A:a) @npc(B:b) @nsfw(dance; with=B; consent=forced)\n@nsfw(captive, bath; with=B)`);
    const nsfw = sheet.beats[0]!.nsfw;
    expect(nsfw).toHaveLength(1);
    expect(nsfw[0]!.tags).toEqual(["bath"]);
    expect(sheet.warnings.some((w) => w.includes("consent") && w.includes("dropped"))).toBe(true);
    expect(sheet.warnings.some((w) => w.includes("captive"))).toBe(true);
  });

  it("marks dark-but-consensual vocabulary as dark framing", () => {
    const sheet = analyzeOutline(`## [side] X\n@loc(A:a) @npc(B:b) @nsfw(corruption; with=B)\n@nsfw(dance; with=B)`);
    expect(sheet.beats[0]!.nsfw.map((n) => n.framing)).toEqual(["dark", "warm"]);
  });

  it("gives CJK names stable hashed ids and honours explicit ids", () => {
    const a = analyzeOutline(`## 出场\n@loc(精灵酒馆) @npc(莉瑞尔)`);
    const b = analyzeOutline(`## 出场\n@loc(精灵酒馆) @npc(莉瑞尔)`);
    expect(a.npcs[0]!.id).toMatch(/^npc_[0-9a-f]{6}$/);
    expect(a.npcs[0]!.id).toBe(b.npcs[0]!.id);
    expect(a.beats[0]!.kind).toBe("intro");
    const c = analyzeOutline(`## 出场\n@npc(莉瑞尔:liriel)`);
    expect(c.npcs[0]).toMatchObject({ id: "liriel", name: "莉瑞尔" });
  });

  it("splits plain prose into beats with positional kinds", () => {
    const sheet = analyzeOutline("First thing happens.\n\nThen a hook.\n\nA big fight.\n\nIt ends.");
    expect(sheet.beats.map((b) => b.kind)).toEqual(["intro", "hook", "climax", "resolution"]);
  });

  it("round-trips a JSON beat sheet", () => {
    const sheet = analyzeOutline(`## [intro] A\n@loc(X:x)`);
    const again = analyzeOutline(JSON.stringify(sheet));
    expect(again.beats).toEqual(sheet.beats);
    expect(again.locations).toEqual(sheet.locations);
  });
});
