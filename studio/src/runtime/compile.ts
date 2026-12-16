// Compiles a Studio pack (internal model, src/ir) into the runtime content pack defined by
// packs/schema/content-pack.schema.json. Everything the runtime loads goes through here.
import { textOf } from "../core/ids";
import { catalogItem } from "../core/items";
import { isZh, strings, type Strings } from "../i18n/strings";
import { bandsForWeights, sides, tableName, toBranch } from "../core/moral-die";
import type {
  Attack, BossAction, ChapterWrap, Check, Choice, Companion, Condition, Creature, DieSize, Effect, EncounterBoss, Goto, MoralDie, MoralRow,
  Npc, NsfwBeat, Pack, Scene, SceneNode, SrdClass, StatDef, Text, WrapBeat,
} from "../ir/types";
import type {
  Axis, Branch, RtAttack, RtBand, RtBoss, RtBossAction, RtChapter, RtCharacter, RtCheck, RtChoice, RtEffect,
  RtEncounter, RtHotspot, RtItem, RtManifest, RtModifier, RtMoral, RtNode, RtOutcome, RtReq, RtShop, RtWrap, RtWrapBeat, RuntimePack,
} from "./types";
import { RUNTIME_COLLECTIONS } from "./types";
import { genderOf } from "../core/female-only";

/** "female" / "male" when pronouns or the name settle it; left out when unknown. */
function sexOf(c: { id: string; name?: unknown; pronouns?: string }, lang: string): "female" | "male" | undefined {
  const g = genderOf(c, lang);
  return g === "unknown" ? undefined : g;
}

export const RUNTIME_SCHEMA_VERSION = "0.1.1";
export const PC_ID = "pc_default";
export const CONTENT_FILES = RUNTIME_COLLECTIONS.map((c) => `${c}.json`);

const HIT_DIE_AVG: Record<SrdClass, number> = {
  barbarian: 7, fighter: 6, paladin: 6, ranger: 6, bard: 5, cleric: 5, druid: 5, monk: 5,
  rogue: 5, warlock: 5, sorcerer: 4, wizard: 4,
};
const ROLE_MAP = { tank: "tank", striker: "damage", controller: "control", support: "support" } as const;
const DURATION_MAP: Record<string, RtModifier["duration"]> = {
  scene: "scene", encounter: "encounter", short_rest: "short_rest", long_rest: "long_rest", chapter: "long_rest", permanent: "permanent",
};
const RT_STATS = new Set(["charm", "stamina", "stamina_max", "hp", "max_hp", "temp_hp"]);
const ITEM_RULES: Record<string, Omit<RtItem, "id" | "name">> = {
  potion_healing: { value: 50, use: { heal: "2d4+2", action: "action" } },
};

export interface CompileOptions {
  /** Starting inventory; defaults to one Potion of Healing. */
  inventory?: Record<string, number>;
  gold?: number;
}

export interface CompileResult {
  pack: RuntimePack;
  /** Studio constructs the runtime cannot express exactly, and what was emitted instead. */
  notes: string[];
}

export const nodeId = (sceneId: string, localId: string) => `${sceneId}__${localId}`;
export const chapterId = (pack: Pack) => `ch${String(pack.manifest.chapter?.index ?? 1).padStart(2, "0")}`;

export function compileRuntimePack(pack: Pack, opts: CompileOptions = {}): CompileResult {
  return new Compiler(pack, opts).run();
}

class Compiler {
  private readonly t: Pack["tables"];
  private readonly lang: string;
  private readonly notes = new Set<string>();
  private readonly statKind = new Map<string, StatDef>();
  private readonly relTarget = new Map<string, string>();
  private readonly branchGroup = new Map<string, string>();
  private readonly scenes = new Map<string, Scene>();
  private readonly items = new Set<string>();
  private readonly shops = new Map<string, RtShop>();
  private readonly moralTables: Record<string, RtBand[]> = {};
  private readonly defaultDie: DieSize;
  private readonly S: Strings;

  constructor(private readonly pack: Pack, private readonly opts: CompileOptions) {
    this.t = pack.tables;
    this.lang = pack.manifest.language;
    this.S = strings(this.lang);
    for (const s of pack.manifest.stat_defs) this.statKind.set(s.id, s);
    for (const r of this.t.relationships) this.relTarget.set(r.id, r.b);
    for (const b of this.t.branches) this.branchGroup.set(b.id, b.group_id);
    for (const s of this.t.scenes) this.scenes.set(s.id, s);
    this.defaultDie = pack.manifest.moral_die.die;
  }

  run(): CompileResult {
    const characters = this.characters();
    const nodes = this.t.scenes.flatMap((s) => this.scene(s));
    const chapter = this.chapter(nodes);
    const encounters = this.t.encounters.map((e) => this.encounter(e));
    const inventory = this.opts.inventory ?? { potion_healing: 1 };
    for (const id of Object.keys(inventory)) this.items.add(id);
    const items: RtItem[] = [...this.items].sort().map((id) => ({ id, ...(this.S.item[id] ?? catalogItem(id, this.lang) ?? { name: titleCase(id) }), ...(ITEM_RULES[id] ?? {}) }));
    const m = this.pack.manifest;
    const manifest: RtManifest = {
      schema_version: RUNTIME_SCHEMA_VERSION,
      id: m.pack_id,
      version: m.version,
      title: this.text(m.title),
      ...(m.description ? { description: this.text(m.description) } : {}),
      adult_only: true,
      language: m.language,
      ...(m.authors?.length ? { authors: m.authors } : {}),
      license: { content: "See repository LICENSE", srd: "SRD 5.1, CC-BY-4.0", attribution: m.attribution },
      entry: { chapter: chapter.id },
      start: {
        pc: PC_ID,
        party: m.continues?.party.filter((id) => characters.some((c) => c.id === id && c.kind === "companion")) ?? [],
        inventory,
        gold: this.opts.gold ?? 10,
        flags: this.startFlags(),
        alignment: { good_evil: 0, law_chaos: 0 },
        ...(m.continues ? { carry: { from_pack: m.continues.from_pack, flags: m.continues.flags.map((f) => f.id), characters: m.continues.characters } } : {}),
      },
      content: CONTENT_FILES,
      moral_die: `1${this.defaultDie}`,
      moral_tables: Object.fromEntries(Object.entries(this.moralTables).sort(([a], [b]) => a.localeCompare(b))),
      factions: (m.factions ?? []).map((f) => ({ id: f.id, name: this.text(f.name), initial: 0, ...(f.description ? { description: this.text(f.description) } : {}) })),
      ...(m.build ? {
        build: {
          tool: m.build.tool ?? "ero-studio",
          ...(m.build.tool_version ? { tool_version: m.build.tool_version } : {}),
          ...(m.build.seed ? { seed: m.build.seed } : {}),
          ...(m.build.generators ? { generators: m.build.generators } : {}),
          ...(m.build.outline_sha256 ? { source_sha256: m.build.outline_sha256 } : {}),
        },
      } : {}),
    };
    const shops = [...this.shops.values()].sort((a, b) => a.id.localeCompare(b.id));
    return { pack: { manifest, characters, chapters: [chapter], nodes, encounters, items, ...(shops.length ? { shops } : {}) }, notes: [...this.notes].sort() };
  }

