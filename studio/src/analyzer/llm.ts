import { ABILITIES, SKILLS } from "../core/srd";
import { isId, slugify, uniqueId } from "../core/ids";
import type { ArtKind, BeatKind, Difficulty, DieSize, NsfwMechanicType, Path, SrdClass } from "../ir/types";
import { extractJson } from "../llm/json";
import { LOCKED_RULES, styleBlock } from "../llm/rules";
import type { LlmClient } from "../llm/types";
import { analyzeOutline, normalizeSheet } from "./outline";
import type { BeatDraft, BeatSheet, MoralRequest } from "./types";

const BEAT_KINDS: BeatKind[] = ["intro", "hook", "twist", "climax", "resolution", "side", "recruit"];
const PATHS: Path[] = ["heroic", "evil", "neutral"];
const DIFFICULTIES: Difficulty[] = ["easy", "medium", "hard", "deadly"];
const CHECK_DIFFICULTIES = ["easy", "medium", "hard", "very_hard"] as const;
const MECHANICS: NsfwMechanicType[] = ["check", "contest", "choice", "resource"];
const DICE: DieSize[] = ["d4", "d6", "d8", "d10", "d12", "d20"];
const ART_KINDS: ArtKind[] = ["portrait", "bust", "full", "scene_bg"];
const CLASSES: SrdClass[] = ["barbarian", "bard", "cleric", "druid", "fighter", "monk", "paladin", "ranger", "rogue", "sorcerer", "warlock", "wizard"];

/** The reply contract, written as TypeScript because models follow it more reliably than raw JSON Schema. */
const SHEET_CONTRACT = `type Path = "heroic" | "evil" | "neutral";
interface Reply {
  meta: { title: string; pack_id: string /* ascii slug */; pc_name?: string /* protagonist name if the outline gives one */; chapter: number; level: number /* 1-5 */; party_size: number /* 1-4 */;
          tone: string[]; themes: string[]; factions: { id: string; name: string; favours?: Path }[] };
  locations: { id: string; name: string; kind?: "interior"|"exterior"|"district"|"wilderness"|"dungeon"; tags: string[] }[];
  npcs: { id: string; name: string; ancestry?: string; role?: string; age?: number /* >= 18 */; tags: string[] }[];
  companions: { id: string; name: string; ancestry?: string; class?: "barbarian"|"bard"|"cleric"|"druid"|"fighter"|"monk"|"paladin"|"ranger"|"rogue"|"sorcerer"|"warlock"|"wizard";
                roles: ("tank"|"striker"|"controller"|"support")[]; leaning?: Path /* grey = neutral; evil companions are allowed */; age?: number; tags: string[] }[];
  beats: {
    id: string; order: number; kind: "intro"|"hook"|"twist"|"climax"|"resolution"|"side"|"recruit"; title: string; summary: string;
    key_points: string[] /* 2-5 story points the scene must hit */; tone: string[]; optional: boolean; path?: Path;
    location_ids: string[]; npc_ids: string[]; companion_ids: string[];
    checks: { skill?: string /* 5e skill id, e.g. persuasion */; ability?: "str"|"dex"|"con"|"int"|"wis"|"cha"; difficulty?: "easy"|"medium"|"hard"|"very_hard";
              label?: string; path?: Path; moral?: MoralDie }[];
    fights: { difficulty: "easy"|"medium"|"hard"|"deadly"; enemies: { hint: string; count?: number }[]; tutorial?: boolean; path?: Path }[];
    nsfw: { tags: string[]; with: string[] /* npc/companion ids, all adults */; mechanic?: "check"|"contest"|"choice"|"resource"; intensity?: number /* 1-5 */;
            framing: "warm"|"dark"; path?: Path; moral?: MoralDie }[];
    moral?: MoralDie /* beat-level moral die roll */;
    branches: { title: string; options: { path: Path; title: string; alignment: ("lawful"|"chaotic"|"good"|"evil")[] }[] }[];
    art: { subject: string /* npc/companion/location id or "pc_default" */; kind: "portrait"|"bust"|"full"|"scene_bg"; variant?: string /* ascii slug */; note?: string }[];
    flags: string[]; notes: string;
  }[];
}
interface MoralDie { die?: "d4"|"d6"|"d8"|"d10"|"d12"|"d20"; weights: { good: number; grey: number; evil: number } /* faces per band, sum = die size */ }`;

