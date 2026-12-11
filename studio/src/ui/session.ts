import { strFromU8, unzipSync } from "fflate";
import { analyzeOutline, normalizeSheet } from "../analyzer/outline";
import type { BeatDraft, BeatSheet } from "../analyzer/types";
import { packToFiles, STUDIO_DIR, zipFiles, type ExportResult } from "../export/pack-files";
import type { ArtManifest } from "../ir/types";
import { runPipeline } from "../pipeline/run";
import type { PipelineResult } from "../generators/contracts";
import type { RuntimePack } from "../runtime/types";
import { importStudioSources, isStudioSourceTree } from "../import/studio-sources";

/** Browser-side Studio state: everything the UI does goes through here, so it is testable without a DOM. */
export interface Session {
  source: string;
  sheet?: BeatSheet;
  seed: string;
  candidates: number;
  /** art/art_slots.json of an imported pack, kept so regeneration only appends slots. */
  existingArt?: ArtManifest;
  result?: PipelineResult;
  exported?: ExportResult;
  /** The beat sheet changed since the last generate. */
  stale: boolean;
}

export function newSession(seed = "1"): Session {
  return { source: "", seed, candidates: 3, stale: true };
}

export function analyze(s: Session, text: string): BeatSheet {
  s.source = text;
  s.sheet = analyzeOutline(text);
  s.stale = true;
  return s.sheet;
}

export function setSheet(s: Session, sheet: unknown): BeatSheet {
  s.sheet = normalizeSheet(sheet as Partial<BeatSheet>);
  s.stale = true;
  return s.sheet;
}

export function updateBeat(s: Session, id: string, patch: Partial<BeatDraft>): BeatDraft {
  const beat = requireBeat(s, id);
  Object.assign(beat, patch);
  s.stale = true;
  return beat;
}

export function moveBeat(s: Session, id: string, delta: -1 | 1): void {
  const beats = sheetOf(s).beats;
  const i = beats.findIndex((b) => b.id === id);
  const j = i + delta;
  if (i < 0 || j < 0 || j >= beats.length) return;
  [beats[i], beats[j]] = [beats[j]!, beats[i]!];
  beats.forEach((b, k) => (b.order = (k + 1) * 10));
  s.stale = true;
}

export function removeBeat(s: Session, id: string): void {
  const sheet = sheetOf(s);
  sheet.beats = sheet.beats.filter((b) => b.id !== id);
  s.stale = true;
}

export async function generate(s: Session): Promise<ExportResult> {
  const sheet = sheetOf(s);
  s.result = await runPipeline(sheet, { seed: s.seed, candidates: s.candidates });
  s.exported = packToFiles(s.result.pack, { existingArt: s.existingArt, beatSheet: sheet });
  s.stale = false;
  return s.exported;
}

export function exportZip(s: Session): { name: string; bytes: Uint8Array } {
  if (!s.exported) throw new Error("generate the pack first");
  const id = s.exported.runtime.manifest.id;
  return { name: `${id}.zip`, bytes: zipFiles(s.exported.files, id) };
}

/**
 * Reopen work from files the user dropped in. Accepts, in order of preference:
 * a pack exported by Studio (its _studio/beat_sheet.json), a hand-authored `packs/<id>/studio/`
 * source tree (beats.json + scenes/ ...), a beat-sheet JSON, or an outline.
 * Paths are relative; a shared top folder is stripped.
 */
export function importFiles(s: Session, files: Record<string, string>): { kind: "studio_pack" | "studio_sources" | "beat_sheet" | "outline"; warnings: string[] } {
  const rel = stripCommonRoot(files);
  const art = rel["art/art_slots.json"];
  s.existingArt = art ? (JSON.parse(art) as ArtManifest) : undefined;
  const saved = rel[`${STUDIO_DIR}/beat_sheet.json`];
  if (saved) {
    setSheet(s, JSON.parse(saved));
    return { kind: "studio_pack", warnings: [] };
  }
  const sources = isStudioSourceTree(rel) ? rel : isStudioSourceTree(subtree(rel, "studio")) ? subtree(rel, "studio") : undefined;
  if (sources) {
    const { sheet, warnings } = importStudioSources(sources);
    s.sheet = sheet;
    s.stale = true;
    return { kind: "studio_sources", warnings };
  }
  const names = Object.keys(rel);
  if (names.length === 1) {
    const text = rel[names[0]!]!;
    if (text.trim().startsWith("{")) {
      setSheet(s, JSON.parse(text));
      return { kind: "beat_sheet", warnings: [] };
    }
    analyze(s, text);
    return { kind: "outline", warnings: [] };
  }
  throw new Error("Nothing to import: expected an outline, a beat sheet, a Studio pack (_studio/) or a studio/ source tree");
}

export function unzipText(bytes: Uint8Array): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [path, data] of Object.entries(unzipSync(bytes))) {
    if (path.endsWith("/") || !/\.(json|md|txt)$/i.test(path)) continue;
    out[path] = strFromU8(data);
  }
  return out;
}

export interface IntimateRow {
  node: string;
  partners: string[];
  choices: { role?: string; text: string; locked: boolean }[];
  ok: boolean;
}

/** One row per intimate node, for the "full player choice" panel. */
export function intimateRows(p: RuntimePack): IntimateRow[] {
  return p.nodes.filter((n) => n.type === "intimate").map((n) => {
    const choices = (n.choices ?? []).map((c) => ({ role: c.role, text: c.text, locked: !!c.requires?.length }));
    const roles = new Set(choices.map((c) => c.role));
    const refuseOk = (n.choices ?? []).some((c) => c.role === "refuse" && (c.effects?.length ?? 0) > 0);
    return { node: n.id, partners: (n.participants ?? []).slice(1), choices, ok: roles.has("accept") && roles.has("alternate") && refuseOk };
  });
}

function sheetOf(s: Session): BeatSheet {
  if (!s.sheet) throw new Error("analyze an outline first");
  return s.sheet;
}

function requireBeat(s: Session, id: string): BeatDraft {
  const b = sheetOf(s).beats.find((x) => x.id === id);
  if (!b) throw new Error(`unknown beat ${id}`);
  return b;
}

function stripCommonRoot(files: Record<string, string>): Record<string, string> {
  const paths = Object.keys(files).map((p) => p.replace(/\\/g, "/").replace(/^\.\//, ""));
  const first = paths[0]?.split("/")[0] ?? "";
  const shared = first !== "" && paths.every((p) => p.startsWith(`${first}/`));
  const out: Record<string, string> = {};
  Object.values(files).forEach((t, i) => (out[shared ? paths[i]!.slice(first.length + 1) : paths[i]!] = t));
  return out;
}

function subtree(files: Record<string, string>, dir: string): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [p, t] of Object.entries(files)) if (p.startsWith(`${dir}/`)) out[p.slice(dir.length + 1)] = t;
  return out;
}