  private note(msg: string) {
    this.notes.add(msg);
  }

  private text(t: Text | undefined): string {
    return textOf(t, this.lang);
  }

  private startFlags(): Record<string, unknown> {
    // Every flag, defaults included: a later chapter that continues this pack reads its flag list from here.
    return Object.fromEntries(this.t.flags.map((f) => [f.id, f.default]));
  }

  // ---------------------------------------------------------------- characters

  private characters(): RtCharacter[] {
    const m = this.pack.manifest;
    const stat = (id: string) => this.statKind.get(id)?.default ?? 0;
    const staminaMax = this.statKind.get("stamina")?.max ?? 10;
    const resources = { charm: stat("charm"), stamina: stat("stamina"), stamina_max: Math.max(1, Math.min(staminaMax, stat("stamina") || staminaMax)) };
    const level = m.protagonist.start_level;
    const pc: RtCharacter = {
      id: PC_ID,
      kind: "pc",
      name: m.protagonist.name ?? this.S.pcName,
      age: 27,
      ancestry: m.protagonist.default_ancestry ?? "human",
      appearance: "human",
      class: "fighter",
      level,
      hp_per_level: 6,
      abilities: { str: 15, dex: 12, con: 13, int: 8, wis: 10, cha: 14 },
      proficiencies: { skills: ["athletics", "persuasion", "insight", "perception"], saves: ["str", "con"] },
      ac: 16,
      hp: 11 + (level - 1) * 7,
      attacks: [{ id: "longsword", name: this.S.attack("longsword", "Longsword"), ability: "str", proficient: true, damage: "1d8", damage_type: "slashing", range: 5 }],
      features: [{ id: "second_wind", name: this.S.feature.second_wind!, type: "heal", action: "bonus", heal: "1d10+level", uses: 1, recharge: "short_rest", target: "self" }],
      resources,
      combat_role: "tank",
      art: this.artOf(PC_ID, this.t.art_slots.filter((s) => s.subject === PC_ID).map((s) => s.id)),
      bio: this.S.pcBio,
    };
    const npcs = this.t.npcs.map((n) => this.npc(n));
    const companions = this.t.companions.map((c) => this.companion(c, resources));
    const monsters = this.t.bestiary.map((c) => this.monster(c));
    const own = [pc, ...companions, ...npcs, ...monsters];
    // Carried characters keep their previous-chapter record (level, kit, bio); the runtime pack stays standalone.
    const carried = new Map(((m.continues?.inherited ?? []) as unknown as RtCharacter[]).map((c) => [c.id, c]));
    const merged = own.map((c) => carried.get(c.id) ?? c);
    const extra = [...carried.values()].filter((c) => !own.some((o) => o.id === c.id));
    return [...merged, ...extra];
  }

  private artOf(subject: string, slotIds: string[] | undefined): Record<string, string> | undefined {
    const out: Record<string, string> = {};
    for (const id of slotIds ?? []) {
      const slot = this.t.art_slots.find((s) => s.id === id);
      const type = slot?.type ?? id.split(".")[1];
      if (!type || out[type]) continue;
      if (["portrait", "bust", "full"].includes(type)) out[type] = `${subject}.${type}`;
    }
    return Object.keys(out).length ? out : undefined;
  }

  private npc(n: Npc): RtCharacter {
    const block = n.stat_block_id ? this.t.bestiary.find((c) => c.id === n.stat_block_id) : undefined;
    const bio = [n.role, this.text(n.bio), this.text(n.motivation), n.secret ? this.S.secret(this.text(n.secret)) : ""].filter(Boolean).join(isZh(this.lang) ? "。" : ". ");
    return {
      id: n.id,
      kind: "npc",
      name: this.text(n.name),
      age: n.age,
      ancestry: n.ancestry,
      ...(sexOf(n, this.lang) ? { sex: sexOf(n, this.lang)! } : {}),
      abilities: block?.abilities ?? { str: 10, dex: 10, con: 10, int: 10, wis: 10, cha: 12 },
      ac: block?.ac ?? 10,
      hp: block?.hp ?? 4,
      ...(block ? { attacks: block.attacks.map((a) => this.attack(a)) } : {}),
      ...(this.artOf(n.id, n.art_slot_ids) ? { art: this.artOf(n.id, n.art_slot_ids)! } : {}),
      bio,
      ...(this.storybookOf(n.storybook) ? { storybook: this.storybookOf(n.storybook) } : {}),
    };
  }

  private storybookOf(rows: Npc["storybook"]): RtCharacter["storybook"] {
    if (!rows?.length) return undefined;
    return rows.map((s) => {
      const requires = this.reqs(s.requires);
      return { stage: s.stage, text: this.text(s.text), ...(requires.length ? { requires } : {}) };
    });
  }

