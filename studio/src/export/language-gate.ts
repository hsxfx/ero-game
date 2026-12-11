import { isZh } from "../i18n/strings";
import type { RuntimePack } from "../runtime/types";

/** Runtime fields a player reads. Ids, tags, art keys, rules refs and stat ids are never checked. */
const PLAYER_KEYS = new Set(["text", "name", "title", "bio", "description", "label", "locked_text", "roll_text", "lean_label", "prompt", "summary", "reason", "body"]);

function walk(value: unknown, path: string, out: { path: string; text: string }[], player = false): void {
  if (typeof value === "string") {
    if (player) out.push({ path, text: value });
  } else if (Array.isArray(value)) {
    value.forEach((v, i) => walk(v, `${path}[${i}]`, out, player));
  } else if (value && typeof value === "object") {
    for (const [k, v] of Object.entries(value)) {
      if (k === "art" || k === "build" || k === "rules_refs" || k === "tags") continue;
      walk(v, path ? `${path}.${k}` : k, out, PLAYER_KEYS.has(k));
    }
  }
}

/** Latin words in a Chinese string. Dice notation (1d6, d20, 2d8+3) is the only Latin allowed, as in tools/pack-export. */
export function foreignWords(text: string): string[] {
  return (text.match(/[A-Za-z]+/g) ?? []).filter((w) => !/^\d*d\d+$/.test(w) && !/^d\d+$/.test(w));
}

export function foreignText(text: string): boolean {
  return foreignWords(text.replace(/\b\d*d\d+(?:[+-]\d+)?\b/g, "")).length > 0;
}

/**
 * Export gate for the locked rule "English stub text never ships in a Chinese pack": every
 * player-facing runtime string in a zh pack must be Chinese. Returns one error per offending field.
 */
export function languageGate(pack: RuntimePack): string[] {
  const lang = pack.manifest.language ?? "";
  if (!isZh(lang)) return [];
  const fields: { path: string; text: string }[] = [];
  for (const [k, v] of Object.entries(pack)) walk(v, k, fields);
  return fields.filter((f) => foreignText(f.text)).map((f) => `language: ${f.path} has English ${foreignWords(f.text.replace(/\b\d*d\d+(?:[+-]\d+)?\b/g, "")).slice(0, 4).join(" ")}: "${f.text.slice(0, 60)}"`);
}
