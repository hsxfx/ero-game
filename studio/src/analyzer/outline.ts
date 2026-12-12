import { ITEM_CATALOG } from "../core/items";
import { isMale } from "../core/female-only";
import { parseMinutes } from "../core/playtime";
import { markWrapBeats } from "../core/wrap";
import { DEFAULT_LANGUAGE, isZh } from "../i18n/strings";
import { slugify, uniqueId } from "../core/ids";
import { SKILLS, ABILITIES } from "../core/srd";
import { applyChain, inheritedDrafts, resolveChain, type ChainSource } from "../chain/chain";
import type { Ability, AlignmentTag, BeatKind, Condition, CombatRole, NsfwFraming, DieSize, Difficulty, IntimateModuleKind, NsfwMechanicType, Path, Skill, SrdClass } from "../ir/types";
import { MODULE_KINDS } from "../ir/types";
import type {
  BeatDraft, BeatSheet, BranchOption, ChainInfo, BranchRequest, CheckRequest, MoralRequest, CompanionDraft, FightRequest, LocationDraft, NpcDraft, NsfwRequest, RewardRequest, SheetMeta,
} from "./types";
import { fillSpice } from "./spice";

export const ANALYZER_ID = "outline-analyzer@0.1.0";

const KIND_KEYWORDS: [BeatKind, RegExp][] = [
  ["intro", /\b(intro|opening|arrival)\b|出场|开场|登场/i],
  ["hook", /\bhook\b|钩子/i],
  ["recruit", /\b(recruit|joins?)\b|入队|结识/i],
  ["twist", /\btwist\b|转折/i],
  ["climax", /\b(climax|boss|showdown)\b|高潮/i],
  ["resolution", /\b(resolution|ending|epilogue|aftermath|wrap)\b|收束|结局|尾声|章末|收尾/i],
  ["side", /\b(side|optional)\b|支线/i],
];
const BEAT_KINDS: BeatKind[] = ["intro", "hook", "twist", "climax", "resolution", "side", "recruit"];
const CLASSES: SrdClass[] = ["barbarian", "bard", "cleric", "druid", "fighter", "monk", "paladin", "ranger", "rogue", "sorcerer", "warlock", "wizard"];
const ROLES: CombatRole[] = ["tank", "striker", "controller", "support"];
const DIFFICULTIES: Difficulty[] = ["easy", "medium", "hard", "deadly"];
const MECHANICS: NsfwMechanicType[] = ["check", "contest", "choice", "resource"];

/** Tags that describe consensual but morally dark adult play; they put a beat on the dark framing. */
export const DARK_NSFW_TAGS = ["manipulation", "corruption", "power_play", "leverage", "bargain", "temptation"];
/** Anything that implies absent or compromised consent is rejected: every adult beat is consensual. */
const NON_CONSENT_RE = /^(non_?con|non_?consensual|dub_?con|dubious|forced|force|rape|captive|prisoner|blackmail|coerc|drugged|unconscious|asleep|sleeping|mind_?control|helpless)/;

interface Tag {
  type: string;
  positional: string[];
  kv: Record<string, string>;
}

/** `@type(a, b, k=v; k2: v2)` — commas or semicolons separate args; `=` or `:` separate key/value. */
const TAG_RE = /@([a-z_]+)\(([^)]*)\)/gi;
const TAG_KEYS = new Set([
  "tags", "tag", "with", "mechanic", "mode", "intensity", "class", "role", "roles",
  "ancestry", "age", "kind", "in", "dc", "label", "enemies",
  "consent", "framing", "path", "leaning", "favours", "title",
  "good", "grey", "gray", "evil", "die", "moral", "requires", "if",
  "observers", "carries", "carry",
]);
/** Tags whose options look like `heroic: text`; only `title` is a key there. */
const OPTION_TAGS = new Set(["branch", "choice", "variant"]);
const PATHS: Path[] = ["heroic", "evil", "neutral"];
const asPath = (v: string | undefined): Path | undefined => (PATHS.includes(v?.toLowerCase() as Path) ? (v!.toLowerCase() as Path) : undefined);

const CJK_SPACE = /(?<=[\u2e80-\u9fff\u3000-\u303f\uff00-\uffef])[ \t]+|[ \t]+(?=[\u2e80-\u9fff\u3000-\u303f\uff00-\uffef])/g;
/** Chinese prose has no spaces around words; drop the ones left behind by `在 @loc(...) ，`. */
export function tightenCjk(text: string): string {
  return text.replace(CJK_SPACE, "");
}

const ID_NOTE = /[（(]\s*[a-z][a-z0-9]*_[a-z0-9_]*(?:\s*[/、,，|]\s*[a-z][a-z0-9]*_[a-z0-9_]*)*\s*[）)]/g;
const DICE = /\b\d*d\d+(?:[+-]\d+)?\b/;
/**
 * Chinese packs ship no Latin words, so author notes left in a beat summary are cleaned before
 * the summary becomes narration: 「（hero_lantern_restored / hero_pyrrhic）」 is dropped, 「DC14」
 * becomes 「难度14」, and any other Latin word is removed. Dice notation stays. Each removal is reported.
 */
