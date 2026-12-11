import type { BeatSheet, ChainInfo, CompanionDraft, NpcDraft } from "../analyzer/types";
import { SRD_CLASSES } from "../core/srd";
import type { ArtManifest, SrdClass } from "../ir/types";
import type { RtCharacter, RtManifest, RuntimePack } from "../runtime/types";
import { RUNTIME_COLLECTIONS } from "../runtime/types";

/**
 * The previous chapter as the runtime sees it. Runtime packs are standalone (inherited
 * characters are compiled in), so one parent pack carries the whole chain.
 */
export interface ChainSource {
  pack: RuntimePack;
  art?: ArtManifest;
}

/** Which parts of the previous chapter to carry; empty lists mean "everything sensible". */
export interface ChainSelection {
  characters?: string[];
  flags?: string[];
  party?: string[];
}

/** Read a runtime pack from a map of paths relative to its folder. */
export function chainSourceFromFiles(files: Record<string, string>): ChainSource {
  const read = (p: string) => (files[p] === undefined ? undefined : (JSON.parse(files[p]!) as Record<string, unknown>));
  const manifest = read("manifest.json") as unknown as RtManifest | undefined;
  if (!manifest) throw new Error("previous chapter: manifest.json not found");
  const pack = { manifest, characters: [], chapters: [], nodes: [], encounters: [], items: [] } as RuntimePack;
  const docs = [manifest as unknown as Record<string, unknown>, ...(manifest.content ?? []).map(read).filter((d): d is Record<string, unknown> => !!d)];
  for (const doc of docs) for (const k of RUNTIME_COLLECTIONS) if (Array.isArray(doc[k])) (pack[k] as unknown[]).push(...(doc[k] as unknown[]));
  for (const doc of docs) if (Array.isArray(doc.shops)) (pack.shops ??= []).push(...(doc.shops as NonNullable<RuntimePack["shops"]>));
  const art = read("art/art_slots.json") as unknown as ArtManifest | undefined;
  return { pack, ...(art ? { art } : {}) };
}

/** POSIX-style join + normalise for paths inside a dropped folder or relative CLI paths. */
export function joinRel(base: string, rel: string): string {
  const out: string[] = [];
  for (const part of `${base}/${rel}`.split("/")) {
    if (!part || part === ".") continue;
    if (part === "..") {
      if (out.length && out[out.length - 1] !== "..") out.pop();
      else out.push("..");
    } else out.push(part);
  }
  return out.join("/");
}

/** Files under `prefix/`, re-keyed relative to it. */
export function subtree(files: Record<string, string>, prefix: string): Record<string, string> {
  const p = prefix ? `${prefix}/` : "";
  return Object.fromEntries(Object.entries(files).filter(([k]) => k.startsWith(p)).map(([k, v]) => [k.slice(p.length), v]));
}

/** Resolve a chain request against the previous pack. Unknown ids become warnings. */
export function resolveChain(src: ChainSource, sel: ChainSelection, source?: string): { info: ChainInfo; warnings: string[] } {
  const warnings: string[] = [];
  const m = src.pack.manifest;
  const byId = new Map(src.pack.characters.map((c) => [c.id, c]));
  const wanted = sel.characters?.length
    ? sel.characters
    : src.pack.characters.filter((c) => c.kind === "pc" || c.kind === "companion").map((c) => c.id);
  const chars: RtCharacter[] = [];
  for (const id of wanted) {
    const c = byId.get(id);
    if (c) chars.push(c);
    else warnings.push(`continues: ${m.id} has no character "${id}"`);
  }
  const startFlags = m.start?.flags ?? {};
  const flagIds = sel.flags?.length ? sel.flags : Object.keys(startFlags);
  for (const id of flagIds) if (!(id in startFlags)) warnings.push(`continues: ${m.id} does not declare flag "${id}" in start.flags; carried with default false`);
  const ids = new Set(chars.map((c) => c.id));
  const party = (sel.party?.length ? sel.party : m.start?.party ?? []).filter((id) => {
    const ok = ids.has(id) && byId.get(id)?.kind === "companion";
    if (!ok && sel.party?.includes(id)) warnings.push(`continues: party member "${id}" is not a carried companion`);
    return ok;
  });
  const art = (src.art?.slots ?? []).filter((s) => ids.has((s as { subject?: string }).subject ?? "")) as unknown as Record<string, unknown>[];
  return {
    info: {
      ...(source ? { source } : {}),
      from_pack: m.id,
      characters: chars.map((c) => c.id),
      flags: flagIds.map((id) => ({ id, default: startFlags[id] ?? false })),
      party,
      inherited: chars.map((c) => ({ ...c }) as unknown as Record<string, unknown>),
      ...(art.length ? { art } : {}),
    },
    warnings,
  };
}

/** Beat-sheet drafts for inherited characters, all marked `existing`. */
export function inheritedDrafts(info: ChainInfo): { pcName?: string; npcs: NpcDraft[]; companions: CompanionDraft[] } {
  const chars = info.inherited as unknown as RtCharacter[];
  const pc = chars.find((c) => c.kind === "pc");
  return {
    ...(pc?.name ? { pcName: pc.name } : {}),
    npcs: chars.filter((c) => c.kind === "npc").map((c) => ({
      id: c.id, name: c.name ?? c.id, ...(c.ancestry ? { ancestry: c.ancestry } : {}), ...(c.age ? { age: c.age } : {}), tags: [], existing: true,
    })),
    companions: chars.filter((c) => c.kind === "companion").map((c) => ({
      id: c.id, name: c.name ?? c.id, ...(c.ancestry ? { ancestry: c.ancestry } : {}),
      ...(SRD_CLASSES.includes(c.class as SrdClass) ? { class: c.class as SrdClass } : {}),
      roles: [], ...(c.age ? { age: c.age } : {}), tags: [], existing: true,
    })),
  };
}

/**
 * Merge a resolved chain into a sheet: inherited characters join as `existing` drafts
 * (an author's own declaration of the same id or name keeps its fields), the PC name
 * defaults to the inherited PC's, and `meta.continues` records everything the compiler needs.
 */
export function applyChain(sheet: BeatSheet, info: ChainInfo): void {
  const { pcName, npcs, companions } = inheritedDrafts(info);
  const find = (d: { id: string; name: string }) =>
    sheet.companions.find((c) => c.id === d.id || c.name === d.name) ?? sheet.npcs.find((n) => n.id === d.id || n.name === d.name);
  for (const d of companions) {
    const own = find(d);
    if (!own) sheet.companions.push(d);
    else if (own.id === d.id) own.existing = true;
    else sheet.warnings.push(`continues: "${own.name}" (${own.id}) shares a name with carried ${d.id}; kept as a new character`);
  }
  for (const d of npcs) {
    const own = find(d);
    if (!own) sheet.npcs.push(d);
    else if (own.id === d.id) own.existing = true;
  }
  if (pcName && !sheet.meta.pc_name) sheet.meta.pc_name = pcName;
  sheet.meta.continues = info;
}
