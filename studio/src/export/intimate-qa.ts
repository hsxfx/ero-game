import { textOf } from "../core/ids";
import { intimateKind } from "../generators/stub/pools";
import { screenIntimate, type IntimateRole } from "../core/intimate-screen";
import type { ArtSlot, Pack, Text } from "../ir/types";
import { screenProse, screenStyle } from "../llm/screen";

/** Business-talk wording; only a contract-kind beat (bargain, leverage, power play…) may offer it as the alternate. */
const BUSINESS = /生意|价码|价钱|契约|交易|筹码|条款|\bbusiness\b|\bdeal\b/i;

/**
 * Blocking QA for intimate and moral-die text, whoever wrote it (stub, model or hand edit):
 *   - prose screen (AI-speak, itinerary narration, tag/stat text) on every adult-beat and moral-die line;
 *   - the same adult or moral line on two records;
 *   - refuse/alternate exits that are templates: the same wording with only partner/place swapped,
 *     a bare "回绝某某", or a business-talk alternate on a beat that isn't a deal;
 *   - intimate prose (`intimateProseQa`): stock metaphors, telling instead of showing, success prose
 *     no finer than a CG caption, and one success template shared across beats.
 */
export function intimateQa(pack: Pack, art: ArtSlot[] = []): string[] {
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
  return [...out, ...intimateProseQa(pack, art).errors];
}

/** One success sentence (names masked) in this many beats is a stock line, not a scene. */
const SENTENCE_LIMIT = 4;
/** Two beats whose success prose shares this much of the shorter text are one template. */
const PAIR_SHARE = 0.5;
const sentencesOf = (x: string) => x.split(/(?<=[。！？!?])(?![」”])|(?<=[」”])(?=[^，。！？、]|$)/).map((y) => y.trim()).filter((y) => y.replace(/[\s\p{P}…]/gu, "").length >= 10);

/** Intimate-prose findings (core/intimate-screen.ts) plus cross-beat success templates; warnings never block. */
export function intimateProseQa(pack: Pack, art: ArtSlot[] = []): { errors: string[]; warnings: string[] } {
  const lang = pack.manifest.language;
  const t = (x: Text | undefined) => (x === undefined ? "" : textOf(x, lang).trim());
  const names = [...pack.tables.npcs, ...pack.tables.companions, ...pack.tables.locations].map((r) => t(r.name as Text))
    .filter((n) => n.length > 1).sort((a, b) => b.length - a.length);
  const mask = (x: string) => names.reduce((acc, n) => acc.split(n).join("…"), x);
  const errors: string[] = [];
  const warnings: string[] = [];
  const successes: { id: string; masked: string }[] = [];
  for (const n of pack.tables.nsfw_beats) {
    const cg = art.find((a) => a.type === "cg" && (n.art_slot_ids ?? []).includes(a.id));
    const caption = cg?.notes ?? cg?.prompt_fields?.description;
    const scene = { kind: intimateKind(n.tags, n.framing ?? "warm"), language: lang, textOnly: !(cg && (cg.status === "selected" || cg.file)), ...(caption ? { caption } : {}) };
    const lines: [string, IntimateRole, string][] = [
      ["summary", "summary", t(n.summary)], ["success", "success", t(n.outcomes.success.text)], ["failure", "failure", t(n.outcomes.failure.text)],
      ["refusal.text", "refusal", t(n.refusal.text)], ["alternate.success", "alternate", t(n.alternate.success.text)], ["alternate.failure", "alternate", t(n.alternate.failure.text)],
    ];
    for (const [where, role, text] of lines) {
      if (!text) continue;
      for (const h of screenIntimate(text, role, scene)) (h.severity === "error" ? errors : warnings).push(`qa: nsfw_beats.${n.id}.${where} ${h.rule}: ${h.match.slice(0, 80)}`);
    }
    const s = t(n.outcomes.success.text);
    if (s) successes.push({ id: n.id, masked: mask(s) });
    for (const p of n.participants) {
      const row = pack.tables.companions.find((c) => c.id === p) ?? pack.tables.npcs.find((c) => c.id === p);
      const name = row ? t(row.name as Text) : "";
      const times = name ? s.split(name).length - 1 : 0;
      if (times >= 4) warnings.push(`qa: nsfw_beats.${n.id}.success name_repeat: 「${name}」出现 ${times} 次，后文用称呼或代词`);
      const pronouns = (row?.pronouns ?? "").trim();
      if (/^(he|him|his|他)$/i.test(pronouns) || /\bhe\/him\b/i.test(pronouns)) {
        errors.push(`qa: nsfw_beats.${n.id}.participants male_partner: ${p} (${pronouns || name})`);
      }
    }
  }
  const where = new Map<string, string[]>();
  for (const x of successes) for (const sen of new Set(sentencesOf(x.masked))) (where.get(sen) ?? where.set(sen, []).get(sen)!).push(x.id);
  for (const [sen, ids] of where) {
    if (ids.length < 2) continue;
    (ids.length >= SENTENCE_LIMIT ? errors : warnings).push(`qa: nsfw_beats.${ids.slice(0, 3).join("/")}${ids.length > 3 ? "/…" : ""} success_template: ${ids.length} 场共用「${sen.slice(0, 30)}」`);
  }
  for (let i = 0; i < successes.length; i++) {
    for (let j = i + 1; j < successes.length; j++) {
      const a = successes[i]!;
      const b = successes[j]!;
      const shortest = Math.min(a.masked.length, b.masked.length);
      const shared = sentencesOf(a.masked).filter((x) => b.masked.includes(x)).join("").length;
      if (shared >= PAIR_SHARE * shortest) errors.push(`qa: nsfw_beats.${a.id}/${b.id} success_template: 正文有 ${Math.round((100 * shared) / shortest)}% 相同`);
    }
  }
  return { errors, warnings };
}
