import { textOf } from "../core/ids";
import { intimateBrief, screenIntimate, type IntimateRole, type IntimateScene } from "../core/intimate-screen";
import { intimateKind } from "./stub/pools";
import type { NsfwBeat, Text } from "../ir/types";
import { extractJson } from "../llm/json";
import { fixHint, proseGuide, screenProseQa } from "../llm/prose-guide";
import { jaccard, tokens } from "../scoring/scorers";
import { contextBlock, languageGuide, rulesBlock, styleBlock } from "../llm/rules";
import { cjkRatio, screenProse, screenStyle, screenText } from "../llm/screen";
import type { LlmClient } from "../llm/types";
import type { InjectedContext, SlotGenerator, SlotKind, SlotResult, SlotSpec } from "./contracts";

/** Keys whose values are player-facing prose. Names, ids, tags and art prompts are never rewritten. */
const PROSE_KEYS = new Set(["title", "summary", "text", "label", "motivation", "secret", "bio", "line", "description", "sample_lines"]);
const SKIP_KEYS = new Set(["provenance", "prompt_fields", "name", "id", "tags", "style"]);

export interface TextSlot {
  path: string;
  /** What the line is: narration, dialogue, choice, outcome, title, refusal, alternate, banter... */
  role: string;
  speaker?: string;
  /** Inside an intimate beat: consent screening applies. */
  adult: boolean;
  source: string;
  /** Mechanics tag kept verbatim in front of the written text, e.g. "[说服·难度12]". */
  prefix?: string;
}

function roleOf(path: string, key: string): string {
  if (/effects\[\d+\]\.label$/.test(path)) return "status_name";
  if (/moral_die/.test(path)) return "moral_outcome";
  if (/refusal/.test(path)) return "refusal";
  if (/alternate/.test(path)) return "alternate";
  if (/choices\[\d+\]\.text$/.test(path) || key === "label") return "choice";
  if (/outcomes|success|failure|rows/.test(path)) return "outcome";
  if (/banter/.test(path)) return "banter";
  if (key === "sample_lines") return "voice_sample";
  if (key === "title" || key === "summary") return key;
  return key === "text" ? "line" : key;
}

function mechanicsPrefix(source: string): string | undefined {
  return /^\[[^\]]*(?:DC \d+|难度\d+)[^\]]*\]/.exec(source)?.[0];
}

/** Collect every prose field under `value` (a slot's primary record and extras). */
export function collectTextSlots(value: unknown, lang: string, path = "", adult = false, speaker?: string, out: TextSlot[] = []): TextSlot[] {
  if (Array.isArray(value)) {
    value.forEach((v, i) => collectTextSlots(v, lang, `${path}[${i}]`, adult, speaker, out));
    return out;
  }
  if (!value || typeof value !== "object") return out;
  const o = value as Record<string, unknown>;
  const isAdult = adult || o.consent === true || o.kind === "nsfw" || typeof o.nsfw_beat_id === "string";
  const who = typeof o.speaker === "string" ? o.speaker : speaker;
  for (const [k, v] of Object.entries(o)) {
    if (SKIP_KEYS.has(k)) continue;
    const p = path ? `${path}.${k}` : k;
    if (PROSE_KEYS.has(k)) {
      const items: [string, unknown][] = k === "sample_lines" && Array.isArray(v) ? v.map((x, i) => [`${p}[${i}]`, x]) : [[p, v]];
      for (const [ip, iv] of items) {
        if (typeof iv !== "string" && !(iv && typeof iv === "object" && !Array.isArray(iv))) continue;
        if (typeof iv === "object" && Object.values(iv as object).some((x) => typeof x !== "string")) continue;
        const source = textOf(iv as Text, lang);
        if (!source.trim()) continue;
        const prefix = mechanicsPrefix(source);
        out.push({ path: ip, role: roleOf(ip, k), ...(who && k === "text" ? { speaker: who } : {}), adult: isAdult, source, ...(prefix ? { prefix } : {}) });
      }
    } else if (v && typeof v === "object") {
      collectTextSlots(v, lang, p, isAdult, who, out);
    }
  }
  return out;
}