export function cleanAuthorNote(text: string, warn: (removed: string) => void): string {
  const removed: string[] = [];
  const out = text
    .replace(ID_NOTE, (m) => (removed.push(m), ""))
    .replace(/\bDC\s*(\d+)/g, "难度$1")
    .replace(/[A-Za-z][A-Za-z0-9_]*/g, (w, off: number, all: string) => {
      const around = all.slice(Math.max(0, off - 3), off + w.length + 3);
      if (DICE.test(around) && /^d\d+/.test(w)) return w;
      removed.push(w);
      return "";
    })
    .replace(/[（(]\s*[）)]/g, "")
    .replace(/[ \t]+([，。；、）])/g, "$1")
    .replace(/[ \t]{2,}/g, " ");
  if (removed.length) warn(removed.join(" "));
  return tightenCjk(out).trim();
}

function parseTags(text: string): { tags: Tag[]; stripped: string } {
  const tags: Tag[] = [];
  const stripped = text.replace(TAG_RE, (_m, type: string, body: string) => {
    const tag: Tag = { type: type.toLowerCase(), positional: [], kv: {} };
    for (const raw of body.split(/[;,，；]/)) {
      const part = raw.trim();
      if (!part) continue;
      const kv = /^([a-z_]+)\s*[=:]\s*(.+)$/i.exec(part);
      const keys = OPTION_TAGS.has(tag.type) ? new Set(["title"]) : TAG_KEYS;
      if (kv && keys.has(kv[1]!.toLowerCase())) tag.kv[kv[1]!.toLowerCase().replace("gray", "grey")] = kv[2]!.trim();
      else tag.positional.push(part);
    }
    tags.push(tag);
    // Keep the display name in the prose so summaries still read naturally.
    const first = tag.positional[0];
    return ["loc", "location", "npc", "companion", "pc"].includes(tag.type) && first ? nameAndId(first).name : "";
  });
  return { tags, stripped: tightenCjk(stripped.replace(/[ \t]{2,}/g, " ")).trim() };
}

/** "Lirael:lirael" → explicit id; "Lirael" → slug. */
function nameAndId(s: string, prefix = "x"): { name: string; id: string } {
  const m = /^(.+?):([a-z][a-z0-9_]*)$/.exec(s.trim());
  if (m) return { name: m[1]!.trim(), id: m[2]! };
  return { name: s.trim(), id: slugify(s, prefix) };
}

function splitList(v: string | undefined): string[] {
  if (!v) return [];
  return v.split(/[\s/|+&]+/).map((x) => x.trim()).filter(Boolean);
}

const EXISTING = new Set(["existing", "returning", "已有", "老同伴", "旧识"]);
/** `@companion(Brom, existing)` / `existing=true`: met in an earlier chapter. Strips the marker from the positionals. */
function isExisting(tag: Tag): boolean {
  const hit = tag.positional.some((p) => EXISTING.has(p.trim().toLowerCase())) || /^(1|true|yes|是)$/i.test(tag.kv.existing ?? "");
  tag.positional = tag.positional.filter((p) => !EXISTING.has(p.trim().toLowerCase()));
  return hit;
}

const idList = (v: string): string[] => v.split(/[\s,，、|]+/).map((x) => x.trim()).filter(Boolean);

function chainOf(meta: SheetMeta): ChainInfo {
  return (meta.continues ??= { from_pack: "", characters: [], flags: [], party: [], inherited: [] });
}

function parseFrontMatter(lines: string[], meta: SheetMeta): void {
  for (const line of lines) {
    const m = /^\s*([a-z_]+|时长|目标时长|游玩时长)\s*[:=：]\s*(.+?)\s*$/i.exec(line);
    if (!m) continue;
    const key = m[1]!.toLowerCase();
    const val = m[2]!;
    switch (key) {
      case "pack_id": meta.pack_id = slugify(val, "pack"); break;
      case "version": meta.version = val; break;
      case "language": case "lang": meta.language = val; break;
      case "chapter": meta.chapter = Math.max(1, parseInt(val, 10) || 1); break;
      case "level": meta.level = Math.min(20, Math.max(1, parseInt(val, 10) || 1)); break;
      case "party_size": case "party": meta.party_size = Math.min(8, Math.max(1, parseInt(val, 10) || 2)); break;
      case "tone": meta.tone = val.split(/[,，]/).map((s) => s.trim()).filter(Boolean); break;
      case "themes": meta.themes = val.split(/[,，]/).map((s) => s.trim()).filter(Boolean); break;
      case "title": meta.title = val; break;
      case "pc_name": case "pc": case "protagonist": meta.pc_name = val; break;
      case "continues": case "previous": chainOf(meta).source = val; break;
      case "carry_characters": chainOf(meta).characters = idList(val); break;
      case "carry_flags": chainOf(meta).flags = idList(val).map((id) => ({ id, default: false })); break;
      case "carry_party": case "start_party": chainOf(meta).party = idList(val); break;
      case "playtime": case "duration": case "target_minutes": case "时长": case "目标时长": case "游玩时长": {
        const minutes = parseMinutes(val);
        if (minutes) meta.playtime_minutes = minutes;
        break;
      }
    }
  }
}

function inferKind(title: string, body: string, index: number, total: number): BeatKind {
  const explicit = /^\[([a-z]+)\]\s*/i.exec(title);
  if (explicit && BEAT_KINDS.includes(explicit[1]!.toLowerCase() as BeatKind)) return explicit[1]!.toLowerCase() as BeatKind;
  for (const [kind, re] of KIND_KEYWORDS) if (re.test(title)) return kind;
  for (const [kind, re] of KIND_KEYWORDS) if (re.test(body)) return kind;
  if (index === 0) return "intro";
  if (index === 1) return "hook";
  if (index === total - 1) return "resolution";
  if (index === total - 2) return "climax";
  return "side";
}