  private companion(c: Companion, resources: RtCharacter["resources"]): RtCharacter {
    const lean = c.alignment?.lean && c.alignment.lean !== "neutral" ? c.alignment.lean : this.leaningOf(c.id);
    const law = c.alignment?.tags?.includes("lawful") ? 1 : c.alignment?.tags?.includes("chaotic") ? -1 : 0;
    return {
      id: c.id,
      kind: "companion",
      name: this.text(c.name),
      age: c.age,
      ancestry: c.ancestry,
      ...(sexOf(c, this.lang) ? { sex: sexOf(c, this.lang)! } : {}),
      class: c.class,
      level: c.level,
      hp_per_level: HIT_DIE_AVG[c.class],
      proficiency_bonus: c.proficiency_bonus,
      abilities: c.abilities,
      proficiencies: { skills: c.skills, saves: c.saving_throws },
      ac: c.ac,
      hp: c.hp_max,
      attacks: c.attacks.map((a) => this.attack(a)),
      resources,
      combat_role: c.combat_role[0] ? ROLE_MAP[c.combat_role[0]] : "",
      default_mode: c.ai.default_stance,
      ...((lean && lean !== "neutral") || law ? {
        values: { ...(lean && lean !== "neutral" ? { good_evil: lean === "heroic" ? 1 : -1 } : {}), ...(law ? { law_chaos: law } : {}) },
      } : {}),
      ...(this.artOf(c.id, c.art_slot_ids) ? { art: this.artOf(c.id, c.art_slot_ids)! } : {}),
      bio: [this.text(c.bio), this.text(c.motivation)].filter(Boolean).join(isZh(this.lang) ? "" : " "),
      ...(this.storybookOf(c.storybook) ? { storybook: this.storybookOf(c.storybook) } : {}),
    };
  }

  /** Companion leaning is only recorded through branch reactions; infer it from the biggest approval. */
  private leaningOf(companionId: string): string | undefined {
    let best: { path: string; delta: number } | undefined;
    for (const b of this.t.branches) {
      const r = b.companion_reactions?.find((x) => x.companion === companionId);
      if (r && b.path !== "neutral" && (!best || r.delta > best.delta)) best = { path: b.path, delta: r.delta };
    }
    return best && best.delta > 0 ? best.path : undefined;
  }

  private monster(c: Creature): RtCharacter {
    return {
      id: c.id,
      kind: "monster",
      name: this.text(c.name),
      abilities: c.abilities,
      ac: c.ac,
      hp: c.hp,
      xp: c.xp,
      attacks: c.attacks.map((a) => this.attack(a)),
      ...(c.spells?.length ? { spells: c.spells, spell_slots: c.spell_slots ?? {}, ...(c.spellcasting_ability ? { spellcasting_ability: c.spellcasting_ability } : {}) } : {}),
      ...(c.condition_immunities?.length ? { condition_immunities: c.condition_immunities } : {}),
      ...(c.srd_source ? { srd: c.srd_source } : {}),
    };
  }

  private bossAction(a: BossAction): RtBossAction {
    const { name, bark, ...rest } = a;
    return { ...rest, name: this.text(name), ...(bark ? { bark: this.text(bark) } : {}) };
  }

  private boss(b: EncounterBoss): RtBoss {
    return {
      ref: b.creature_id,
      ...(b.intro_bark ? { intro_bark: this.text(b.intro_bark) } : {}),
      ...(b.phases?.length
        ? {
            phases: b.phases.map((ph) => ({
              id: ph.id,
              ...(ph.name ? { name: this.text(ph.name) } : {}),
              ...(ph.at_hp_fraction !== undefined ? { at_hp_fraction: ph.at_hp_fraction } : { at_round: ph.at_round }),
              bark: this.text(ph.bark),
              effects: (ph.effects ?? []).map(({ creature_id, label, ...fx }) => ({ ...fx, ...(creature_id ? { ref: creature_id } : {}), ...(label ? { label: this.text(label) } : {}) })),
            })),
          }
        : {}),
      ...(b.legendary ? { legendary: { per_round: b.legendary.per_round, actions: b.legendary.actions.map((a) => this.bossAction(a)) } } : {}),
      ...(b.lair ? { lair: { actions: b.lair.actions.map((a) => this.bossAction(a)) } } : {}),
    };
  }

  private attack(a: Attack): RtAttack {
    const m = /^(\d+d\d+)\s*([+-]\s*\d+)?$/.exec(a.damage.replace(/\s+/g, ""));
    const range = a.reach_ft ?? a.range_ft?.[0];
    return {
      id: a.id,
      name: this.text(a.name),
      ...(a.kind === "ranged" ? { ability: "dex" } : a.kind === "melee" ? { ability: "str" } : {}),
      proficient: true,
      to_hit: a.to_hit,
      damage: m ? m[1]! : a.damage,
      ...(m?.[2] ? { damage_bonus: parseInt(m[2].replace(/\s+/g, ""), 10) } : m ? { damage_bonus: 0 } : {}),
      damage_type: a.damage_type,
      ...(range !== undefined ? { range } : {}),
    };
  }

  // ---------------------------------------------------------------- chapter / map

