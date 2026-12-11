import { textOf } from "../core/ids";
import type { Pack, Text } from "../ir/types";
import { screenStyle } from "../llm/screen";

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
