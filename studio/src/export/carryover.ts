import type { Pack } from "../ir/types";

/**
 * Outline → pack contract for chapter chaining. Killer's sequel outline names a parent;
 * the exported pack must actually carry that parent, its characters, and the flags later
 * beats read. Missing parent is an export error, not a warning the author can miss.
 */
export function carryoverErrors(pack: Pack): string[] {
  const out: string[] = [];
  const c = pack.manifest.continues;
  if (!c) return out;
  if (!c.from_pack) {
    out.push(`carryover: outline continues ${c.source ?? "(previous pack)"} but the parent pack was not loaded; characters and flags were not carried`);
    return out;
  }
  if (!c.characters.length) out.push(`carryover: continues ${c.from_pack} but carried no characters`);
  const ids = new Set([...pack.tables.companions, ...pack.tables.npcs].map((r) => r.id));
  // Inherited runtime records sit on the manifest; the compiler copies them into the pack.
  for (const row of c.inherited) {
    const id = typeof row.id === "string" ? row.id : "";
    if (id) ids.add(id);
  }
  for (const id of c.characters) if (!ids.has(id) && !c.inherited.some((r) => r.id === id)) {
    out.push(`carryover: carried character ${id} is missing from the pack`);
  }
  for (const id of c.party) {
    const ok = ids.has(id) || c.inherited.some((r) => r.id === id);
    if (!ok) out.push(`carryover: party member ${id} is not a carried companion`);
  }
  return out;
}