  private chapter(nodes: RtNode[]): RtChapter {
    const entryScene = this.scenes.get(this.pack.manifest.entry.scene) ?? this.t.scenes[0];
    const entryNode = entryScene ? nodeId(entryScene.id, entryScene.entry) : nodes[0]?.id;
    const hotspots: RtHotspot[] = [];
    const others = this.t.scenes.filter((s) => s !== entryScene);
    others.forEach((s, i) => {
      const col = i % 4;
      const row = Math.floor(i / 4);
      const entry = nodeId(s.id, s.entry);
      const requires = [...this.reqs(s.trigger?.requires), ...(s.trigger?.once !== false ? [{ kind: "not" as const, of: { kind: "seen" as const, node: entry } }] : [])];
      const npc = s.trigger?.npc_id ?? this.t.beats.find((b) => b.id === s.beat_id)?.npc_ids?.[0];
      hotspots.push({
        id: `hs_${s.id}`,
        label: this.text(s.title) || s.id,
        rect: [40 + col * 310, 120 + row * 110, 280, 80],
        node: entry,
        kind: npc ? "npc" : "object",
        ...(s.path === "evil" ? { color: "#8a3b4a" } : s.path === "heroic" ? { color: "#c9a24a" } : {}),
        ...(requires.length ? { requires } : {}),
      });
    });
    const entryLoc = this.pack.manifest.entry.location;
    const bg = this.t.locations.find((l) => l.id === entryLoc)?.bg_art_slot ?? `${entryLoc}.scene_bg`;
    const wrapBeat = this.t.beats.find((b) => b.wrap) ?? [...this.t.beats].filter((b) => b.kind === "resolution" && !b.optional).sort((a, b) => a.order - b.order).at(-1);
    const wrapScene = wrapBeat ? this.t.scenes.find((s) => s.beat_id === wrapBeat.id) : undefined;
    const wrapLocal = wrapScene?.nodes.find((n) => n.kind === "end") ?? wrapScene?.nodes.find((n) => n.id === "outro");
    const wrapNode = wrapScene && wrapLocal ? nodeId(wrapScene.id, wrapLocal.id) : undefined;
    return {
      id: chapterId(this.pack),
      title: this.text(this.pack.manifest.chapter?.title ?? this.pack.manifest.title),
      ...(entryNode ? { entry_node: entryNode } : {}),
      ...(wrapNode ? { wrap_node: wrapNode } : {}),
      map: { size: [1280, 720], spawn: [640, 600], background: bg, background_color: "#2b2230", hotspots },
    };
  }

  private encounter(e: Pack["tables"]["encounters"][number]): RtEncounter {
    const xp = e.budget.raw_xp ?? e.enemies.reduce((a, x) => a + (this.t.bestiary.find((c) => c.id === x.creature_id)?.xp ?? 0) * x.count, 0);
    const rewards = this.effects((e.on_victory.effects ?? []).filter((x) => x.op !== "xp"));
    return {
      id: e.id,
      ...(e.name ? { name: this.text(e.name) } : {}),
      difficulty: e.difficulty,
      xp,
      monsters: e.enemies.map((x) => ({ ref: x.creature_id, count: x.count })),
      ...(rewards.length ? { rewards } : {}),
      rules_refs: ["combat_turns", "encounter_difficulty"],
      ...(e.boss ? { boss: this.boss(e.boss) } : {}),
      ...(e.terrain_features?.length ? { terrain: e.terrain_features.map((t) => ({ ...t, name: this.text(t.name) })) } : {}),
    };
  }

  // ---------------------------------------------------------------- scenes → nodes

  private wrapBeat(b: WrapBeat): RtWrapBeat {
    return { id: b.id, summary: this.text(b.summary), ...(b.status ? { status: b.status } : {}) };
  }

  /** Structured wrap on type=end. `chapters[].wrap_node` points at this node. Synthesize if the stub/LLM omitted it. */
  private wrap(w: ChapterWrap | undefined, fallback: string): RtWrap | undefined {
    if (!w) {
      // Stub wrap scenes are recap text only; fill the structured contract here so wrap_node is a real wrap.
      return { recap: fallback, closed: [{ id: "chapter", status: "resolved", summary: fallback }], continuing: [{ id: "road_ahead", summary: this.S.wrapRoad }], handoff: this.S.wrapHandoff(this.pack.manifest.chapter?.index ?? 1) };
    }
    return {
      recap: this.text(w.recap) || fallback,
      closed: w.closed.map((b) => this.wrapBeat(b)),
      continuing: w.continuing.map((b) => this.wrapBeat(b)),
      handoff: this.text(w.handoff) || this.S.wrapHandoff(this.pack.manifest.chapter?.index ?? 1),
    };
  }

  private goto(sceneId: string, g: Goto | undefined): string | undefined {
    if (!g || g.end) return undefined;
    const s = g.scene ?? sceneId;
    const target = g.node ?? this.scenes.get(s)?.entry;
    return target ? nodeId(s, target) : undefined;
  }

  private speaker(s: string | undefined): string | undefined {
    if (!s || s === "narrator") return undefined;
    if (s === "pc") return PC_ID;
    return s;
  }

