import { cleanAuthorNote, DARK_NSFW_TAGS, normalizeSheet, screenNsfwTags } from "../analyzer/outline";
import { isZh } from "../i18n/strings";
import { applyChain, joinRel, resolveChain, type ChainSource } from "../chain/chain";
import type { RtCharacter } from "../runtime/types";
import type { BeatDraft, BeatSheet, CheckRequest, CompanionDraft, FightRequest, MoralRequest, NpcDraft, NsfwRequest } from "../analyzer/types";
import type { BeatKind, CombatRole, Difficulty, Path, Skill, SrdClass } from "../ir/types";

/**
 * Reads a hand-authored `packs/<id>/studio/` source tree (format "ero-pack": manifest.json,
 * beats.json, characters/, scenes/, encounters/) into a Studio beat sheet, so authored chapters
 * and outline-driven ones are edited through the same key-point table.
 *
 * Only the beat-level intent is carried over (beats, cast, checks, fights, adult beats, moral
 * dice). Authored scene prose stays in scenes/*.json; tools/pack-export remains its compiler.
 */
export function isStudioSourceTree(files: Record<string, string>): boolean {
  const m = files["manifest.json"];
  return !!m && !!files["beats.json"] && /"format"\s*:\s*"ero-pack"/.test(m);
}

export interface ImportResult {
  sheet: BeatSheet;
  warnings: string[];
}

/** Tags that are not rejected outright but need an author to confirm the beat stays consensual. */
const REVIEW_TAGS = /^(predatory|decept|trick|overwhelm|honey_trap)/;

const KIND: Record<string, BeatKind> = {
  debut: "intro", intro: "intro", hook: "hook", recruit: "recruit", side: "side", nsfw: "side",
  tutorial: "climax", climax: "climax", resolution: "resolution", twist: "twist",
};

const PATH: Record<string, Path | undefined> = { any: undefined, neutral: "neutral", hero: "heroic", heroic: "heroic", villain: "evil", evil: "evil" };

const ROLE: Record<string, CombatRole> = { dps: "striker", striker: "striker", tank: "tank", support: "support", healer: "support", control: "controller", controller: "controller" };

/** Faction roles in studio manifests → the path whose choices that faction rewards. */
const FACTION_FAVOURS: Record<string, Path> = { town: "heroic", law: "heroic", guard: "heroic", underworld: "evil", criminal: "evil", cult: "evil" };
const SRD_CLASSES: SrdClass[] = ["barbarian", "bard", "cleric", "druid", "fighter", "monk", "paladin", "ranger", "rogue", "sorcerer", "warlock", "wizard"];

interface SrcBeat {
  id: string; order: number; kind: string; title: string; summary: string; scene: string;
  required?: boolean; path?: string;
  moral_die?: { weight?: number; lean?: "good" | "evil"; check?: string; die?: string };
}
interface SrcCheck { id: string; skill?: string; ability?: string; dc?: number; scene?: string; stakes?: string }
interface SrcNsfw { id: string; title: string; partners: string[]; tags: string[]; scene: string; path?: string; mechanic?: string }
interface SrcBeats {
  chapter?: string; summary?: string; beats: SrcBeat[]; locations?: { id: string; name: string; summary?: string }[];
  paths?: { id: string; summary?: string }[];
  checks?: SrcCheck[]; encounters?: { id: string; target?: string; summary?: string }[]; nsfw_beats?: SrcNsfw[];
}
interface SrcCharacter {
  id: string; kind: string; name: string; nameEn?: string; age?: number; ancestry?: string; role?: string;
  class?: { id?: string } | string; tags?: string[]; faction?: string;
}
interface SrcScene { id: string; location?: string; nodes?: unknown[] }
interface SrcEncounter { id: string; title?: string; location?: string; tutorial?: boolean; enemies?: { id?: string; monster?: string; count?: number }[]; budget?: { target?: string } }

interface SrcContinues { pack?: string; studio?: string; characters?: string[]; flags?: string[]; party?: string[] }

/** The `continues` block of a studio manifest: which previous pack to load (its runtime dir is `studio/..`). */
export function studioContinues(files: Record<string, string>): (SrcContinues & { runtime_dir?: string }) | undefined {
  try {
    const c = (JSON.parse(files["manifest.json"] ?? "{}") as { continues?: SrcContinues }).continues;
    return c ? { ...c, ...(c.studio ? { runtime_dir: joinRel(c.studio, "..") } : {}) } : undefined;
  } catch {
    return undefined;
  }
}