export interface LlmAnalyzeOptions {
  language?: string;
  seed?: number;
  temperature?: number;
  /** Use the deterministic analyzer when the model reply is unusable (default true). */
  fallback?: boolean;
}

export function analyzerPrompt(text: string, language: string): { system: string; user: string } {
  const system = [
    "You are the story analyst for an adult (18+) fantasy CRPG built on 5e SRD rules.",
    "Turn the author's outline into a beat sheet: the key-point table writers and generators work from. Do not write prose scenes.",
    "Reply with one JSON object matching this TypeScript contract exactly (no extra keys, no comments):",
    SHEET_CONTRACT,
    "Rules:",
    ...LOCKED_RULES.map((r) => `- ${r}`),
    "- ids are lowercase ascii slugs (^[a-z][a-z0-9_]*$); names, titles, summaries and key points stay in the outline's language.",
    "- The first beat is kind intro. Each beat has at least one location. Every id you reference must be defined in locations/npcs/companions.",
    "- Exclusive choices become branches with a heroic and an evil option (plus neutral when the outline offers one).",
    "- Adult beats: only between consenting adults, with framing dark only for consensual-but-morally-dark play; they always stay optional for the player.",
    "- Use moral dice where an outcome should swing between good, grey and evil; weight toward the side the outline leans.",
    "- Ask for extra art (art[]) only where the outline implies a new expression, outfit or time of day.",
    "- Summaries and key points are author-facing beat notes, but write them as tense moments, not itineraries; branch and check labels are player choices and must carry a stance.",
    styleBlock(language),
  ].join("\n");
  const user = `LANGUAGE: ${language}\nOUTLINE:\n${text.trim()}`;
  return { system, user };
}

const pick = <T extends string>(v: unknown, allowed: readonly T[]): T | undefined => (typeof v === "string" && (allowed as readonly string[]).includes(v) ? (v as T) : undefined);
const str = (v: unknown, d = ""): string => (typeof v === "string" ? v.trim() : d);
const strs = (v: unknown): string[] => (Array.isArray(v) ? v.filter((x): x is string => typeof x === "string" && !!x.trim()).map((x) => x.trim()) : []);
const obj = (v: unknown): Record<string, unknown> => (v && typeof v === "object" && !Array.isArray(v) ? (v as Record<string, unknown>) : {});
const arr = (v: unknown): Record<string, unknown>[] => (Array.isArray(v) ? v.map(obj) : []);

function moralOf(v: unknown): MoralRequest | undefined {
  const m = obj(v);
  const w = obj(m.weights);
  const n = (k: string) => (typeof w[k] === "number" && (w[k] as number) >= 0 ? Math.round(w[k] as number) : undefined);
  const good = n("good"), grey = n("grey"), evil = n("evil");
  if (good === undefined || grey === undefined || evil === undefined || good + grey + evil === 0) return undefined;
  const die = pick(m.die, DICE);
  return { ...(die ? { die } : {}), weights: { good, grey, evil } };
}

/**
 * Sanitize a model-produced sheet: every id becomes a valid unique slug, dangling references are
 * dropped with a warning, ages are clamped to adult, enums are checked, and adult-beat tags go
 * through the same consent screen as hand-written outlines (normalizeSheet).
 */
