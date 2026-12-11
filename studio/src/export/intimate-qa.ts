import { textOf } from "../core/ids";
import { intimateKind } from "../generators/stub/pools";
import type { Pack, Text } from "../ir/types";
import { screenProse, screenStyle } from "../llm/screen";

/** Business-talk wording; only a contract-kind beat (bargain, leverage, power play…) may offer it as the alternate. */
const BUSINESS = /生意|价码|价钱|契约|交易|筹码|条款|\bbusiness\b|\bdeal\b/i;

/**
 * Blocking QA for intimate and moral-die text, whoever wrote it (stub, model or hand edit):
 *   - prose screen (AI-speak, itinerary narration, tag/stat text) on every adult-beat and moral-die line;
 *   - the same adult or moral line on two records;
 *   - refuse/alternate exits that are templates: the same wording with only partner/place swapped,
 *     a bare "回绝某某", or a business-talk alternate on a beat that isn't a deal.
 */
export function intimateQa(pack: Pack): string[] {
  const lang = pack.manifest.language;
  const t = (x: Text | undefined) => (x === undefined ? "" : textOf(x, lang).trim());
  const nameOf = (id: string) => {
    const row = pack.tables.npcs.find((n) => n.id === id) ?? pack.tables.companions.find((c) => c.id === id) ?? pack.tables.locations.find((l) => l.id === id);
    return row ? t(row.name as Text) : id;
  };
  const out: string[] = [];
  const lines: { where: string; record: string; text: string; choice: boolean }[] = [];
  const add = (record: string, where: string, x: Text | undefined, choice = false) => {
    const text = t(x);
    if (text) lines.push({ where, record, text, choice });
  };

  for (const n of pack.tables.nsfw_beats) {
    const r = `nsfw_beats.${n.id}`;
    add(r, `${r}.summary`, n.summary);
    for (const a of n.mechanic.approaches ?? []) add(r, `${r}.${a.id}`, a.label, true);
    add(r, `${r}.refusal.label`, n.refusal.label, true);
    add(r, `${r}.refusal.text`, n.refusal.text);
    add(r, `${r}.alternate.label`, n.alternate.label, true);
    add(r, `${r}.alternate.success`, n.alternate.success.text);
    add(r, `${r}.alternate.failure`, n.alternate.failure.text);
    add(r, `${r}.success`, n.outcomes.success.text);
    add(r, `${r}.failure`, n.outcomes.failure.text);
    n.moral_die?.table.forEach((row, i) => add(r, `${r}.moral_die[${i}]`, row.text));
  }
  for (const c of pack.tables.checks) c.moral_die?.table.forEach((row, i) => add(`checks.${c.id}`, `checks.${c.id}.moral_die[${i}]`, row.text));
  for (const s of pack.tables.scenes) {
    for (const n of s.nodes) {
      if (n.kind !== "moral") continue;
      const r = `scenes.${s.id}.${n.id}`;
      add(r, `${r}.text`, n.text);
      n.moral_die?.table.forEach((row, i) => add(r, `${r}.moral_die[${i}]`, row.text));
    }
  }

  for (const l of lines) {
    for (const h of screenProse(l.text)) out.push(`qa: ${l.where} ${h.rule}: "${h.match.slice(0, 30)}"`);
    if (l.choice) for (const h of screenStyle(l.text, "choice")) out.push(`qa: ${l.where} ${h.rule}: "${h.match.slice(0, 30)}"`);
  }
  const records = new Map<string, Set<string>>();
  for (const l of lines) (records.get(l.text) ?? records.set(l.text, new Set()).get(l.text)!).add(l.record);
  for (const [text, rs] of records) {
    if (rs.size >= 2 && [...text].length >= 6) out.push(`qa: repeated adult/moral line ×${rs.size}: "${text.slice(0, 30)}" (${[...rs].slice(0, 3).join(", ")})`);
  }

  // Exits compared as templates: partner and place masked.
  const templates = new Map<string, string[]>();
  for (const n of pack.tables.nsfw_beats) {
    const who = n.participants.map(nameOf);
    const loc = nameOf(n.location_id);
    const mask = (x: string) => [...who, loc].filter(Boolean).reduce((s, w) => s.split(w).join("…"), x);
    const kind = intimateKind(n.tags, n.framing ?? "warm");
    for (const [field, x] of [["refusal", n.refusal.label], ["alternate", n.alternate.label]] as const) {
      const label = t(x);
      if (!label) continue;
      const m = mask(label);
      (templates.get(`${field}|${m}`) ?? templates.set(`${field}|${m}`, []).get(`${field}|${m}`)!).push(n.id);
      if (m.replace(/[…\s\p{P}]/gu, "").length < 6) out.push(`qa: nsfw_beats.${n.id}.${field} templated_exit: "${label}" has no stance beyond the partner's name`);
    }
    if (kind !== "contract" && BUSINESS.test(t(n.alternate.label))) {
      out.push(`qa: nsfw_beats.${n.id}.alternate alternate_mismatch: "${t(n.alternate.label)}" talks business on a ${kind} beat (${n.tags.join(", ")})`);
    }
  }
  for (const [key, ids] of templates) {
    if (ids.length >= 2) out.push(`qa: templated_exit ×${ids.length}: ${key.split("|")[0]} "${key.split("|")[1]!.slice(0, 30)}" (${ids.join(", ")})`);
  }
  return out;
}
