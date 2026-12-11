import { hashString } from "../../core/rng";
import { textOf } from "../../core/ids";
import type { Text } from "../../ir/types";
import type { InjectedContext } from "../contracts";

export const STUB_VERSION = "0.1.0";

export function fill(template: string, vars: Record<string, string>): string {
  return template.replace(/\{(\w+)\}/g, (_m, k: string) => vars[k] ?? `{${k}}`);
}

/** Display name of any character/location id from canon (falls back to the id). */
export function nameOf(ctx: InjectedContext, id: string): string {
  if (id === "pc") return "you";
  const row = ctx.canon.get("npcs", id) ?? ctx.canon.get("companions", id) ?? ctx.canon.get("locations", id);
  if (row) return textOf(row.name as Text, ctx.constraints.language);
  const draft = ctx.sheet.npcs.find((n) => n.id === id) ?? ctx.sheet.companions.find((c) => c.id === id) ?? ctx.sheet.locations.find((l) => l.id === id);
  return draft?.name ?? id;
}

export function colorFor(id: string): string {
  const h = hashString(id) % 360;
  const s = 0.45, l = 0.55;
  const k = (n: number) => (n + h / 30) % 12;
  const a = s * Math.min(l, 1 - l);
  const f = (n: number) => l - a * Math.max(-1, Math.min(k(n) - 3, Math.min(9 - k(n), 1)));
  const hex = (x: number) => Math.round(x * 255).toString(16).padStart(2, "0");
  return `#${hex(f(0))}${hex(f(8))}${hex(f(4))}`;
}

export function titleCase(s: string): string {
  return s.replace(/_/g, " ").replace(/\b\w/g, (c) => c.toUpperCase());
}

export function countLines(lines: string[]): Map<string, number> {
  const m = new Map<string, number>();
  for (const l of lines) if (l) m.set(l, (m.get(l) ?? 0) + 1);
  return m;
}

/** The first of `line(start)`, `line(start + 1)`, … that the pack uses least (20 tries). */
export function leastUsed20(line: (i: number) => string, start: number, used: ReadonlyMap<string, number>): string {
  let best = line(start);
  let bestN = used.get(best) ?? 0;
  for (let k = 1; k < 20 && bestN > 0; k++) {
    const t = line(start + k);
    const n = used.get(t) ?? 0;
    if (n < bestN) { best = t; bestN = n; }
  }
  return best;
}