  private scene(sc: Scene): RtNode[] {
    const out: RtNode[] = [];
    const isEntry = sc.id === this.pack.manifest.entry.scene;
    for (const n of sc.nodes) {
      const base: RtNode = { id: nodeId(sc.id, n.id) };
      const speaker = this.speaker(n.speaker);
      if (speaker) base.speaker = speaker;
      if (n.portrait_slot) base.portrait = n.portrait_slot;
      if (sc.bg_art_slot) base.background = sc.bg_art_slot;
      let effects = this.effects(n.effects);
      if (isEntry && n.id === sc.entry) effects = [...this.relationshipSeeds(), ...effects];
      if (effects.length) base.effects = effects;
      const next = this.goto(sc.id, n.next);
      switch (n.kind) {
        case "line":
          // An explicit empty `next` returns to the chapter hub (runtime scene_runner._enter("")).
          out.push({ ...base, type: "dialogue", text: this.text(n.text), ...(next ? { next } : n.next?.end ? { next: "" } : {}) });
          break;
        case "choice":
          out.push({ ...base, type: "dialogue", text: this.text(n.text), choices: (n.choices ?? []).map((c) => this.choice(sc, n, c)) });
          break;
        case "check": {
          const c = this.t.checks.find((x) => x.id === n.check_id);
          if (!c) break;
          const { check, on_success, on_failure } = this.checkParts(sc, c, n.on_success, n.on_failure);
          out.push({ ...base, type: "check", text: this.text(n.text) || this.checkLabel(c), check, on_success, on_failure });
          break;
        }
        case "encounter": {
          const e = this.t.encounters.find((x) => x.id === n.encounter_id);
          if (!e) break;
          const outcome = (o: { goto?: Goto; effects?: Effect[] } | undefined): RtOutcome => {
            const fx = this.effects(o?.effects?.filter((x) => x.op !== "xp" && x.op !== "gold"));
            const nx = this.goto(sc.id, o?.goto);
            return { ...(fx.length ? { effects: fx } : {}), ...(nx ? { next: nx } : {}) };
          };
          if (e.on_flee) this.note("encounter on_flee is not supported by the runtime; fleeing is handled by combat rules");
          out.push({ ...base, type: "combat", text: this.text(n.text) || this.text(e.name) || this.S.combat, encounter: e.id, on_victory: outcome(e.on_victory), on_defeat: outcome(e.on_defeat), rules_refs: ["combat_turns"] });
          break;
        }
        case "nsfw": {
          const nb = this.t.nsfw_beats.find((x) => x.id === n.nsfw_beat_id);
          if (nb) out.push(this.intimate(sc, n, nb, base));
          break;
        }
        case "switch":
          out.push({ ...base, type: "dialogue", text: this.text(n.text) || "…", choices: this.switchChoices(sc, n) });
          this.note("switch nodes compile to dialogue nodes whose single visible choice is picked by requirements (hidden_if_locked)");
          break;
        case "moral": {
          const beat = this.t.beats.find((b) => b.id === sc.beat_id);
          const md = n.moral_die ?? beat?.moral_die;
          if (!md) break;
          out.push({
            ...base,
            type: "moral",
            text: this.text(n.text) || this.S.moralPrompt,
            moral: this.moralCfg(md),
            moral_branches: this.branchesFrom(sc, md.table, undefined, next),
            roll_text: this.S.moralRoll,
          });
          break;
        }
        case "end": {
          const text = this.text(n.text) || this.S.chapterEnds;
          const wrap = this.wrap(n.wrap, text);
          out.push({ ...base, type: "end", text, ...(wrap ? { wrap } : {}) });
          break;
        }
        case "shop": {
          if (!n.shop) break;
          const prev = this.shops.get(n.shop.id);
          const stock = [...(prev?.stock ?? [])];
          for (const st of n.shop.stock) {
            this.items.add(st.item);
            if (!stock.some((x) => x.item === st.item)) stock.push({ item: st.item, ...(st.price !== undefined ? { price: st.price } : {}) });
          }
          const keeper = n.shop.keeper ?? prev?.keeper;
          this.shops.set(n.shop.id, { id: n.shop.id, name: this.text(n.shop.name), ...(keeper ? { keeper } : {}), stock });
          out.push({ ...base, type: "shop", text: this.text(n.text), shop: n.shop.id, ...(next ? { next } : {}) });
          break;
        }
      }
    }
    return out;
  }

  private relationshipSeeds(): RtEffect[] {
    return this.t.relationships
      .filter((r) => r.initial !== 0 && (r.a === "pc" || r.a === PC_ID))
      .map((r) => ({ kind: "relationship" as const, npc: r.b, delta: r.initial }));
  }

  private checkLabel(c: Check): string {
    return `${(c.skill ?? c.ability).replace(/_/g, " ")} DC ${c.dc}`;
  }

  private switchChoices(sc: Scene, n: SceneNode): RtChoice[] {
    const cases = n.cases ?? [];
    const out: RtChoice[] = [];
    const earlier: RtReq[][] = [];
    cases.forEach((cs, i) => {
      const own = this.reqs(cs.when);
      const requires = [...own, ...earlier.map((r) => negate(and(r)))];
      earlier.push(own);
      const next = this.goto(sc.id, cs.goto);
      out.push({ id: `${n.id}_case${i}`, text: this.text(cs.label) || this.S.continue, ...(requires.length ? { requires } : {}), hidden_if_locked: true, ...(next ? { next } : {}) });
    });
    const fallback = this.goto(sc.id, n.next);
    const requires = earlier.map((r) => negate(and(r)));
    out.push({ id: `${n.id}_default`, text: this.text(n.default_label) || this.S.continue, ...(requires.length ? { requires } : {}), hidden_if_locked: true, ...(fallback ? { next: fallback } : {}) });
    return out;
  }

  private choice(sc: Scene, node: SceneNode, c: Choice): RtChoice {
    const requires = this.reqs(c.requires);
    let effects: RtEffect[] = [];
    let id = c.id;
    let exclusive: string | undefined;
    for (const e of c.effects ?? []) {
      if (e.op === "branch") {
        const b = this.t.branches.find((x) => x.id === e.branch);
        if (!b) continue;
        id = b.id;
        exclusive = b.group_id;
        effects.push(...this.branchCommit(b));
      } else {
        effects.push(...this.effects([e]));
      }
    }
    if (c.once) {
      const flag = `once_${sc.id}_${node.id}_${c.id}`;
      requires.push({ kind: "not_flag", flag });
      effects = [{ kind: "flag", flag, value: true }, ...effects];
    }
    const tags = [...(c.path && c.path !== "neutral" ? [c.path] : []), ...(c.alignment ?? [])];
    const hint = this.text(c.hint);
    const out: RtChoice = {
      id,
      text: this.text(c.text),
      ...(hint ? { hint } : {}),
      ...(requires.length ? { requires } : {}),
      ...(requires.length && !c.show_locked ? { hidden_if_locked: true } : {}),
      ...(exclusive ? { exclusive } : {}),
      ...(effects.length ? { effects } : {}),
      ...(tags.length ? { tags } : {}),
    };
    const next = this.goto(sc.id, c.goto);
    if (c.check_id) {
      const check = this.t.checks.find((x) => x.id === c.check_id);
      if (check) {
        const parts = this.checkParts(sc, check, c.on_success ?? c.goto, c.on_failure ?? c.goto);
        out.check = { ...parts.check, ...(node.speaker && node.speaker !== "narrator" && parts.check.ability === "cha" && this.isCharacter(node.speaker) ? { target: node.speaker } : {}) };
        out.on_success = parts.on_success;
        out.on_failure = parts.on_failure;
      }
    } else if (next) {
      out.next = next;
    }
    return out;
  }

  private isCharacter(id: string): boolean {
    return this.t.npcs.some((n) => n.id === id) || this.t.companions.some((c) => c.id === id);
  }

