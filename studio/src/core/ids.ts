import { hashHex } from "./rng";
import type { Text } from "../ir/types";

const ID_RE = /^[a-z][a-z0-9_]{0,63}$/;

export function isId(s: string): boolean {
  return ID_RE.test(s);
}

/**
 * Turn a display name into a schema id. Non-ASCII names (e.g. 莉瑞尔) fall back to a
 * stable hash so CJK outlines still get deterministic ids; authors can override with
 * the `Name:id` syntax in outlines.
 */
export function slugify(name: string, prefix = "x"): string {
  const ascii = name
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  let id = ascii;
  if (!id || !/[a-z]/.test(id)) id = `${prefix}_${hashHex(name).slice(0, 6)}`;
  if (!/^[a-z]/.test(id)) id = `${prefix}_${id}`;
  return id.slice(0, 64).replace(/_+$/, "");
}

/** Ensure uniqueness within a set by appending _2, _3, ... */
export function uniqueId(base: string, taken: Set<string>): string {
  let id = base;
  let n = 2;
  while (taken.has(id)) id = `${base.slice(0, 60)}_${n++}`;
  taken.add(id);
  return id;
}

export function textOf(t: Text | undefined, lang = "en"): string {
  if (t === undefined) return "";
  if (typeof t === "string") return t;
  return t[lang] ?? t[lang.split("-")[0]!] ?? Object.values(t)[0] ?? "";
}