export function sheetFromReply(reply: unknown, language: string): BeatSheet {
  const r = obj(reply);
  const warnings: string[] = [];
  const taken = new Set<string>();
  const remap = new Map<string, string>();
  const idOf = (raw: unknown, name: string, prefix: string) => {
    const want = typeof raw === "string" && isId(raw) ? raw : slugify(typeof raw === "string" && /[a-z]/i.test(raw) ? raw : name || prefix, prefix);
    const id = uniqueId(want, taken);
    if (typeof raw === "string") remap.set(raw, id);
    return id;
  };
  const m = obj(r.meta);
  const factions = arr(m.factions).map((f) => ({ id: idOf(f.id, str(f.name), "faction"), name: str(f.name, str(f.id)), ...(pick(f.favours, PATHS) ? { favours: pick(f.favours, PATHS) } : {}) }));
  const locations = arr(r.locations).map((l) => ({
    id: idOf(l.id, str(l.name), "loc"), name: str(l.name, str(l.id)),
    ...(pick(l.kind, ["interior", "exterior", "district", "wilderness", "dungeon"] as const) ? { kind: pick(l.kind, ["interior", "exterior", "district", "wilderness", "dungeon"] as const) } : {}),
    tags: strs(l.tags),
  }));
  const adultAge = (who: string, v: unknown) => {
    if (typeof v !== "number") return undefined;
    if (v < 18) warnings.push(`${who}: age ${v} raised to 18 (all characters are adults).`);
    return Math.max(18, Math.round(v));
  };
  const npcs = arr(r.npcs).map((n) => {
    const id = idOf(n.id, str(n.name), "npc");
    const age = adultAge(id, n.age);
    return { id, name: str(n.name, id), ...(str(n.ancestry) ? { ancestry: slugify(str(n.ancestry), "ancestry") } : {}), ...(str(n.role) ? { role: str(n.role) } : {}), ...(age ? { age } : {}), tags: strs(n.tags) };
  });
  const companions = arr(r.companions).map((c) => {
    const id = idOf(c.id, str(c.name), "companion");
    const age = adultAge(id, c.age);
    const cls = pick(c.class, CLASSES);
    const leaning = pick(c.leaning, PATHS);
    return {
      id, name: str(c.name, id), ...(str(c.ancestry) ? { ancestry: slugify(str(c.ancestry), "ancestry") } : {}), ...(cls ? { class: cls } : {}),
      roles: strs(c.roles).filter((x): x is "tank" | "striker" | "controller" | "support" => ["tank", "striker", "controller", "support"].includes(x)),
      ...(leaning ? { leaning } : {}), ...(age ? { age } : {}), tags: strs(c.tags),
    };
  });
  const known = (table: string, ids: Set<string>) => (raw: unknown, where: string): string | undefined => {
    const id = typeof raw === "string" ? (remap.get(raw) ?? raw) : undefined;
    if (id && ids.has(id)) return id;
    warnings.push(`${where}: unknown ${table} "${String(raw)}" dropped.`);
    return undefined;
  };
  const locIds = new Set(locations.map((l) => l.id));
  const npcIds = new Set(npcs.map((n) => n.id));
  const compIds = new Set(companions.map((c) => c.id));
  const loc = known("location", locIds), npc = known("npc", npcIds), comp = known("companion", compIds);
  const cast = known("cast member", new Set([...npcIds, ...compIds]));
  const artSubject = known("art subject", new Set([...locIds, ...npcIds, ...compIds, "pc_default"]));
  const refs = <T>(list: unknown, f: (x: unknown, where: string) => T | undefined, where: string): T[] => strs(list).map((x) => f(x, where)).filter((x): x is T => x !== undefined);

  const beats: Partial<BeatDraft>[] = arr(r.beats).map((b, i) => {
    const id = idOf(b.id, str(b.title), "beat");
    const path = pick(b.path, PATHS);
    const location_ids = refs(b.location_ids, loc, id);
    if (!location_ids.length && locations[0]) location_ids.push(locations[0].id);
    return {
      id, order: typeof b.order === "number" ? b.order : i, kind: pick(b.kind, BEAT_KINDS) ?? (i === 0 ? "intro" : "side"),
      title: str(b.title, id), summary: str(b.summary, str(b.title)), tone: strs(b.tone), optional: b.optional === true || b.kind === "side",
      location_ids, npc_ids: refs(b.npc_ids, npc, id), companion_ids: refs(b.companion_ids, comp, id),
      ...(path && path !== "neutral" ? { path } : {}),
      checks: arr(b.checks).map((c) => {
        const skill = pick(c.skill, SKILLS), ability = pick(c.ability, ABILITIES), moral = moralOf(c.moral), cpath = pick(c.path, PATHS);
        return {
          ...(skill ? { skill } : ability ? { ability } : { skill: "persuasion" as const }),
          difficulty: pick(c.difficulty, CHECK_DIFFICULTIES) ?? "medium",
          ...(str(c.label) ? { label: str(c.label) } : {}), ...(cpath ? { path: cpath } : {}), ...(moral ? { moral } : {}),
        };
      }),
      fights: arr(b.fights).map((f) => ({
        difficulty: pick(f.difficulty, DIFFICULTIES) ?? "medium",
        enemies: arr(f.enemies).map((e) => ({ hint: str(e.hint, "bandit"), ...(typeof e.count === "number" ? { count: Math.max(1, Math.min(8, Math.round(e.count))) } : {}) })),
        ...(f.tutorial === true ? { tutorial: true } : {}), ...(pick(f.path, PATHS) ? { path: pick(f.path, PATHS) } : {}),
      })).filter((f) => f.enemies.length),
      nsfw: arr(b.nsfw).map((n) => {
        const moral = moralOf(n.moral), mechanic = pick(n.mechanic, MECHANICS), npath = pick(n.path, PATHS);
        return {
          tags: strs(n.tags).map((t) => slugify(t, "tag")), with: refs(n.with, cast, `${id} adult beat`),
          ...(mechanic ? { mechanic } : {}), ...(typeof n.intensity === "number" ? { intensity: Math.max(1, Math.min(5, Math.round(n.intensity))) } : {}),
          framing: n.framing === "dark" ? "dark" as const : "warm" as const, ...(npath ? { path: npath } : {}), ...(moral ? { moral } : {}),
        };
      }).filter((n) => n.with.length),
      ...(moralOf(b.moral) ? { moral: moralOf(b.moral) } : {}),
      branches: arr(b.branches).map((g) => ({
        title: str(g.title, "抉择"),
        options: arr(g.options).map((o) => ({ path: pick(o.path, PATHS) ?? "neutral", title: str(o.title, "选项"), alignment: strs(o.alignment).filter((a): a is "lawful" | "chaotic" | "good" | "evil" => ["lawful", "chaotic", "good", "evil"].includes(a)) })),
      })).filter((g) => new Set(g.options.map((o) => o.path)).size >= 2),
      key_points: strs(b.key_points).slice(0, 6),
      art: arr(b.art).map((a) => {
        const subject = artSubject(a.subject, `${id} art`);
        const kind = pick(a.kind, ART_KINDS);
        const variant = str(a.variant) && isId(str(a.variant)) ? str(a.variant) : undefined;
        return subject && kind ? { subject, kind, ...(variant ? { variant } : {}), ...(str(a.note) ? { note: str(a.note) } : {}) } : undefined;
      }).filter((a): a is NonNullable<typeof a> => !!a),
      flags: strs(b.flags).filter(isId), notes: str(b.notes),
    };
  });
  if (!beats.length) throw new Error("analyzer reply has no beats");
  if (!locations.length) throw new Error("analyzer reply has no locations");
  const sheet = normalizeSheet({
    meta: {
      title: str(m.title, "未命名章节"), pack_id: isId(str(m.pack_id)) ? str(m.pack_id) : slugify(str(m.title, "studio_pack"), "pack"), version: "0.1.0", language,
      chapter: typeof m.chapter === "number" ? Math.max(1, Math.round(m.chapter)) : 1, level: typeof m.level === "number" ? Math.max(1, Math.min(5, Math.round(m.level))) : 1,
      party_size: typeof m.party_size === "number" ? Math.max(1, Math.min(4, Math.round(m.party_size))) : 3,
      tone: strs(m.tone), themes: strs(m.themes), factions, ...(str(m.pc_name) ? { pc_name: str(m.pc_name) } : {}),
    },
    beats: beats as BeatDraft[], locations, npcs, companions, warnings,
  });
  return sheet;
}

/**
 * LLM outline analyzer: free text (or an imported outline) → beat sheet with key points, cast,
 * checks, moral-die weights, adult beats and art requests. Structured `@tag` outlines stay on
 * the deterministic analyzer; this path is for prose outlines it can only skim.
 */
export async function analyzeWithLlm(text: string, client: LlmClient, opts: LlmAnalyzeOptions = {}): Promise<BeatSheet> {
  const language = opts.language ?? (/[\u4e00-\u9fff]/.test(text) ? "zh-CN" : "en");
  const { system, user } = analyzerPrompt(text, language);
  try {
    const reply = await client.complete({ system, user, key: "analyze:outline#0", schema_ref: "beat-sheet", seed: opts.seed ?? 1, temperature: opts.temperature ?? 0.3, max_tokens: 8000 });
    return sheetFromReply(extractJson(reply), language);
  } catch (e) {
    if (opts.fallback === false) throw e;
    const sheet = analyzeOutline(text);
    sheet.warnings.unshift(`LLM analyzer failed (${(e as Error).message}); used the deterministic analyzer.`);
    return sheet;
  }
}