/**
 * `parent` is the previous chapter's runtime pack when the manifest `continues` one;
 * without it, carried characters are missing and the result warns.
 */
export function importStudioSources(files: Record<string, string>, opts: { parent?: ChainSource } = {}): ImportResult {
  const warnings: string[] = [];
  const json = <T>(path: string): T | undefined => {
    const text = files[path];
    if (text === undefined) return undefined;
    try {
      return JSON.parse(text) as T;
    } catch (e) {
      warnings.push(`${path}: not valid JSON (${(e as Error).message})`);
      return undefined;
    }
  };
  const manifest = json<{
    id: string; version?: string; title?: string; locale?: string; files?: Record<string, string | string[]>;
    chapter?: { factions?: { id: string; name?: string; role?: string }[] };
  }>("manifest.json");
  const src = json<SrcBeats>("beats.json");
  if (!manifest || !src) throw new Error("not a studio source tree: manifest.json and beats.json are required");
  const listed = (key: string, dir: string) => {
    const v = manifest.files?.[key];
    const paths = Array.isArray(v) ? v : v ? [v] : Object.keys(files).filter((p) => p.startsWith(`${dir}/`) && p.endsWith(".json"));
    return paths.filter((p) => files[p] !== undefined);
  };

  const characters = listed("characters", "characters").map((p) => json<SrcCharacter>(p)).filter((c): c is SrcCharacter => !!c);
  const scenes = new Map(listed("scenes", "scenes").map((p) => json<SrcScene>(p)).filter((s): s is SrcScene => !!s).map((s) => [s.id, s]));
  const encounters = listed("encounters", "encounters").map((p) => json<SrcEncounter>(p)).filter((e): e is SrcEncounter => !!e);
  const cont = studioContinues(files);
  const chain = cont && opts.parent
    ? resolveChain(opts.parent, { characters: cont.characters, flags: cont.flags, party: cont.party }, cont.runtime_dir)
    : undefined;
  if (chain) warnings.push(...chain.warnings);
  else if (cont) warnings.push(`continues: previous pack ${cont.pack ?? cont.studio ?? "?"} was not loaded; carried companions and flags are missing`);
  const carried = (chain?.info.inherited ?? []) as unknown as RtCharacter[];
  const ownIds = new Set(characters.map((c) => c.id));
  const npcIds = new Set([...characters.filter((c) => c.kind === "npc").map((c) => c.id), ...carried.filter((c) => c.kind === "npc" && !ownIds.has(c.id)).map((c) => c.id)]);
  const newCompanions = characters.filter((c) => c.kind === "companion").map((c) => c.id);
  const companionIds = new Set([...newCompanions, ...carried.filter((c) => c.kind === "companion" && !ownIds.has(c.id)).map((c) => c.id)]);
  const nameOf = (c: SrcCharacter) => c.name || c.nameEn || c.id;
  const charById = new Map(characters.map((c) => [c.id, c]));
  const resources = json<{ reputation?: { factions?: Record<string, string> } }>("rules/resources.json");
  const factionName = (id: string) => resources?.reputation?.factions?.[id]?.replace(/[（(][^）)]*[）)]\s*$/, "").trim() || id;

  const beats = [...src.beats].sort((a, b) => a.order - b.order);
  const byScene = new Map<string, SrcBeat[]>();
  for (const b of beats) (byScene.get(b.scene) ?? byScene.set(b.scene, []).get(b.scene)!).push(b);

  // A check belongs to the beat whose moral die names it, else to the first beat of its scene.
  const checkOwner = new Map<string, string>();
  for (const b of beats) if (b.moral_die?.check) checkOwner.set(b.moral_die.check, b.id);
  for (const c of src.checks ?? []) if (!checkOwner.has(c.id) && c.scene && byScene.get(c.scene)?.[0]) checkOwner.set(c.id, byScene.get(c.scene)![0]!.id);

  // Adult beats go to the beat of their scene on the same path, preferring one that is path-specific.
  const nsfwOwner = new Map<string, string>();
  for (const n of src.nsfw_beats ?? []) {
    const cands = byScene.get(n.scene) ?? [];
    const path = PATH[n.path ?? "any"];
    const owner = cands.find((b) => PATH[b.path ?? "any"] === path && path !== undefined)
      ?? cands.find((b) => PATH[b.path ?? "any"] === undefined)
      ?? cands[0];
    if (owner) nsfwOwner.set(n.id, owner.id);
    else warnings.push(`nsfw_beats.${n.id}: scene ${n.scene} has no beat; skipped`);
    if (owner && path && PATH[owner.path ?? "any"] && PATH[owner.path ?? "any"] !== path) warnings.push(`nsfw_beats.${n.id}: ${n.path} beat attached to ${owner.id} (${owner.path})`);
  }

  const tutorialBeats = beats.filter((b) => b.kind === "tutorial");
  const fightFor = (b: SrcBeat): FightRequest[] => {
    if (b.kind !== "tutorial") return [];
    const idx = tutorialBeats.indexOf(b);
    const enc = encounters[idx] ?? encounters[0];
    const meta = (src.encounters ?? []).find((e) => e.id === enc?.id);
    const target = (meta?.target ?? enc?.budget?.target ?? "medium") as Difficulty;
    const enemies = (enc?.enemies ?? []).map((e) => ({ hint: charById.has(e.monster ?? e.id ?? "") ? nameOf(charById.get(e.monster ?? e.id ?? "")!) : (e.monster ?? e.id ?? "enemy").replace(/_/g, " "), ...(e.count ? { count: e.count } : {}) }));
    return [{ difficulty: (["easy", "medium", "hard", "deadly"] as Difficulty[]).includes(target) ? target : "medium", enemies: enemies.length ? enemies : [{ hint: meta?.summary ?? "enemies" }], tutorial: true, ...(PATH[b.path ?? "any"] ? { path: PATH[b.path ?? "any"]! } : {}) }];
  };

  const moralOf = (m: SrcBeat["moral_die"]): MoralRequest | undefined => {
    if (!m) return undefined;
    const w = Math.max(1, Math.min(2, m.weight ?? 1));
    const lean = m.lean === "good" ? "good" : "evil";
    const weights = lean === "good" ? { good: 2 + w, grey: 2, evil: 2 - w } : { good: 2 - w, grey: 2, evil: 2 + w };
    return { die: "d6", weights };
  };

  const castOf = (sceneId: string) => {
    const text = JSON.stringify(scenes.get(sceneId) ?? {});
    const hit = (id: string) => new RegExp(`"${id}(\\.|")`).test(text) || new RegExp(`"npc"\\s*:\\s*"${id}"`).test(text);
    return { npcs: [...npcIds].filter(hit), companions: [...companionIds].filter(hit) };
  };

  const language = manifest.locale ?? "zh-CN";
  const note = (text: string, where: string) => (isZh(language) ? cleanAuthorNote(text, (w) => warnings.push(`${where}: removed author notes ${w} (player text must be ${language})`)) : text);
  const drafts: BeatDraft[] = beats.map((b) => {
    const mapped = b.kind === "branch" ? (b.required === false ? "side" : "twist") : KIND[b.kind] ?? "side";
    // Nobody new to recruit: carried companions are already in the party.
    const kind = mapped === "recruit" && newCompanions.length === 0 ? "side" : mapped;
    if (!KIND[b.kind] && b.kind !== "branch") warnings.push(`beats.${b.id}: kind "${b.kind}" mapped to "side"`);
    const path = PATH[b.path ?? "any"];
    const moral = moralOf(b.moral_die);
    const checks: CheckRequest[] = (src.checks ?? []).filter((c) => checkOwner.get(c.id) === b.id).map((c) => ({
      ...(c.skill ? { skill: c.skill as Skill } : {}),
      ...(typeof c.dc === "number" ? { dc: c.dc } : {}),
      ...(c.stakes ? { label: c.stakes } : {}),
      ...(b.moral_die?.check === c.id && moral ? { moral } : {}),
    }));
    const nsfw: NsfwRequest[] = (src.nsfw_beats ?? []).filter((n) => nsfwOwner.get(n.id) === b.id).map((n) => {
      const tags = screenNsfwTags(n.tags, (bad) => warnings.push(`nsfw_beats.${n.id}: tags removed (non-consensual content is not supported): ${bad.join(", ")}`));
      const review = tags.filter((t) => REVIEW_TAGS.test(t));
      if (review.length) warnings.push(`nsfw_beats.${n.id}: review tags ${review.join(", ")}: the partner must knowingly and freely agree to the sex itself`);
      const np = PATH[n.path ?? "any"];
      const dark = np === "evil" || tags.some((t) => DARK_NSFW_TAGS.includes(t));
      return {
        tags,
        with: n.partners.filter((p) => npcIds.has(p) || companionIds.has(p)),
        mechanic: /DC\s*\d+|检定|check/i.test(n.mechanic ?? "") ? "check" : "choice",
        intensity: 3,
        framing: dark ? "dark" : "warm",
        ...(np ? { path: np } : {}),
      } satisfies NsfwRequest;
    });
    const cast = castOf(b.scene);
    const loc = scenes.get(b.scene)?.location;
    return {
      id: b.id,
      order: b.order,
      kind,
      title: note(b.title, `beats.${b.id}.title`),
      summary: note(b.summary, `beats.${b.id}.summary`),
      tone: [],
      optional: b.required === false,
      location_ids: loc ? [loc] : [],
      npc_ids: [...new Set([...cast.npcs, ...nsfw.flatMap((n) => n.with.filter((w) => npcIds.has(w)))])],
      companion_ids: kind === "recruit" ? [...new Set([...newCompanions, ...cast.companions])] : cast.companions,
      checks,
      fights: fightFor(b),
      nsfw,
      flags: [],
      notes: `scene: ${b.scene}`,
      ...(path ? { path } : {}),
      ...(moral && !b.moral_die?.check ? { moral } : {}),
      branches: [],
      variants: [],
    };
  });

  // The chapter's path split becomes one exclusive branch on its first hook beat.
  const hero = src.paths?.find((p) => PATH[p.id] === "heroic");
  const villain = src.paths?.find((p) => PATH[p.id] === "evil");
  const hook = drafts.find((d) => d.kind === "hook") ?? drafts.find((d) => !d.path);
  if (hook && hero && villain) {
    hook.branches.push({
      title: hook.title,
      options: [
        { path: "heroic", alignment: ["good"], title: hero.summary ?? hero.id },
        { path: "evil", alignment: ["evil"], title: villain.summary ?? villain.id },
      ],
    });
  }

  const declared = (manifest.chapter?.factions ?? []).map((f) => ({
    id: f.id, name: f.name ? f.name.replace(/[（(][^）)]*[）)]\s*$/, "").trim() : factionName(f.id),
    ...(FACTION_FAVOURS[f.role ?? ""] ? { favours: FACTION_FAVOURS[f.role ?? ""]! } : {}),
  }));
  const factions = [...declared, ...[...new Set(characters.map((c) => c.faction).filter((f): f is string => !!f))].filter((id) => !declared.some((d) => d.id === id)).map((id) => ({ id, name: factionName(id) }))];
  const npcs: NpcDraft[] = characters.filter((c) => c.kind === "npc").map((c) => ({
    id: c.id, name: nameOf(c), ...(c.ancestry ? { ancestry: c.ancestry } : {}), ...(c.role && c.role !== "none" ? { role: c.role } : {}),
    ...(c.age ? { age: c.age } : {}), tags: c.tags ?? [],
  }));
  const companions: CompanionDraft[] = characters.filter((c) => c.kind === "companion").map((c) => {
    const cls = (typeof c.class === "string" ? c.class : c.class?.id ?? "") as SrdClass;
    return {
      id: c.id, name: nameOf(c), ...(c.ancestry ? { ancestry: c.ancestry } : {}), ...(SRD_CLASSES.includes(cls) ? { class: cls } : {}),
      roles: c.role && ROLE[c.role] ? [ROLE[c.role]!] : [], ...(c.age ? { age: c.age } : {}), tags: c.tags ?? [],
    };
  });
  for (const c of characters) if (c.kind !== "pc" && (c.age ?? 0) < 18) warnings.push(`characters.${c.id}: age ${c.age ?? "missing"}; every character must be an adult`);

  const chapter = Number(/ch(\d+)/.exec(manifest.id)?.[1] ?? 1) || 1;
  const sheet = normalizeSheet({
    meta: {
      title: manifest.title ?? manifest.id, pack_id: manifest.id, version: manifest.version ?? "0.1.0", language,
      chapter, level: 1, party_size: 2, tone: [], themes: [], factions,
    },
    beats: drafts,
    locations: (src.locations ?? []).map((l) => ({ id: l.id, name: l.name, tags: [] })),
    npcs,
    companions,
    warnings,
  });
  if (chain) applyChain(sheet, chain.info);
  return { sheet, warnings: sheet.warnings };
}