const DIES: DieSize[] = ["d4", "d6", "d8", "d10", "d12", "d20"];
/** Keys that configure a tag rather than describe its subject. */
const META_KEYS = new Set(["path", "good", "grey", "evil", "die", "moral", "label", "dc", "requires", "if"]);

/** Reads `d8`, `good=3`, `grey=2`, `evil=1` from any tag. Undefined when no moral keys present. */
function parseMoral(tag: Tag): MoralRequest | undefined {
  const die = [...tag.positional, tag.kv.die ?? "", tag.kv.moral ?? ""].map((x) => x.trim().toLowerCase()).find((x) => DIES.includes(x as DieSize)) as DieSize | undefined;
  const has = ["good", "grey", "evil"].some((k) => tag.kv[k] !== undefined);
  if (!has && !die && !tag.kv.moral) return undefined;
  const n = (k: string, d: number) => Math.min(20, Math.max(0, parseInt(tag.kv[k] ?? "", 10) || (tag.kv[k] === "0" ? 0 : d)));
  return { ...(die ? { die } : {}), weights: { good: n("good", 2), grey: n("grey", 2), evil: n("evil", 2) } };
}

const scalar = (v: string): boolean | number | string => (/^(true|yes)$/i.test(v) ? true : /^(false|no)$/i.test(v) ? false : /^-?\d+$/.test(v) ? Number(v) : v);

/**
 * Flag gate grammar, all terms must hold: `flag` (set / truthy), `!flag` (unset), `flag=value`,
 * `flag!=value`, `party:companion`. Terms are separated by spaces, `&` or commas.
 */
export function parseRequires(expr: string, warn: (msg: string) => void): Condition | undefined {
  const terms: Condition[] = [];
  for (const raw of expr.split(/[\s&,，]+/).filter(Boolean)) {
    const t = raw.trim();
    let m: RegExpExecArray | null;
    if ((m = /^party:([a-z][a-z0-9_]*)$/i.exec(t))) terms.push({ companion_in_party: m[1]!.toLowerCase() });
    else if ((m = /^(?:!|not_)([a-z][a-z0-9_]*)$/i.exec(t))) terms.push({ flag: m[1]!.toLowerCase(), eq: false });
    else if ((m = /^([a-z][a-z0-9_]*)!=(.+)$/i.exec(t))) terms.push({ not: { flag: m[1]!.toLowerCase(), eq: scalar(m[2]!) } });
    else if ((m = /^([a-z][a-z0-9_]*)==?(.+)$/i.exec(t))) terms.push({ flag: m[1]!.toLowerCase(), eq: scalar(m[2]!) });
    else if ((m = /^([a-z][a-z0-9_]*)$/i.exec(t))) terms.push({ flag: m[1]!.toLowerCase() });
    else warn(`requires: "${t}" is not a flag condition (flag, !flag, flag=value, flag!=value, party:id); ignored`);
  }
  return terms.length === 0 ? undefined : terms.length === 1 ? terms[0] : { all: terms };
}

/** Both conditions; either may be missing. */
export function andCond(a: Condition | undefined, b: Condition | undefined): Condition | undefined {
  if (!a) return b;
  if (!b) return a;
  return { all: [...("all" in a ? a.all : [a]), ...("all" in b ? b.all : [b])] };
}

function parseCheck(tag: Tag, warnings: string[], beatTitle: string): CheckRequest {
  const req: CheckRequest = {};
  for (const p of [...tag.positional, ...Object.entries(tag.kv).filter(([k]) => !META_KEYS.has(k)).map(([, v]) => v)]) {
    for (const word of p.toLowerCase().split(/\s+/)) {
      const w = word.replace(/-/g, "_");
      if ((SKILLS as string[]).includes(w)) req.skill = w as Skill;
      else if ((ABILITIES as string[]).includes(w)) req.ability = w as Ability;
      else if (/^dc\d+$/.test(w)) req.dc = parseInt(w.slice(2), 10);
      else if (/^\d+$/.test(w)) req.dc = parseInt(w, 10);
      else if (["easy", "medium", "hard", "very_hard"].includes(w)) req.difficulty = w as CheckRequest["difficulty"];
    }
  }
  if (tag.kv.dc) req.dc = parseInt(tag.kv.dc, 10);
  if (tag.kv.label) req.label = tag.kv.label;
  const path = asPath(tag.kv.path);
  if (path) req.path = path;
  const moral = parseMoral(tag);
  if (moral) req.moral = moral;
  const gate = tag.kv.requires ?? tag.kv.if;
  const requires = gate ? parseRequires(gate, (m) => warnings.push(`Beat "${beatTitle}": ${m}`)) : undefined;
  if (requires) req.requires = requires;
  if (!req.skill && !req.ability) warnings.push(`Beat "${beatTitle}": @check without skill/ability; generator will choose.`);
  return req;
}

function parseFight(tag: Tag, warn: (msg: string) => void): FightRequest {
  const req: FightRequest = { difficulty: "medium", enemies: [] };
  const path = asPath(tag.kv.path);
  if (path) req.path = path;
  const gate = tag.kv.requires ?? tag.kv.if;
  const requires = gate ? parseRequires(gate, warn) : undefined;
  if (requires) req.requires = requires;
  const parts = [...tag.positional, ...Object.entries(tag.kv).filter(([k]) => !META_KEYS.has(k)).map(([k, v]) => `${k}: ${v}`)];
  for (const p of parts) {
    const low = p.toLowerCase().trim();
    const lead = low.split(/[\s:]+/)[0] ?? "";
    if (DIFFICULTIES.includes(lead as Difficulty)) {
      req.difficulty = lead as Difficulty;
      const rest = p.slice(lead.length).replace(/^[\s:]+/, "");
      if (rest) req.enemies.push(enemyHint(rest));
    } else if (low === "tutorial") {
      req.tutorial = true;
    } else if (low.startsWith("enemies:") || low.startsWith("enemies =")) {
      req.enemies.push(enemyHint(p.replace(/^enemies\s*[:=]\s*/i, "")));
    } else if (low) {
      req.enemies.push(enemyHint(p));
    }
  }
  return req;
}