  private branchCommit(b: Pack["tables"]["branches"][number]): RtEffect[] {
    // The group flag records the choice so a chapter that continues this pack can read it.
    const out: RtEffect[] = [{ kind: "flag", flag: b.group_id, value: b.id }, ...this.effects(b.on_commit)];
    for (const r of b.companion_reactions ?? []) {
      out.push({ kind: "relationship", npc: r.companion, delta: r.delta });
      if (r.leaves_below !== undefined) {
        out.push({
          kind: "if",
          requires: [{ kind: "in_party", companion: r.companion }, { kind: "relationship", npc: r.companion, op: "<", value: r.leaves_below }],
          then: [{ kind: "dismiss", companion: r.companion }, { kind: "journal", text: this.S.leavesParty(this.nameOf(r.companion)) }],
        });
      }
    }
    return out;
  }

  private nameOf(id: string): string {
    const c = this.t.companions.find((x) => x.id === id) ?? this.t.npcs.find((x) => x.id === id);
    return c ? this.text(c.name) : id;
  }

  private checkParts(sc: Scene, c: Check, onSuccess: Goto | undefined, onFailure: Goto | undefined): { check: RtCheck; on_success: RtOutcome; on_failure: RtOutcome } {
    const check: RtCheck = {
      ...(c.kind === "save" ? { save: c.ability } : c.skill ? { skill: c.skill } : { ability: c.ability }),
      dc: c.dc,
      ...(c.roller === "best_in_party" ? { actor: "party_best" } : {}),
      ...(c.roller === "all" || c.kind === "group" ? { group: true } : {}),
      ...(c.opponent && this.isCharacter(c.opponent) ? { target: c.opponent } : {}),
      ...(c.moral_die ? { moral: this.moralCfg(c.moral_die) } : {}),
    };
    if (c.kind === "contest") this.note("contest checks compile to a fixed DC check (the runtime has no opposed rolls outside combat)");
    if (c.advantage_if || c.disadvantage_if) this.note("conditional advantage on checks is not supported; grant it with a modifier effect instead");
    if (c.crit_success || c.crit_failure) this.note("critical check outcomes are folded into success/failure");
    if (c.stat_bonus?.length) this.note("check stat_bonus (charm) is applied by the runtime's social-check rules, not per check");
    const nextOk = this.goto(sc.id, onSuccess);
    const nextFail = this.goto(sc.id, onFailure);
    const on_success = this.outcome(c.success.text, c.success.effects, nextOk);
    const on_failure = this.outcome(c.failure.text, c.failure.effects, nextFail);
    if (c.moral_die) {
      const okB = this.branchesFrom(sc, c.moral_die.table, "success", undefined);
      const failB = this.branchesFrom(sc, c.moral_die.table, "failure", undefined);
      if (Object.keys(okB).length) on_success.moral_branches = okB;
      if (Object.keys(failB).length) on_failure.moral_branches = failB;
    }
    return { check, on_success, on_failure };
  }

  private outcome(text: Text | undefined, effects: Effect[] | undefined, next: string | undefined): RtOutcome {
    const fx = this.effects(effects);
    const tx = this.text(text);
    return { ...(tx ? { text: tx } : {}), ...(fx.length ? { effects: fx } : {}), ...(next ? { next } : {}) };
  }

  private moralCfg(md: MoralDie): RtMoral {
    const die = md.die ?? this.defaultDie;
    const name = tableName(md.weights, die);
    this.moralTables[name] ??= bandsForWeights(md.weights, sides(die));
    if (md.shifts?.length) this.note("conditional moral-die weight shifts are not supported; use moral modifiers (key moral / moral.<axis>) instead");
    if (md.alignment_bias === false) this.note("alignment_bias: false is not supported; the runtime always adds alignment / 25");
    return { axis: "good_evil", ...(die !== this.defaultDie ? { die: `1${die}` } : {}), table: name };
  }

  /** Moral table rows → runtime moral_branches (good → heroic). `check` filters rows by check result. */
  private branchesFrom(sc: Scene, rows: MoralRow[], check: "success" | "failure" | undefined, fallbackNext: string | undefined): Partial<Record<Branch, RtOutcome>> {
    const out: Partial<Record<Branch, RtOutcome>> = {};
    const matches = (r: MoralRow) => !check || !r.check || r.check === "any" || r.check === check || r.check === `crit_${check}`;
    for (const r of rows.filter(matches)) {
      const keys: Branch[] = r.moral === "any" ? ["heroic", "grey", "evil"] : [toBranch(r.moral)];
      for (const k of keys) {
        if (out[k]) continue;
        out[k] = this.outcome(r.text, r.effects, this.goto(sc.id, r.goto) ?? fallbackNext);
      }
    }
    return out;
  }

