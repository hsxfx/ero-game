import { textOf } from "../core/ids";
import type { Pack, Text } from "../ir/types";
import { screenStyle } from "../llm/screen";
import { priorFromRuntime, type PriorChapter } from "../chain/prior";
import type { RuntimePack } from "../runtime/types";

/** Same player-visible line this many times or more reads as filler. */
const REPEAT_LIMIT = 3;

/**
 * Locked writing rules applied to the finished Studio model, whoever wrote it (stub, model or a
 * hand edit): itinerary narration, generic check results, stance-less choices, and lines repeated
 * across scenes. Warnings only; the language gate is the hard export check.
 */
export function styleReport(pack: Pack): string[] {
  const lang = pack.manifest.language;
  const items: { where: string; role: string; text: string }[] = [];
  const add = (where: string, role: string, t: Text | undefined) => {
    const text = t === undefined ? "" : textOf(t, lang).trim();
    if (text) items.push({ where, role, text });
  };
  for (const s of pack.tables.scenes) {
    for (const n of s.nodes) {
      add(`${s.id}.${n.id}`, "line", n.text);
      for (const c of n.choices ?? []) add(`${s.id}.${n.id}.${c.id}`, "choice", c.text);
    }
  }
  for (const c of pack.tables.checks) {
    add(`checks.${c.id}.label`, "choice", c.label);
    add(`checks.${c.id}.success`, "outcome", c.success.text);
    add(`checks.${c.id}.failure`, "outcome", c.failure.text);
  }
  for (const n of pack.tables.nsfw_beats) {
    add(`nsfw_beats.${n.id}.summary`, "line", n.summary);
    for (const a of n.mechanic.approaches ?? []) add(`nsfw_beats.${n.id}.${a.id}`, "choice", a.label);
    add(`nsfw_beats.${n.id}.refusal.label`, "choice", n.refusal.label);
    add(`nsfw_beats.${n.id}.refusal.text`, "refusal", n.refusal.text);
    add(`nsfw_beats.${n.id}.alternate.label`, "choice", n.alternate.label);
    add(`nsfw_beats.${n.id}.alternate.success`, "alternate", n.alternate.success.text);
    add(`nsfw_beats.${n.id}.alternate.failure`, "alternate", n.alternate.failure.text);
    add(`nsfw_beats.${n.id}.success`, "outcome", n.outcomes.success.text);
    add(`nsfw_beats.${n.id}.failure`, "outcome", n.outcomes.failure.text);
  }

  const out: string[] = [];
  for (const it of items) {
    for (const hit of screenStyle(it.text, it.role)) out.push(`style: ${it.where} ${hit.rule}: "${hit.match.slice(0, 40)}"`);
  }
  const seen = new Map<string, string[]>();
  for (const it of items) {
    if (it.role !== "line" && it.role !== "choice") continue;
    const key = it.text.replace(/^\[[^\]]*\]\s*/, "");
    if ([...key].length < 6) continue;
    (seen.get(key) ?? seen.set(key, []).get(key)!).push(it.where);
  }
  for (const [text, where] of seen) {
    if (where.length >= REPEAT_LIMIT) out.push(`style: repeated ×${where.length}: "${text.slice(0, 40)}" (${where.slice(0, 3).join(", ")}${where.length > 3 ? ", …" : ""})`);
  }
  return out;
}

/** Openers this close (character bigrams, names masked) read as the same sentence with new nouns. */
const OPENER_SIMILARITY = 0.7;
/** This many beats in a row playing exactly like a run of an earlier chapter is a repeated chapter. */
const SHAPE_RUN = 3;

function bigrams(t: string): Set<string> {
  const cs = [...t.replace(/[\s\p{P}]/gu, "")];
  return new Set(cs.slice(1).map((c, i) => cs[i]! + c));
}

function similarity(a: string, b: string): number {
  const x = bigrams(a), y = bigrams(b);
  if (!x.size || !y.size) return a === b ? 1 : 0;
  let both = 0;
  for (const g of x) if (y.has(g)) both++;
  return both / (x.size + y.size - both);
}

function longestRun(a: readonly string[], b: readonly string[]): { len: number; at: number; from: number } {
  let best = { len: 0, at: 0, from: 0 };
  for (let i = 0; i < a.length; i++) {
    for (let j = 0; j < b.length; j++) {
      let k = 0;
      while (i + k < a.length && j + k < b.length && a[i + k] === b[j + k]) k++;
      if (k > best.len) best = { len: k, at: i, from: j };
    }
  }
  return best;
}

/**
 * Repetition against earlier chapters (the `continues` chain, or packs generated just before): the
 * same player-visible line, a scene opening on the same sentence with new names, or a run of beats
 * that play in the same shape and order. Warnings, like the rest of the style report.
 */
export function crossChapterReport(runtime: RuntimePack, priors: readonly PriorChapter[]): string[] {
  if (!priors.length) return [];
  const now = priorFromRuntime(runtime);
  const names = [...new Set(runtime.characters.map((c) => c.name ?? "").concat(runtime.chapters.map((c) => c.title ?? "")).filter((n) => [...n].length > 1))]
    .sort((x, y) => y.length - x.length);
  const mask = (t: string) => names.reduce((acc, n) => acc.split(n).join("\u0000"), t);
  const out: string[] = [];
  for (const p of priors) {
    const before = new Set(p.lines.filter((l) => [...l].length >= 6));
    const counts = new Map<string, number>();
    for (const l of now.lines) if (before.has(l)) counts.set(l, (counts.get(l) ?? 0) + 1);
    for (const [l, n] of counts) out.push(`style: cross-chapter repeat of ${p.pack_id}${n > 1 ? ` ×${n}` : ""}: "${l.slice(0, 40)}"`);
    const priorOpeners = p.openers.map(mask);
    for (const o of now.openers) {
      if (counts.has(o)) continue;
      const m = mask(o);
      const near = priorOpeners.findIndex((q) => similarity(m, q) >= OPENER_SIMILARITY);
      if (near >= 0) out.push(`style: opener echoes ${p.pack_id}: "${o.slice(0, 30)}" ~ "${p.openers[near]!.slice(0, 30)}"`);
    }
    const run = longestRun(now.shapes, p.shapes);
    if (run.len >= SHAPE_RUN) out.push(`style: beat shapes repeat ${p.pack_id}: ${run.len} beats in a row from beat ${run.at + 1} play like its beats ${run.from + 1}–${run.from + run.len} (${now.shapes.slice(run.at, run.at + run.len).join(", ")})`);
  }
  return out;
}