function setAt(root: unknown, path: string, value: unknown): void {
  const parts = path.match(/[^.[\]]+/g)!;
  let cur = root as Record<string, unknown>;
  for (let i = 0; i < parts.length - 1; i++) cur = cur[parts[i]!] as Record<string, unknown>;
  cur[parts[parts.length - 1]!] = value;
}

export class WriterRejected extends Error {}

export interface WriterOptions {
  temperature?: number;
  /** Minimum CJK share per line when the pack language is Chinese (default 0.5). */
  minCjk?: number;
  maxChars?: number;
  /** Set for intimate beats: their adult texts also go through `screenIntimate`. */
  intimate?: IntimateScene;
  /** Rewrite rounds after a reply fails the prose screens (default 2). Safety hits are never rewritten. */
  maxRewrites?: number;
}

/** One screen finding on one writer path. `safety` findings reject the candidate without a rewrite. */
export interface WriterViolation { path: string; rule: string; match: string; safety?: boolean }

const fmt = (v: WriterViolation) => `${v.path}: ${v.rule}${v.match ? ` (${v.match})` : ""}`;

/** Which intimate line a writer path is; undefined for titles and fields the prose screen doesn't read. */
export function intimateRoleOf(path: string): IntimateRole | undefined {
  if (/^record\.outcomes\.success\.text$/.test(path)) return "success";
  if (/^record\.outcomes\.failure\.text$/.test(path)) return "failure";
  if (/^record\.summary$/.test(path)) return "summary";
  if (/^record\.refusal\.text$/.test(path)) return "refusal";
  if (/^record\.alternate\.(success|failure)\.text$/.test(path)) return "alternate";
  return undefined;
}

/** Every screen finding for a writer reply (empty = accepted). */
export function writerViolations(slots: TextSlot[], texts: Record<string, unknown>, lang: string, o: WriterOptions = {}): WriterViolation[] {
  const out: WriterViolation[] = [];
  const maxChars = o.maxChars ?? 600;
  for (const s of slots) {
    const path = s.path;
    const t = texts[path];
    if (typeof t !== "string" || !t.trim()) { out.push({ path, rule: "missing", match: "" }); continue; }
    if (t.length > maxChars) out.push({ path, rule: "chars", match: `${t.length} > ${maxChars}` });
    if (lang.startsWith("zh") && t.length >= 4 && cjkRatio(t) < (o.minCjk ?? 0.5)) out.push({ path, rule: `not ${lang}`, match: `${Math.round(cjkRatio(t) * 100)}% CJK` });
    for (const hit of screenText(t, s.adult)) out.push({ path, rule: hit.rule, match: `"${hit.match}"`, safety: true });
    for (const hit of screenStyle(t, s.role)) out.push({ path, rule: hit.rule, match: `"${hit.match.slice(0, 30)}"` });
    if (s.adult || path.includes("moral_die")) {
      const prose = screenProse(t);
      for (const hit of prose) out.push({ path, rule: hit.rule, match: `"${hit.match.slice(0, 30)}"` });
      if (lang.startsWith("zh")) for (const hit of screenProseQa(t)) if (!prose.some((p) => p.rule === "ai_speak" && p.match === hit.match)) out.push({ path, rule: hit.rule, match: `"${hit.match}" ${hit.why}` });
    }
    const role = o.intimate && intimateRoleOf(path);
    if (role) for (const hit of screenIntimate(t, role, o.intimate!)) if (hit.severity === "error") out.push({ path, rule: `intimate ${hit.rule}`, match: hit.match.slice(0, 40) });
  }
  return out;
}

/** Check a writer reply against its text slots; returns rejection reasons (empty = accepted). */
export function screenWriterReply(slots: TextSlot[], texts: Record<string, unknown>, lang: string, o: WriterOptions = {}): string[] {
  return writerViolations(slots, texts, lang, o).map(fmt);
}