function enemyHint(s: string): { hint: string; count?: number } {
  const m = /^(.+?)\s*[x×*]\s*(\d+)$/i.exec(s.trim());
  if (m) return { hint: m[1]!.trim(), count: parseInt(m[2]!, 10) };
  return { hint: s.trim() };
}

function isConsentValue(v: string): boolean {
  return ["true", "yes", "consensual", "enthusiastic", "1"].includes(v.trim().toLowerCase());
}

function parseNsfw(tag: Tag, resolveChar: (name: string) => string | undefined, warn: (msg: string) => void): NsfwRequest | undefined {
  if (tag.kv.consent !== undefined && !isConsentValue(tag.kv.consent)) {
    warn(`@nsfw dropped: consent="${tag.kv.consent}" is not supported; every adult beat is consensual (consent: true).`);
    return undefined;
  }
  const req: NsfwRequest = { tags: [], with: [], framing: "warm" };
  const path = asPath(tag.kv.path);
  if (path) req.path = path;
  const tagsVal = tag.kv.tags ?? tag.kv.tag;
  req.tags = splitList(tagsVal).map((t) => slugify(t, "tag"));
  for (const p of tag.positional) if (!DIES.includes(p.trim().toLowerCase() as DieSize)) req.tags.push(slugify(p, "tag"));
  req.tags = screenNsfwTags(req.tags, (bad) => warn(`@nsfw tags removed (non-consensual content is not supported): ${bad.join(", ")}.`));
  for (const name of (tag.kv.with ?? "").split(/[\s/|+&]+/).filter(Boolean)) {
    const id = resolveChar(name);
    if (id) req.with.push(id);
  }
  const mech = (tag.kv.mechanic ?? tag.kv.mode ?? "").toLowerCase();
  if (MECHANICS.includes(mech as NsfwMechanicType)) req.mechanic = mech as NsfwMechanicType;
  else if (mech === "rounds") warn(`@nsfw mechanic "rounds" is not supported by the runtime; using "check".`);
  if (tag.kv.intensity) req.intensity = Math.min(5, Math.max(1, parseInt(tag.kv.intensity, 10) || 2));
  req.tags = [...new Set(req.tags)];
  const framing = (tag.kv.framing ?? "").toLowerCase();
  if (framing === "dark" || framing === "warm") req.framing = framing as NsfwFraming;
  else if (req.tags.some((t) => DARK_NSFW_TAGS.includes(t))) req.framing = "dark";
  const moral = parseMoral(tag);
  if (moral) req.moral = moral;
  const gate = tag.kv.requires ?? tag.kv.if;
  const requires = gate ? parseRequires(gate, warn) : undefined;
  if (requires) req.requires = requires;
  return req;
}

const SPICE_ALIASES: Record<string, IntimateModuleKind> = {
  exhibition: "exhibition", 露出: "exhibition",
  discreet: "discreet", 隐蔽: "discreet", 隐秘: "discreet",
  quest_tease: "quest_tease", tease: "quest_tease", 撩拨: "quest_tease",
  mid_task: "mid_task", 不停手: "mid_task",
  observed: "observed", 旁观: "observed",
  fondle: "fondle", 爱抚: "fondle", 手: "fondle", groping: "fondle",
  oral: "oral", 口: "oral", 含: "oral",
  mark: "mark", 印记: "mark", 吻痕: "mark", bite: "mark",
  clothes: "clothes", 半褪: "clothes", 解开: "clothes", straps: "clothes",
};

/**
 * `@spice(discreet+quest_tease; with=葳恩; observers=码头眼线; carries=spotted_lookouts)`:
 * an optional add-on beside the beat's own way forward (docs/intimate-modules.md).
 */
function parseSpice(tag: Tag, resolveChar: (name: string) => string | undefined, warn: (msg: string) => void): NsfwRequest | undefined {
  const [first = "", ...rest] = tag.positional;
  const kinds: IntimateModuleKind[] = [];
  for (const k of first.split(/[+＋&、/]/).map((x) => x.trim().toLowerCase()).filter(Boolean)) {
    const kind = SPICE_ALIASES[k];
    if (!kind) warn(`@spice: unknown module "${k}" ignored; use ${MODULE_KINDS.join(", ")}.`);
    else if (!kinds.includes(kind)) kinds.push(kind);
  }
  if (!kinds.length) {
    warn("@spice dropped: name at least one module kind first, e.g. @spice(discreet+observed; with=…).");
    return undefined;
  }
  const req = parseNsfw({ ...tag, positional: rest }, resolveChar, warn);
  if (!req) return undefined;
  if (req.mechanic && req.mechanic !== "check") warn(`@spice uses a single check; mechanic "${req.mechanic}" ignored.`);
  req.mechanic = "check";
  req.tags = [...new Set([...kinds, ...req.tags])];
  const observers = splitList(tag.kv.observers).map(resolveChar).filter((id): id is string => !!id && id !== "pc");
  const carries = splitList(tag.kv.carries ?? tag.kv.carry).map((f) => slugify(f, "flag"));
  if (kinds.includes("exhibition") && !observers.length) warn("@spice(exhibition) needs observers=… naming the adults who agree to watch; nobody else ever sees more than a shadow.");
  req.module = { kinds, observers: [...new Set(observers)], carries: [...new Set(carries)] };
  return req;
}

