import { textOf } from "../core/ids";
import { intimateBrief, screenIntimate, type IntimateRole, type IntimateScene } from "../core/intimate-screen";
import { intimateKind } from "./stub/pools";
import type { NsfwBeat, Text } from "../ir/types";
import { extractJson } from "../llm/json";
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
}

/** Which intimate line a writer path is; undefined for titles and fields the prose screen doesn't read. */
export function intimateRoleOf(path: string): IntimateRole | undefined {
  if (/^record\.outcomes\.success\.text$/.test(path)) return "success";
  if (/^record\.outcomes\.failure\.text$/.test(path)) return "failure";
  if (/^record\.summary$/.test(path)) return "summary";
  if (/^record\.refusal\.text$/.test(path)) return "refusal";
  if (/^record\.alternate\.(success|failure)\.text$/.test(path)) return "alternate";
  return undefined;
}

/** Check a writer reply against its text slots; returns rejection reasons (empty = accepted). */
export function screenWriterReply(slots: TextSlot[], texts: Record<string, unknown>, lang: string, o: WriterOptions = {}): string[] {
  const errs: string[] = [];
  const maxChars = o.maxChars ?? 600;
  for (const s of slots) {
    const t = texts[s.path];
    if (typeof t !== "string" || !t.trim()) { errs.push(`${s.path}: missing`); continue; }
    if (t.length > maxChars) errs.push(`${s.path}: ${t.length} chars > ${maxChars}`);
    if (lang.startsWith("zh") && t.length >= 4 && cjkRatio(t) < (o.minCjk ?? 0.5)) errs.push(`${s.path}: not ${lang} (${Math.round(cjkRatio(t) * 100)}% CJK)`);
    for (const hit of screenText(t, s.adult)) errs.push(`${s.path}: ${hit.rule} ("${hit.match}")`);
    for (const hit of screenStyle(t, s.role)) errs.push(`${s.path}: ${hit.rule} ("${hit.match.slice(0, 30)}")`);
    if (s.adult || s.path.includes("moral_die")) for (const hit of screenProse(t)) errs.push(`${s.path}: ${hit.rule} ("${hit.match.slice(0, 30)}")`);
    const role = o.intimate && intimateRoleOf(s.path);
    if (role) for (const hit of screenIntimate(t, role, o.intimate!)) if (hit.severity === "error") errs.push(`${s.path}: intimate ${hit.rule} (${hit.match.slice(0, 40)})`);
  }
  return errs;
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
      const intimate: IntimateScene | undefined = nsfw ? { kind: intimateKind(nsfw.tags, nsfw.framing ?? "warm"), language: lang, textOnly: true } : undefined;
      const system = [
        "You are the writer for an adult (18+) fantasy CRPG. The game's structure is fixed; you only write the words.",
        languageGuide(lang),
        rulesBlock(),
        styleBlock(lang),
        ...(intimate ? [intimateBrief(lang, intimate.kind, intimate.textOnly)] : []),
        "Rewrite every listed text in the target language as finished game prose. Keep each line's meaning, speaker and consequence;",
        "make it specific to this beat and cast. Choices are short (under 30 characters), start with a verb and carry a stance. Narration 1-3 sentences, except intimate success prose (see the intimate rules).",
        "Outcome lines (role outcome / alternate / refusal) must spell out the concrete consequence listed in their draft.",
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
      const parsed = extractJson(reply) as { texts?: Record<string, unknown> };
      const texts = parsed.texts ?? {};
      const errs = screenWriterReply(slots, texts, lang, { ...opts, ...(intimate ? { intimate } : {}) });
      if (errs.length) throw new WriterRejected(`writer reply rejected: ${errs.slice(0, 4).join("; ")}${errs.length > 4 ? ` (+${errs.length - 4})` : ""}`);
      for (const s of slots) {
        const body = (texts[s.path] as string).trim().replace(/^\[[^\]]+\]\s*/, "");
        const written = s.prefix ? `${s.prefix} ${body}` : body;
        setAt(doc, s.path, written);
      }
      return {
        record: doc.record as SlotResult<K>["record"],
        ...(doc.extras ? { extras: doc.extras as SlotResult<K>["extras"] } : {}),
        notes: [...(draft.notes ?? []), `writer: ${slots.length} texts by ${client.id}`],
      };
    },
  };
}