/** Prose roles whose draft is a skeleton the model must rewrite (titles, labels and names may stay). */
const REWRITE_ROLES = new Set(["line", "outcome", "refusal", "alternate", "summary", "banter", "moral_outcome", "description"]);
/** Bigram similarity at which a written text counts as the draft handed back. */
export const NEAR_COPY = 0.8;

/** Share of the rewritable prose, by characters, that is a near-copy of its stub draft. */
export function draftCopyShare(slots: TextSlot[], texts: Record<string, unknown>): number {
  let all = 0;
  let copied = 0;
  for (const s of slots) {
    const t = texts[s.path];
    const draft = s.source.replace(/^\[[^\]]+\]\s*/, "");
    if (!REWRITE_ROLES.has(s.role) || typeof t !== "string" || draft.length < 12) continue;
    all += draft.length;
    if (jaccard(tokens(t), tokens(draft)) >= NEAR_COPY) copied += draft.length;
  }
  return all ? copied / all : 0;
}

/** User-prompt addendum that sends the failing paths back with what to fix. */
export function rewriteRequest(violations: WriterViolation[], texts: Record<string, unknown>, lang: string, round: number): string {
  const paths = [...new Set(violations.map((v) => v.path))];
  const items = paths.map((path) => ({
    path,
    previous: typeof texts[path] === "string" ? texts[path] : "",
    fix: violations.filter((v) => v.path === path).map((v) => `${v.rule}${v.match ? ` ${v.match}` : ""} → ${fixHint(v.rule.replace(/^intimate /, ""), lang)}`),
  }));
  return [
    `REWRITE ROUND ${round}: these texts failed the prose screens. Rewrite only these paths, fixing every listed problem; keep each line's meaning, speaker and consequence.`,
    JSON.stringify(items, null, 0),
    'Reply with JSON only: {"texts": {"<path>": "<text>", ...}} covering exactly these paths.',
  ].join("\n");
}

/**
 * LLM-as-writer over a rules-safe skeleton. The base generator (normally the stub) builds
 * structure: ids, choices with roles, refuse consequences, stat deltas, checks and routing.
 * The model writes the player-facing text for every prose field, constrained by the story
 * so far, cast facts and the locked rules. Structure is never taken from the model, so the
 * consent / full-choice / refuse-effect / stat-delta rules hold by construction; the text is
 * screened and a rejected reply invalidates only this candidate.
 */
