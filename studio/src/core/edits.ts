import { TABLE_NAMES, type Pack, type Provenance, type TableName } from "../ir/types";

/** Tables rebuilt from the beat sheet on every run; editing them by hand has no lasting effect. */
const DERIVED: ReadonlySet<TableName> = new Set(["beats", "flags", "art_slots"]);

function stable(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(stable).join(",")}]`;
  if (value && typeof value === "object") {
    return `{${Object.keys(value).sort().map((k) => `${JSON.stringify(k)}:${stable((value as Record<string, unknown>)[k])}`).join(",")}}`;
  }
  return JSON.stringify(value) ?? "null";
}

/** FNV-1a (64-bit) over the record's key-sorted JSON, provenance excluded. Runs in the browser too. */
export function contentHash(row: object): string {
  const { provenance: _p, ...rest } = row as { provenance?: unknown };
  let h = 0xcbf29ce484222325n;
  for (const ch of stable(rest)) {
    h ^= BigInt(ch.codePointAt(0)!);
    h = (h * 0x100000001b3n) & 0xffffffffffffffffn;
  }
  return h.toString(16).padStart(16, "0");
}

/** A record is hand-edited when flagged, or when its content no longer matches the hash stamped at generation. */
export function isEdited(row: object): boolean {
  const p = (row as { provenance?: Provenance }).provenance;
  return !!p && (p.edited === true || (p.hash !== undefined && p.hash !== contentHash(row)));
}

/** Hand-edited rows of a previous model, by table and id. */
export function editedRows(pack: Pick<Pack, "tables">): Map<TableName, Map<string, { id: string }>> {
  const out = new Map<TableName, Map<string, { id: string }>>();
  for (const t of TABLE_NAMES) {
    if (DERIVED.has(t)) continue;
    const rows = ((pack.tables as Partial<Pack["tables"]>)[t] ?? []) as unknown as { id: string }[];
    const edited = rows.filter(isEdited);
    if (edited.length) out.set(t, new Map(edited.map((r) => [r.id, r])));
  }
  return out;
}

/** Stamp every generated row with its content hash so later hand edits can be detected. */
export function stampHashes(pack: Pack): void {
  for (const t of TABLE_NAMES) {
    if (DERIVED.has(t)) continue;
    for (const row of pack.tables[t] as unknown as { provenance?: Provenance }[]) {
      row.provenance = { ...(row.provenance ?? {}), hash: contentHash(row) };
    }
  }
}

/** Mark one row hand-edited (used by the UI text editor) and refresh its hash. */
export function markEdited(row: { provenance?: Provenance }): void {
  row.provenance = { ...(row.provenance ?? {}), edited: true };
  row.provenance.hash = contentHash(row);
}
