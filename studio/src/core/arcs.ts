import { textOf } from "./ids";
import { ids } from "../pipeline/plan";
import type { BeatDraft, BeatSheet } from "../analyzer/types";
import type { Beat, BeatKind, Pack, Text } from "../ir/types";

/**
 * Character-arc board for generated packs. Sibling PACA-95 owns the studio UI that
 * draws this file (`_studio/arcs.json`); Studio only derives it and injects it into
 * writer prompts so generation is arranged on arcs, with crossings visible.
 */
export const ARCS_SCHEMA = "ero-studio.arcs/1";

export type ArcKind = "companion" | "npc" | "romance";

export interface ArcBeat {
  beat_id: string;
  order: number;
  kind: BeatKind;
  title: string;
  role: "lead" | "cast";
}

export interface CharacterArc {
  id: string;
  subject: string;
  name: string;
  kind: ArcKind;
  beat_ids: string[];
  beats: ArcBeat[];
}

export interface ArcCrossing {
  beat_id: string;
  title: string;
  subjects: string[];
}

export interface ArcOverlap {
  a: string;
  b: string;
  beat_ids: string[];
  share: number;
}

export interface ArcBoard {
  schema: typeof ARCS_SCHEMA;
  pack_id: string;
  arcs: CharacterArc[];
  crossings: ArcCrossing[];
  overlaps: ArcOverlap[];
}

export interface NamedBeat {
  id: string;
  order: number;
  kind: BeatKind;
  title: string;
  npc_ids: string[];
  companion_ids: string[];
  nsfw?: boolean;
  wrap?: boolean;
}

function namedFromDraft(b: BeatDraft): NamedBeat {
  return {
    id: b.id, order: b.order, kind: b.kind, title: b.title,
    npc_ids: b.npc_ids, companion_ids: b.companion_ids,
    nsfw: b.nsfw.length > 0, wrap: b.wrap,
  };
}

function namedFromIr(b: Beat, lang: string): NamedBeat {
  return {
    id: b.id, order: b.order, kind: b.kind, title: textOf(b.title as Text, lang),
    npc_ids: b.npc_ids ?? [], companion_ids: b.companion_ids ?? [],
    nsfw: (b.nsfw_beat_ids?.length ?? 0) > 0, wrap: b.wrap,
  };
}

function unique(ids: string[]): string[] {
  return [...new Set(ids.filter(Boolean))];
}

function buildBoard(packId: string, beats: NamedBeat[], cast: { id: string; name: string; kind: "npc" | "companion" }[]): ArcBoard {
  const byId = new Map(cast.map((c) => [c.id, c]));
  const appearing = unique(beats.flatMap((b) => [...b.npc_ids, ...b.companion_ids])).filter((id) => byId.has(id));
  const arcs: CharacterArc[] = appearing.map((id) => {
    const who = byId.get(id)!;
    const hits = [...beats].filter((b) => b.npc_ids.includes(id) || b.companion_ids.includes(id)).sort((a, b) => a.order - b.order);
    const romance = hits.some((b) => b.nsfw);
    return {
      id: `arc_${id}`,
      subject: id,
      name: who.name,
      kind: romance ? "romance" : who.kind,
      beat_ids: hits.map((b) => b.id),
      beats: hits.map((b) => ({
        beat_id: b.id, order: b.order, kind: b.kind, title: b.title,
        role: (b.npc_ids[0] === id || b.companion_ids[0] === id) ? "lead" : "cast",
      })),
    };
  });
  const crossings: ArcCrossing[] = beats
    .map((b) => ({ beat_id: b.id, title: b.title, subjects: unique([...b.npc_ids, ...b.companion_ids]).filter((id) => byId.has(id)) }))
    .filter((c) => c.subjects.length >= 2);
  const overlaps: ArcOverlap[] = [];
  for (let i = 0; i < arcs.length; i++) {
    for (let j = i + 1; j < arcs.length; j++) {
      const a = arcs[i]!;
      const b = arcs[j]!;
      const setB = new Set(b.beat_ids);
      const shared = a.beat_ids.filter((id) => setB.has(id));
      if (shared.length) overlaps.push({ a: a.subject, b: b.subject, beat_ids: shared, share: shared.length });
    }
  }
  return { schema: ARCS_SCHEMA, pack_id: packId, arcs, crossings, overlaps };
}

/** Board from the beat sheet (writer prompts, wrap injection). */
export function buildArcBoard(sheet: BeatSheet): ArcBoard {
  const cast = [
    ...sheet.npcs.map((n) => ({ id: n.id, name: n.name, kind: "npc" as const })),
    ...sheet.companions.map((c) => ({ id: c.id, name: c.name, kind: "companion" as const })),
  ];
  return buildBoard(sheet.meta.pack_id, sheet.beats.map(namedFromDraft), cast);
}

/** Board from a generated pack (sidecar + eval). */
export function arcBoardFromPack(pack: Pack): ArcBoard {
  const lang = pack.manifest.language;
  const name = (row: { id: string; name: Text }) => textOf(row.name, lang);
  const cast = [
    ...pack.tables.npcs.map((n) => ({ id: n.id, name: name(n), kind: "npc" as const })),
    ...pack.tables.companions.map((c) => ({ id: c.id, name: name(c), kind: "companion" as const })),
  ];
  return buildBoard(pack.manifest.pack_id, pack.tables.beats.map((b) => namedFromIr(b, lang)), cast);
}

/** Prompt block: this slot sits on named arcs; crossings are shared beats. */
export function arcPromptBlock(sheet: BeatSheet, beatId?: string): string {
  const board = buildArcBoard(sheet);
  if (!board.arcs.length) return "";
  const lines = [
    "CHARACTER ARCS (arrange this slot on its arc; a beat with two named characters is a crossing the board will show):",
    ...board.arcs.map((a) => `- ${a.name} (${a.subject}, ${a.kind}): ${a.beats.map((b) => `[${b.kind}] ${b.title}`).join(" → ")}`),
  ];
  const here = beatId ? board.crossings.find((c) => c.beat_id === beatId) : undefined;
  if (here) {
    const names = here.subjects.map((id) => board.arcs.find((a) => a.subject === id)?.name ?? id);
    lines.push(`THIS BEAT CROSSING: ${names.join(" × ")} (${here.title})`);
  }
  const wrap = sheet.beats.find((b) => b.wrap);
  if (wrap) lines.push(`CHAPTER WRAP beat "${wrap.title}" (${ids.doneFlag(wrap.id)}) recaps every arc from the protagonist's POV before the chapter ends.`);
  return lines.join("\n");
}