export function createWriterGenerator<K extends SlotKind>(base: SlotGenerator<K>, client: LlmClient, opts: WriterOptions = {}): SlotGenerator<K> {
  return {
    id: `writer.${client.id}.${base.kind}`,
    version: "0.1.0",
    kind: base.kind,
    async generate(ctx: InjectedContext, slot: SlotSpec<K>): Promise<SlotResult<K>> {
      const draft = await base.generate(ctx, slot);
      const lang = ctx.constraints.language;
      const doc = structuredClone({ record: draft.record, ...(draft.extras ? { extras: draft.extras } : {}) });
      const slots = collectTextSlots(doc, lang);
      if (!slots.length) return draft;
      const nsfw = base.kind === "nsfw_beat" ? (draft.record as unknown as NsfwBeat) : undefined;
      const intimate: IntimateScene | undefined = nsfw ? { kind: intimateKind(nsfw.tags, nsfw.framing ?? "warm"), language: lang, textOnly: true, framing: nsfw.framing ?? "warm" } : undefined;
      const system = [
        "You are the writer for an adult (18+) fantasy CRPG. The game's structure is fixed; you only write the words.",
        languageGuide(lang),
        rulesBlock(),
        styleBlock(lang),
        proseGuide(lang),
        ...(intimate ? [intimateBrief(lang, intimate.kind, intimate.textOnly, intimate.framing ?? "warm")] : []),
        "Rewrite every listed text in the target language as finished game prose. Keep each line's meaning, speaker and consequence;",
        "make it specific to this beat and cast. Choices are short (under 30 characters), start with a verb and carry a stance. Narration 1-3 sentences, except intimate success prose (see the intimate rules).",
        "Outcome lines (role outcome / alternate / refusal) must spell out the concrete consequence listed in their draft.",
        "Each draft is a skeleton, not finished text: rewrite every narration and outcome in your own words. A reply that hands drafts back unchanged loses to candidates that rewrote them.",
        "Outcome lines run 2-3 sentences: the consequence, plus one concrete detail anchored in this scene (an object, a sound, a light or a smell of this location or cast).",
        ...(intimate ? ["Intimate beat: refusal, alternate and failure outcomes are 2-3 sentences too, with a sensory detail of the place and the partner's own reaction; the success text follows the intimate rules below."] : []),
        "Do not include mechanics tags like [DC 12]; they are added automatically.",
        'Reply with JSON only: {"texts": {"<path>": "<text>", ...}} covering every path.',
      ].join("\n");
      const user = [
        contextBlock(ctx, slot),
        `TEXTS:\n${JSON.stringify(slots.map((s) => ({ path: s.path, role: s.role, ...(s.speaker ? { speaker: s.speaker } : {}), ...(s.adult ? { adult: true } : {}), draft: s.prefix ? s.source.replace(/^\[[^\]]+\]\s*/, "") : s.source })), null, 0)}`,
      ].join("\n");
      const reply = await client.complete({
        system, user, key: `write:${slot.key}#${ctx.candidate}`, schema_ref: "writer-texts", seed: Math.floor(ctx.rng.next() * 2 ** 31), temperature: opts.temperature ?? 0.9,
      });
      const screenOpts = { ...opts, ...(intimate ? { intimate } : {}) };
      const texts: Record<string, unknown> = { ...((extractJson(reply) as { texts?: Record<string, unknown> }).texts ?? {}) };
      let found = writerViolations(slots, texts, lang, screenOpts);
      const fixed: string[] = [];
      let rounds = 0;
      const reject = (why: string) => {
        const shown = found.map(fmt);
        return new WriterRejected(`writer reply rejected${why}: ${shown.slice(0, 4).join("; ")}${shown.length > 4 ? ` (+${shown.length - 4})` : ""}`);
      };
      for (let round = 1; found.length && round <= (opts.maxRewrites ?? 2); round++) {
        if (found.some((v) => v.safety)) break;
        rounds = round;
        let again: Record<string, unknown>;
        try {
          const r = await client.complete({
            system, user: `${user}\n${rewriteRequest(found, texts, lang, round)}`, key: `write:${slot.key}#${ctx.candidate}/fix${round}`,
            schema_ref: "writer-texts", seed: Math.floor(ctx.rng.next() * 2 ** 31), temperature: opts.temperature ?? 0.9,
          });
          again = (extractJson(r) as { texts?: Record<string, unknown> }).texts ?? {};
        } catch (e) {
          throw reject(` (rewrite ${round} failed: ${(e as Error).message})`);
        }
        const before = found;
        for (const path of new Set(before.map((v) => v.path))) if (path in again) texts[path] = again[path];
        found = writerViolations(slots, texts, lang, screenOpts);
        const cleared = before.filter((b) => !found.some((f) => f.path === b.path && f.rule === b.rule && f.match === b.match));
        if (cleared.length) fixed.push(`rewrite ${round}: ${cleared.map(fmt).join("; ")}`);
      }
      if (found.length) throw reject(rounds ? ` after ${rounds} rewrite(s)` : "");
      for (const s of slots) {
        const body = (texts[s.path] as string).trim().replace(/^\[[^\]]+\]\s*/, "");
        const written = s.prefix ? `${s.prefix} ${body}` : body;
        setAt(doc, s.path, written);
      }
      return {
        record: doc.record as SlotResult<K>["record"],
        ...(doc.extras ? { extras: doc.extras as SlotResult<K>["extras"] } : {}),
        draft_copy: Math.round(draftCopyShare(slots, texts) * 1000) / 1000,
        notes: [...(draft.notes ?? []), `writer: ${slots.length} texts by ${client.id}`, ...fixed.map((f) => `writer ${f}`)],
      };
    },
  };
}