/** Drops tags that describe non-consensual content; every adult beat is consensual. */
export function screenNsfwTags(tags: string[], onRejected?: (rejected: string[]) => void): string[] {
  const rejected = tags.filter((t) => NON_CONSENT_RE.test(t));
  if (rejected.length) onRejected?.(rejected);
  return tags.filter((t) => !rejected.includes(t));
}

function emptyMeta(): SheetMeta {
  return { title: "未命名章节", pack_id: "untitled", version: "0.1.0", language: DEFAULT_LANGUAGE, chapter: 1, level: 1, party_size: 2, tone: [], themes: [], factions: [] };
}

const OPTION_RE = /^(heroic|evil|neutral)(?:\s*\/\s*((?:lawful|chaotic|good|evil)(?:\s*\/\s*(?:lawful|chaotic|good|evil))*))?\s*[:=]\s*(.+)$/i;

/** `@branch(title=Caravan's fate; heroic: Defend it; evil/chaotic: Sell it out)` */
function parseBranch(tag: Tag, warnings: string[], beatTitle: string): BranchRequest | undefined {
  const options: BranchOption[] = [];
  for (const p of tag.positional) {
    const m = OPTION_RE.exec(p.trim());
    // Tag arguments split on commas too, so "evil: 把钱揣进口袋，让他欠你一笔" arrives in two pieces.
    const prev = options[options.length - 1];
    if (!m && prev && p.trim()) { prev.title = `${prev.title}${/[\u3400-\u9fff]/.test(p) ? "，" : ", "}${p.trim()}`; continue; }
    if (!m) { warnings.push(`Beat "${beatTitle}": @branch option "${p}" needs a heroic:/evil:/neutral: prefix.`); continue; }
    options.push({
      path: m[1]!.toLowerCase() as Path,
      alignment: (m[2] ?? "").toLowerCase().split(/\s*\/\s*/).filter(Boolean) as AlignmentTag[],
      title: m[3]!.trim(),
    });
  }
  if (options.length < 2) {
    warnings.push(`Beat "${beatTitle}": @branch needs at least two options; ignored.`);
    return undefined;
  }
  if (!options.some((o) => o.path === "heroic") || !options.some((o) => o.path === "evil")) {
    warnings.push(`Beat "${beatTitle}": @branch should offer both a heroic and an evil option.`);
  }
  return { title: tag.kv.title ?? beatTitle, options };
}

interface RawBeat {
  title: string;
  body: string;
}

function splitBeats(src: string): { title: string | undefined; front: string[]; beats: RawBeat[] } {
  const lines = src.replace(/\r\n?/g, "\n").split("\n");
  let title: string | undefined;
  const front: string[] = [];
  const beats: RawBeat[] = [];
  let cur: RawBeat | undefined;
  for (const line of lines) {
    const h1 = /^#\s+(.+)$/.exec(line);
    const h2 = /^#{2,3}\s+(.+)$/.exec(line);
    if (h1 && !cur && title === undefined) { title = h1[1]!.trim(); continue; }
    if (h2) { cur = { title: h2[1]!.trim(), body: "" }; beats.push(cur); continue; }
    if (cur) cur.body += line + "\n";
    else front.push(line);
  }
  if (beats.length === 0) {
    // Plain prose: front-matter key lines stay as meta, every paragraph or list item becomes a beat.
    const body = front.filter((l) => !/^\s*[a-z_]+\s*[:=]/i.test(l)).join("\n");
    const metaLines = front.filter((l) => /^\s*[a-z_]+\s*[:=]/i.test(l));
    const chunks = body.split(/\n\s*\n|\n(?=\s*(?:[-*]|\d+[.)])\s)/).map((c) => c.replace(/^\s*(?:[-*]|\d+[.)])\s+/, "").trim()).filter(Boolean);
    return {
      title,
      front: metaLines,
      beats: chunks.map((c) => {
        const plain = parseTags(c).stripped;
        const title = (/^(.{1,60}?)(?:[.。!！?？]|$)/.exec(plain)?.[1] ?? plain).trim();
        return { title, body: c };
      }),
    };
  }
  return { title, front, beats };
}

/**
 * Deterministic analyzer stub: parses an annotated outline into a BeatSheet.
 * Supported input: Markdown with `## Beat` headings and inline `@tag(...)`s, plain
 * paragraphs/list items, or a JSON BeatSheet (partial ok).
 */