  private intimate(sc: Scene, n: SceneNode, nb: NsfwBeat, base: RtNode): RtNode {
    const costs = nb.costs ?? [];
    const staminaCost = -costs.filter((e) => e.op === "stat" && e.stat === "stamina").reduce((a, e) => a + (e as { delta: number }).delta, 0);
    const otherCosts = this.effects(costs.filter((e) => !(e.op === "stat" && e.stat === "stamina")));
    const okNext = this.goto(sc.id, n.on_success);
    const failNext = this.goto(sc.id, n.on_failure);
    const moral = nb.moral_die ? this.moralCfg(nb.moral_die) : undefined;
    const branches = nb.moral_die ? this.branchesFrom(sc, nb.moral_die.table, undefined, undefined) : undefined;
    // The moral die colours what happened, so it only rides on a successful proposal.
    const withBranches = (o: RtOutcome): RtOutcome => (branches && Object.keys(branches).length ? { ...o, moral_branches: branches } : o);
    const tags = nb.module ? [...new Set([...nb.tags, "mod_side", ...nb.module.kinds.map((k) => `mod_${k}`)])] : nb.tags;
    const choices: RtChoice[] = [];
    const make = (id: string, label: string, checkId: string | undefined, extra: Effect[] | undefined, requires?: Condition): RtChoice => {
      const ch = checkId ? this.t.checks.find((x) => x.id === checkId) : undefined;
      const effects = [...otherCosts, ...this.effects(extra)];
      const reqs = this.reqs(requires);
      const c: RtChoice = {
        id,
        role: "accept",
        text: label,
        ...(reqs.length ? { requires: reqs } : {}),
        ...(staminaCost > 0 ? { stamina_cost: staminaCost } : {}),
        ...(effects.length ? { effects } : {}),
        tags,
      };
      const success = this.outcome(nb.outcomes.success.text, [...(ch?.success.effects ?? []), ...nb.outcomes.success.effects], okNext);
      if (ch) {
        const parts = this.checkParts(sc, { ...ch, moral_die: undefined }, undefined, undefined);
        c.check = { ...parts.check, ...(moral ? { moral } : {}), ...(nb.participants[0] && parts.check.ability === "cha" ? { target: nb.participants[0] } : {}) };
        if (ch.skill && !c.check.target && nb.participants[0] && ["persuasion", "deception", "intimidation", "performance"].includes(ch.skill)) c.check.target = nb.participants[0];
        c.on_success = withBranches(success);
        c.on_failure = this.outcome(nb.outcomes.failure.text, [...(ch.failure.effects ?? []), ...nb.outcomes.failure.effects], failNext);
      } else {
        if (moral) {
          c.moral = moral;
          c.moral_branches = branches;
        }
        c.effects = [...(c.effects ?? []), ...(success.effects ?? [])];
        if (okNext) c.next = okNext;
      }
      return c;
    };
    if (nb.mechanic.type === "choice" && nb.mechanic.approaches?.length) {
      for (const a of nb.mechanic.approaches) choices.push(make(a.id, this.text(a.label), a.check_id, a.effects, a.requires));
    } else {
      // The hub already showed the title; the accept choice is the PC's move.
      const label = this.text(this.t.checks.find((x) => x.id === nb.mechanic.check_id)?.label);
      choices.push(make(`${nb.id}_go`, label || this.text(nb.title), nb.mechanic.check_id, undefined));
    }
    const back = this.goto(sc.id, n.next);
    const alt = nb.alternate;
    const altCheck = alt.check_id ? this.t.checks.find((x) => x.id === alt.check_id) : undefined;
    const altChoice: RtChoice = { id: `${nb.id}_alternate`, role: "alternate", text: this.text(alt.label) };
    if (altCheck) {
      altChoice.check = { ...this.checkParts(sc, { ...altCheck, moral_die: undefined }, undefined, undefined).check, ...(nb.participants[0] ? { target: nb.participants[0] } : {}) };
      altChoice.on_success = this.outcome(alt.success.text, alt.success.effects, back);
      altChoice.on_failure = this.outcome(alt.failure.text, alt.failure.effects, back);
    } else {
      const fx = this.effects(alt.success.effects);
      if (fx.length) altChoice.effects = fx;
      if (back) altChoice.next = back;
    }
    choices.push(altChoice);
    const refuseFx = this.effects(nb.refusal.effects);
    const refuseText = this.text(nb.refusal.text);
    choices.push({
      id: `${nb.id}_refuse`,
      role: "refuse",
      text: this.text(nb.refusal.label) || this.S.refuse,
      effects: [...refuseFx, ...(refuseText ? [{ kind: "journal" as const, text: refuseText }] : [])],
      ...(back ? { next: back } : {}),
    });
    const slot = nb.art_slot_ids?.[0];
    return {
      ...base,
      type: "intimate",
      speaker: nb.participants[0],
      text: [this.text(nb.title), capitalize(this.text(nb.summary))].filter(Boolean).join(isZh(this.lang) ? "：" : ". "),
      ...(slot ? { background: slot } : {}),
      consent: true,
      participants: [PC_ID, ...nb.participants],
      tags,
      choices,
      rules_refs: ["house_intimacy"],
    };
  }

  // ---------------------------------------------------------------- effects / requirements

  private effects(list: Effect[] | undefined): RtEffect[] {
    return mergeEffects((list ?? []).flatMap((e) => this.effect(e)));
  }

  private effect(e: Effect): RtEffect[] {
    switch (e.op) {
      case "stat": {
        const def = this.statKind.get(e.stat);
        if (def?.kind === "alignment") return [{ kind: "alignment", axis: e.stat as Axis, delta: e.delta }];
        if (def?.kind === "reputation" && def.faction) return [{ kind: "reputation", faction: def.faction, delta: e.delta }];
        if (RT_STATS.has(e.stat)) return [{ kind: "stat", stat: e.stat as "charm", delta: e.delta, ...(e.target && e.target !== "pc" ? { target: e.target } : {}) }];
        this.note(`stat "${e.stat}" has no runtime equivalent and was dropped`);
        return [];
      }
      case "modifier": {
        const key = modifierKey(e.key);
        if (!key) {
          this.note(`modifier key "${e.key}" has no runtime equivalent and was dropped`);
          return [];
        }
        return [{
          kind: "modifier",
          ...(e.target !== "pc" ? { target: e.target } : {}),
          modifier: { ...(e.id ? { id: e.id } : {}), key, value: e.delta, duration: DURATION_MAP[e.duration] ?? "long_rest", ...(e.label ? { label: this.text(e.label) } : {}) },
        }];
      }
      case "advantage": {
        const key = modifierKey(e.key);
        if (!key) return [];
        return [{ kind: "modifier", ...(e.target !== "pc" ? { target: e.target } : {}), modifier: { key, mode: e.mode === "advantage" ? "adv" : "dis", duration: DURATION_MAP[e.duration] ?? "scene", uses: 1 } }];
      }
      case "flag":
        if (e.mode === "add") this.note("flag mode \"add\" is not supported; the value is set instead");
        return [{ kind: "flag", flag: e.flag, value: e.value }];
      case "relationship": {
        const npc = this.relTarget.get(e.relationship);
        if (!npc) return [];
        return [{ kind: "relationship", npc, delta: e.delta }];
      }
      case "hp": {
        const target = e.target !== "pc" ? { target: e.target } : {};
        if (e.kind === "temp") return [{ kind: "stat", stat: "temp_hp", delta: typeof e.amount === "number" ? e.amount : 0, ...target }];
        return [{ kind: e.kind === "damage" ? "damage" : "heal", dice: String(e.amount), ...target }];
      }
      case "item":
        this.items.add(e.item);
        return [{ kind: "item", item: e.item, count: e.count }];
      case "gold":
        return [{ kind: "gold", delta: e.delta }];
      case "xp":
        return [{ kind: "xp", amount: e.amount }];
      case "companion":
        return [{ kind: e.action === "join" ? "recruit" : "dismiss", companion: e.companion }];
      case "branch": {
        const group = this.branchGroup.get(e.branch);
        const b = this.t.branches.find((x) => x.id === e.branch);
        if (!group || !b) return [];
        return [{ kind: "exclusive", group, choice: e.branch }, ...this.branchCommit(b)];
      }
    }
  }