export function analyzeOutline(src: string, opts: { chain?: ChainSource } = {}): BeatSheet {
  const trimmed = src.trim();
  if (trimmed.startsWith("{")) return normalizeSheet(JSON.parse(trimmed) as Partial<BeatSheet>);

  const meta = emptyMeta();
  const warnings: string[] = [];
  const { title, front, beats: raw } = splitBeats(src);
  if (title) meta.title = title;
  parseFrontMatter(front, meta);
  if (meta.pack_id === "untitled" && title) meta.pack_id = slugify(title, "pack");

  const locations = new Map<string, LocationDraft>();
  const npcs = new Map<string, NpcDraft>();
  const companions = new Map<string, CompanionDraft>();
  const nameIndex = new Map<string, string>();
  const beatIds = new Set<string>();

  // Carried characters are known before any tag is read, so beats can name them without redeclaring.
  const chain = opts.chain && meta.continues
    ? resolveChain(opts.chain, { characters: meta.continues.characters, flags: meta.continues.flags.map((f) => f.id), party: meta.continues.party }, meta.continues.source)
    : undefined;
  if (chain) {
    warnings.push(...chain.warnings);
    const seed = inheritedDrafts(chain.info);
    for (const d of seed.npcs) { npcs.set(d.id, d); nameIndex.set(d.name.toLowerCase(), d.id); }
    for (const d of seed.companions) { companions.set(d.id, d); nameIndex.set(d.name.toLowerCase(), d.id); }
  }
  /** `Name:id` wins; a bare name that matches a known (e.g. carried) character reuses its id. */
  const charRef = (s: string, prefix: string) => {
    const r = nameAndId(s, prefix);
    return s.includes(":") ? r : { name: r.name, id: nameIndex.get(r.name.toLowerCase()) ?? r.id };
  };

  const resolveChar = (name: string): string | undefined => {
    const n = name.trim();
    if (!n) return undefined;
    if (n === "pc") return "pc";
    const byName = nameIndex.get(n.toLowerCase());
    if (byName) return byName;
    // 「守灯人」欧丝 is also just 欧丝.
    const bare = [...nameIndex].find(([k]) => k.replace(/「[^」]*」|“[^”]*”|"[^"]*"/g, "").trim() === n.toLowerCase());
    if (bare) return bare[1];
    if (npcs.has(n) || companions.has(n)) return n;
    const slug = slugify(n, "npc");
    if (npcs.has(slug) || companions.has(slug)) return slug;
    warnings.push(`Unknown character "${n}" in @nsfw(with=…); declare it with @npc/@companion first.`);
    return undefined;
  };

  // First pass registers characters so @nsfw(with=…) can reference later declarations.
  const parsed = raw.map((rb) => {
    const t = parseTags(rb.title);
    const b = parseTags(rb.body);
    return { rb, tags: [...t.tags, ...b.tags], titleText: t.stripped, summary: b.stripped };
  });
  for (const p of parsed) {
    for (const tag of p.tags) {
      const first = tag.positional[0];
      if (!first) continue;
      if (tag.type === "faction") {
        const { name, id } = nameAndId(first, "faction");
        if (!meta.factions.some((f) => f.id === id)) meta.factions.push({ id, name, ...(asPath(tag.kv.favours) ? { favours: asPath(tag.kv.favours) } : {}) });
        continue;
      }
      if (tag.type === "npc" || tag.type === "companion") {
        const existing = isExisting(tag);
        const { name, id } = charRef(first, tag.type);
        nameIndex.set(name.toLowerCase(), id);
        if (tag.type === "npc" && !npcs.has(id) && !companions.has(id)) {
          npcs.set(id, {
            id, name,
            ancestry: tag.kv.ancestry ?? tag.positional[1],
            role: tag.kv.role ?? tag.positional[2],
            age: tag.kv.age ? parseInt(tag.kv.age, 10) : undefined,
            tags: splitList(tag.kv.tags).map((s) => slugify(s, "tag")),
            ...(existing ? { existing: true } : {}),
          });
        } else if (tag.type === "companion" && !companions.has(id)) {
          npcs.delete(id);
          const cls = (tag.kv.class ?? tag.positional.find((x) => CLASSES.includes(x.toLowerCase() as SrdClass)))?.toLowerCase();
          const roles = splitList(tag.kv.role ?? tag.kv.roles).filter((r): r is CombatRole => ROLES.includes(r as CombatRole));
          companions.set(id, {
            id, name,
            ancestry: tag.kv.ancestry,
            class: CLASSES.includes(cls as SrdClass) ? (cls as SrdClass) : undefined,
            roles,
            ...(asPath(tag.kv.leaning) ? { leaning: asPath(tag.kv.leaning) } : {}),
            age: tag.kv.age ? parseInt(tag.kv.age, 10) : undefined,
            tags: splitList(tag.kv.tags).map((s) => slugify(s, "tag")),
            ...(existing ? { existing: true } : {}),
          });
        }
      }
    }
  }

  const beats: BeatDraft[] = [];
  let lastLocation: string | undefined;
  parsed.forEach((p, i) => {
    const titleClean = p.titleText.replace(/^\[[a-z]+\]\s*/i, "").trim() || `第${i + 1}幕`;
    const kind = inferKind(p.rb.title, p.rb.body, i, parsed.length);
    const id = uniqueId(slugify(`b${String(i + 1).padStart(2, "0")}_${titleClean}`, "beat").slice(0, 40), beatIds);
    const summary = isZh(meta.language) ? cleanAuthorNote(p.summary, (w) => warnings.push(`${id}: removed author notes ${w} from the summary (player text must be ${meta.language})`)) : p.summary;
    const beat: BeatDraft = {
      id, order: i, kind, title: titleClean, summary: summary || titleClean,
      tone: [], optional: kind === "side", location_ids: [], npc_ids: [], companion_ids: [],
      checks: [], fights: [], nsfw: [], flags: [], notes: "", branches: [], variants: [],
    };
    for (const tag of p.tags) {
      const first = tag.positional[0];
      switch (tag.type) {
        case "loc": case "location": {
          if (!first) break;
          const { name, id: lid } = nameAndId(first, "loc");
          if (!locations.has(lid)) {
            const kindArg = (tag.kv.kind ?? tag.positional[1])?.toLowerCase();
            locations.set(lid, {
              id: lid, name,
              kind: (["interior", "exterior", "district", "wilderness", "dungeon"] as const).find((k) => k === kindArg),
              parent_id: tag.kv.in ? nameAndId(tag.kv.in, "loc").id : undefined,
              tags: splitList(tag.kv.tags).map((s) => slugify(s, "tag")),
            });
          }
          if (!beat.location_ids.includes(lid)) beat.location_ids.push(lid);
          break;
        }
        case "npc": case "companion": {
          if (!first) break;
          const { id: cid } = charRef(first, tag.type);
          if (companions.has(cid)) { if (!beat.companion_ids.includes(cid)) beat.companion_ids.push(cid); }
          else if (!beat.npc_ids.includes(cid)) beat.npc_ids.push(cid);
          break;
        }
        case "check": beat.checks.push(parseCheck(tag, warnings, titleClean)); break;
        case "fight": case "encounter": beat.fights.push(parseFight(tag, (m) => warnings.push(`Beat "${titleClean}": ${m}`))); break;
        case "requires": case "if": {
          const gate = parseRequires(tag.positional.join(" "), (m) => warnings.push(`Beat "${titleClean}": ${m}`));
          beat.requires = andCond(beat.requires, gate);
          break;
        }
        case "nsfw": case "adult": {
          const n = parseNsfw(tag, resolveChar, (m) => warnings.push(`Beat "${titleClean}": ${m}`));
          if (n) beat.nsfw.push(n);
          break;
        }
        case "spice": case "module": {
          const n = parseSpice(tag, resolveChar, (m) => warnings.push(`Beat "${titleClean}": ${m}`));
          if (!n) break;
          beat.nsfw.push(n);
          for (const f of n.module!.carries) if (!beat.flags.includes(f)) beat.flags.push(f);
          break;
        }
        case "branch": case "choice": { const br = parseBranch(tag, warnings, titleClean); if (br) beat.branches.push(br); break; }
        case "path": { const pth = asPath(first); if (pth) beat.path = pth; break; }
        case "variant":
          for (const p of tag.positional) {
            const m = /^(heroic|evil|neutral)\s*[:=]\s*(.+)$/i.exec(p.trim());
            if (m) { beat.variants.push({ path: m[1]!.toLowerCase() as Path, summary: m[2]!.trim() }); continue; }
            // `lyria_lover: …` / `chapter2_ending=hero: …` / `heroic&lyria_lover: …`
            const f = /^([!a-z][a-z0-9_=!&:]*?)\s*[:：]\s*(.+)$/i.exec(p.trim());
            if (!f) continue;
            const terms = f[1]!.split("&");
            const path = terms.map((x) => asPath(x)).find(Boolean);
            const requires = parseRequires(terms.filter((x) => !asPath(x)).join(" "), (msg) => warnings.push(`Beat "${titleClean}": ${msg}`));
            if (requires) beat.variants.push({ path: path ?? "neutral", summary: f[2]!.trim(), requires });
          }
          break;
        case "shop": case "store": {
          const keeper = tag.kv.keeper ? resolveChar(tag.kv.keeper) : beat.npc_ids[0];
          const stock = splitList(tag.kv.stock ?? tag.kv.items).filter((it) => {
            if (ITEM_CATALOG[it]) return true;
            warnings.push(`Beat "${titleClean}": @shop item "${it}" is not in the item catalog (${Object.keys(ITEM_CATALOG).join(", ")}); ignored.`);
            return false;
          });
          const name = first ?? (keeper ? npcs.get(keeper)?.name ?? companions.get(keeper)?.name ?? keeper : titleClean);
          beat.shop = { id: slugify(tag.kv.id ?? `shop_${keeper ?? id}`, "shop"), name, ...(keeper ? { keeper } : {}), stock: (stock.length ? stock : ["potion_healing"]).map((item) => ({ item })) };
          break;
        }
        case "reward": {
          const rewards: RewardRequest[] = [];
          for (const p of tag.positional) {
            const m = /^([a-z0-9_]+)(?:\s*[x×*]\s*(\d+))?$/i.exec(p.trim());
            if (m && ITEM_CATALOG[m[1]!]) rewards.push({ item: m[1]!, count: Number(m[2] ?? 1) });
            else warnings.push(`Beat "${titleClean}": @reward item "${p.trim()}" is not in the item catalog (${Object.keys(ITEM_CATALOG).join(", ")}); ignored.`);
          }
          const gold = parseInt(tag.kv.gold ?? "", 10);
          if (gold > 0) rewards.push({ gold });
          if (rewards.length) beat.rewards = [...(beat.rewards ?? []), ...rewards];
          break;
        }
        case "faction": break;
        case "moral": { const md = parseMoral(tag) ?? { weights: { good: 2, grey: 2, evil: 2 } }; beat.moral = md; break; }
        case "flag": for (const f of tag.positional) beat.flags.push(slugify(f, "flag")); break;
        case "tone": beat.tone.push(...tag.positional); break;
        case "kind": if (first && BEAT_KINDS.includes(first as BeatKind)) beat.kind = first as BeatKind; break;
        case "wrap": beat.wrap = true; if (beat.kind === "side") beat.kind = "resolution"; break;
        case "optional": beat.optional = true; break;
        case "note": beat.notes += tag.positional.join(", "); break;
        default: warnings.push(`Beat "${titleClean}": unknown tag @${tag.type}(…) ignored.`);
      }
    }
    for (const n of beat.nsfw) {
      if (!n.path && beat.path) n.path = beat.path;
      if (n.path === "evil") n.framing = "dark";
      // Female-only romance: drop men named as partners or onlookers right here, so the warning says why.
      const isMan = (id: string) => isMale(companions.get(id) ?? npcs.get(id), meta.language);
      for (const id of n.with.filter(isMan)) warnings.push(`Beat "${titleClean}": @nsfw partner "${id}" is a man; intimate scenes are female-only, partner dropped.`);
      n.with = n.with.filter((id) => !isMan(id));
      if (n.module) {
        for (const id of n.module.observers.filter(isMan)) warnings.push(`Beat "${titleClean}": @spice observer "${id}" is a man; intimate scenes are female-only, observer dropped.`);
        n.module.observers = n.module.observers.filter((id) => !isMan(id));
      }
    }
    if (beat.location_ids.length === 0) {
      if (lastLocation) beat.location_ids.push(lastLocation);
      else {
        const lid = slugify(meta.title, "loc");
        locations.set(lid, { id: lid, name: meta.title, tags: [] });
        beat.location_ids.push(lid);
        warnings.push(`Beat "${titleClean}": no @loc; created default location "${lid}".`);
      }
    }
    lastLocation = beat.location_ids[0];
    if (beat.kind === "recruit" && beat.companion_ids.length === 0) {
      warnings.push(`Beat "${titleClean}" is a recruit beat but names no @companion.`);
    }
    beats.push(beat);
  });

  fillSpice(beats, companions, npcs, meta.language, warnings);
  markWrapBeats(beats);
  if (beats.length === 0) warnings.push("Outline produced no beats.");
  if (!beats.some((b) => b.fights.length > 0)) warnings.push("No @fight in outline; Runtime minimum needs at least one encounter.");
  if (!beats.some((b) => b.nsfw.length > 0)) warnings.push("No @nsfw beat in outline; chapter goal expects at least one adult side line with stat effects.");
  if (companions.size === 0) warnings.push("No @companion declared; chapter goal expects a recruitable companion.");
  for (const c of companions.values()) {
    if (isMale(c, meta.language)) warnings.push(`Companion "${c.name}" is a man; party companions must be beautiful girls.`);
  }
  if (!beats.some((b) => b.branches.some((br) => br.options.some((o) => o.path === "heroic") && br.options.some((o) => o.path === "evil")))) {
    warnings.push("No @branch with both heroic and evil options; the design expects mutually exclusive moral paths.");
  }

  const sheet: BeatSheet = {
    meta,
    beats,
    locations: [...locations.values()],
    npcs: [...npcs.values()],
    companions: [...companions.values()],
    warnings,
  };
  if (chain) applyChain(sheet, chain.info);
  else if (meta.continues?.source) warnings.push(`continues: ${meta.continues.source} was not loaded; carried characters and flags are missing`);
  return sheet;
}

/** Fill defaults on a (possibly hand-edited or JSON-imported) sheet. */
export function normalizeSheet(input: Partial<BeatSheet>): BeatSheet {
  const meta = { ...emptyMeta(), ...(input.meta ?? {}) };
  const warnings = [...(input.warnings ?? [])];
  const beats = (input.beats ?? []).map((b, i): BeatDraft => ({
    id: b.id ?? `b${String(i + 1).padStart(2, "0")}`,
    order: b.order ?? i,
    kind: b.kind ?? "side",
    title: b.title ?? `第${i + 1}幕`,
    summary: b.summary ?? b.title ?? "",
    tone: b.tone ?? [],
    optional: b.optional ?? b.kind === "side",
    location_ids: b.location_ids ?? [],
    npc_ids: b.npc_ids ?? [],
    companion_ids: b.companion_ids ?? [],
    checks: b.checks ?? [],
    fights: b.fights ?? [],
    nsfw: b.nsfw ?? [],
    flags: b.flags ?? [],
    notes: b.notes ?? "",
    ...(b.path ? { path: b.path } : {}),
    ...(b.moral ? { moral: b.moral } : {}),
    branches: b.branches ?? [],
    variants: b.variants ?? [],
    ...(b.requires ? { requires: b.requires } : {}),
    ...(b.key_points?.length ? { key_points: b.key_points } : {}),
    ...(b.art?.length ? { art: b.art } : {}),
    ...(b.shop ? { shop: b.shop } : {}),
    ...(b.rewards?.length ? { rewards: b.rewards } : {}),
    ...(b.wrap ? { wrap: true } : {}),
  })).map((b) => ({
    ...b,
    nsfw: b.nsfw.map((n) => ({
      ...n,
      tags: screenNsfwTags(n.tags ?? [], (bad) => warnings.push(`${b.id}: adult-beat tags removed (non-consensual content is not supported): ${bad.join(", ")}.`)),
      framing: n.framing ?? ((n.tags ?? []).some((t) => DARK_NSFW_TAGS.includes(t)) ? "dark" : "warm"),
    })),
  }));
  return {
    meta,
    beats,
    locations: (input.locations ?? []).map((l) => ({ ...l, tags: l.tags ?? [] })),
    npcs: (input.npcs ?? []).map((n) => ({ ...n, tags: n.tags ?? [] })),
    companions: (input.companions ?? []).map((c) => ({ ...c, roles: c.roles ?? [], tags: c.tags ?? [] })),
    warnings,
  };
}