  private reqs(c: Condition | undefined): RtReq[] {
    if (!c) return [];
    if ("all" in c) return c.all.flatMap((x) => this.reqs(x));
    if ("any" in c) return [{ kind: "any", of: c.any.map((x) => and(this.reqs(x))) }];
    if ("not" in c) return [negate(and(this.reqs(c.not)))];
    if ("flag" in c) {
      const out: RtReq[] = [];
      if (c.eq === false) out.push({ kind: "not_flag", flag: c.flag });
      else if (c.eq === undefined || c.eq === true) {
        if (c.gte === undefined && c.lte === undefined) out.push({ kind: "flag", flag: c.flag });
      } else out.push({ kind: "flag", flag: c.flag, value: c.eq });
      if (c.gte !== undefined || c.lte !== undefined) this.note("numeric flag comparisons are not supported; use stats, relationships or reputation");
      return out;
    }
    if ("stat" in c) {
      const def = this.statKind.get(c.stat);
      const mk = (op: ">=" | "<=", value: number): RtReq => {
        if (def?.kind === "alignment") return { kind: "alignment", axis: c.stat as Axis, op, value };
        if (def?.kind === "reputation" && def.faction) return { kind: "reputation", faction: def.faction, op, value };
        return { kind: "stat", stat: c.stat, op, value, ...(c.target && c.target !== "pc" ? { target: c.target } : {}) };
      };
      return [...(c.gte !== undefined ? [mk(">=", c.gte)] : []), ...(c.lte !== undefined ? [mk("<=", c.lte)] : [])];
    }
    if ("relationship" in c) {
      const npc = this.relTarget.get(c.relationship);
      if (!npc) return [];
      return [
        ...(c.gte !== undefined ? [{ kind: "relationship" as const, npc, op: ">=" as const, value: c.gte }] : []),
        ...(c.lte !== undefined ? [{ kind: "relationship" as const, npc, op: "<=" as const, value: c.lte }] : []),
      ];
    }
    if ("companion_in_party" in c) return [{ kind: "in_party", companion: c.companion_in_party }];
    if ("branch" in c) {
      const group = this.branchGroup.get(c.branch);
      if (!group) return [];
      const is: RtReq = { kind: "exclusive_is", group, choice: c.branch };
      return [c.chosen === false ? negate(is) : is];
    }
    if ("branch_group" in c) {
      const open: RtReq = { kind: "exclusive_open", group: c.branch_group };
      return [c.decided === false ? open : negate(open)];
    }
    if ("path" in c) {
      const m = this.pack.manifest.morality;
      return c.path === "heroic"
        ? [{ kind: "alignment", axis: "good_evil", op: ">=", value: m.heroic_at ?? 25 }]
        : [{ kind: "alignment", axis: "good_evil", op: "<=", value: m.evil_at ?? -25 }];
    }
    return [];
  }
}

function modifierKey(key: string): string | undefined {
  const [kind, arg] = key.split(":");
  switch (kind) {
    case "ability": return `check.${arg}`;
    case "skill": return `skill.${arg}`;
    case "save": return arg ? `save.${arg}` : "save.all";
    case "attack": case "damage": case "ac": case "initiative": return kind;
    default: return undefined;
  }
}

function negate(r: RtReq): RtReq {
  return r.kind === "not" ? r.of : { kind: "not", of: r };
}

/** AND of requirements as one requirement: the runtime has `any`/`not` but no `all`, so use De Morgan. */
function and(list: RtReq[]): RtReq {
  if (list.length === 1) return list[0]!;
  if (list.length === 0) return { kind: "not", of: { kind: "any", of: [] } };
  return { kind: "not", of: { kind: "any", of: list.map(negate) } };
}

/** Sum repeated deltas on the same target (e.g. a check's charm +1 and the scene's charm +1). */
function mergeEffects(list: RtEffect[]): RtEffect[] {
  const out: RtEffect[] = [];
  const keyOf = (e: RtEffect): string | undefined => {
    switch (e.kind) {
      case "stat": return `stat|${e.target ?? "pc"}|${e.stat}`;
      case "alignment": return `alignment|${e.axis}`;
      case "reputation": return `reputation|${e.faction}`;
      case "relationship": return `relationship|${e.npc}`;
      case "gold": return "gold";
      default: return undefined;
    }
  };
  const at = new Map<string, number>();
  for (const e of list) {
    const k = keyOf(e);
    const i = k === undefined ? undefined : at.get(k);
    if (k !== undefined && i !== undefined) {
      const prev = out[i] as { delta: number };
      out[i] = { ...out[i]!, delta: prev.delta + (e as { delta: number }).delta } as RtEffect;
      continue;
    }
    if (k !== undefined) at.set(k, out.length);
    out.push(e);
  }
  return out.filter((e) => keyOf(e) === undefined || (e as { delta: number }).delta !== 0);
}

function capitalize(s: string): string {
  return s ? s[0]!.toUpperCase() + s.slice(1) : s;
}

function titleCase(id: string): string {
  return id.split("_").map((w) => (w ? w[0]!.toUpperCase() + w.slice(1) : w)).join(" ");
}
