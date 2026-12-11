import { strFromU8, unzipSync } from "fflate";
import { analyzeOutline, normalizeSheet } from "../analyzer/outline";
import type { BeatDraft, BeatSheet } from "../analyzer/types";
import { modelToPack, packToFiles, STUDIO_DIR, zipFiles, type ExportResult, type StudioModel } from "../export/pack-files";
import type { ArtManifest, Pack, TableName, Text } from "../ir/types";
import { isEdited, markEdited } from "../core/edits";
import { textOf } from "../core/ids";
import { L } from "../i18n/messages";
import { runPipeline } from "../pipeline/run";
import { MIN_CHAPTER_MINUTES } from "../core/playtime";
import { createLlmGenerators } from "../llm/registry";
import type { LlmClient } from "../llm/types";
import type { PipelineResult } from "../generators/contracts";
import type { RuntimePack } from "../runtime/types";
import { importStudioSources, isStudioSourceTree, studioContinues } from "../import/studio-sources";
import { chainSourceFromFiles, joinRel, subtree, type ChainSource } from "../chain/chain";
import { priorFromRuntime } from "../chain/prior";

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
  /** Previous Studio model: its hand-edited records survive the next generate. */
  keep?: Pick<Pack, "tables">;
  /** The beat sheet changed since the last generate. */
  stale: boolean;
  /** Previous chapter's runtime pack, for outlines whose front matter says `continues:`. */
  chain?: ChainSource;
  /** Target playtime in minutes (0 = no target); generation expands the outline to reach it. */
  playtime: number;
  /** AI writer for prose slots (the app's api/llm route); offline templates when unset. */
  llm?: LlmClient;
}

export function newSession(seed = "1"): Session {
  return { source: "", seed, candidates: 3, stale: true, playtime: MIN_CHAPTER_MINUTES };
}

export function analyze(s: Session, text: string): BeatSheet {
  s.source = text;
  s.sheet = analyzeOutline(text, s.chain ? { chain: s.chain } : {});
  if (s.sheet.meta.playtime_minutes) s.playtime = s.sheet.meta.playtime_minutes;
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
  const sheet = structuredClone(sheetOf(s));
  if (s.playtime > 0) sheet.meta.playtime_minutes = s.playtime;
  else delete sheet.meta.playtime_minutes;
  const prior = s.chain && sheet.meta.continues?.from_pack ? [priorFromRuntime(s.chain.pack)] : [];
  s.result = await runPipeline(sheet, {
    seed: s.seed, candidates: s.candidates, prior, ...(s.keep ? { keep: s.keep } : {}),
    ...(s.llm ? { generators: createLlmGenerators(s.llm), candidatesByKind: { scene: 2, nsfw_beat: 2, art_slot: 1, encounter: 1, creature: 1 } } : {}),
  });
  s.keep = s.result.pack;
  s.exported = packToFiles(s.result.pack, { existingArt: s.existingArt, beatSheet: sheet, trace: s.result.trace, prior });
  s.stale = false;
  return s.exported;
}

/** One editable player-visible text in the generated model. */
export interface TextRow {
  table: TableName;
  id: string;
  /** Path inside the record, e.g. `nodes[2].choices[0].text`. */
  path: string;
  label: string;
  text: string;
  edited: boolean;
}

/** Scene lines, choices and check results of one scene, for the prose editor. */
export function textRows(s: Session, sceneId: string): TextRow[] {
  const pack = s.result?.pack;
  const scene = pack?.tables.scenes.find((x) => x.id === sceneId);
  if (!pack || !scene) return [];
  const lang = pack.manifest.language;
  const rows: TextRow[] = [];
  const sceneEdited = isEdited(scene);
  scene.nodes.forEach((n, i) => {
    if (n.text !== undefined) rows.push({ table: "scenes", id: scene.id, path: `nodes[${i}].text`, label: n.id, text: textOf(n.text, lang), edited: sceneEdited });
    n.choices?.forEach((c, j) => rows.push({ table: "scenes", id: scene.id, path: `nodes[${i}].choices[${j}].text`, label: `${n.id} › ${c.id}`, text: textOf(c.text, lang), edited: sceneEdited }));
  });
  for (const c of pack.tables.checks.filter((x) => scene.nodes.some((n) => n.choices?.some((ch) => ch.check_id === x.id)))) {
    for (const k of ["success", "failure"] as const) {
      if (c[k].text !== undefined) rows.push({ table: "checks", id: c.id, path: `${k}.text`, label: `${c.id} › ${k === "success" ? L("成功", "success") : L("失败", "failure")}`, text: textOf(c[k].text, lang), edited: isEdited(c) });
    }
  }
  return rows;
}

/** Edit one text in the generated model, mark the record hand-edited and recompile the pack (no regeneration). */
export function editText(s: Session, table: TableName, id: string, path: string, value: string): ExportResult {
  if (!s.result || !s.sheet) throw new Error("generate the pack first");
  const row = (s.result.pack.tables[table] as unknown as { id: string; provenance?: import("../ir/types").Provenance }[]).find((r) => r.id === id);
  if (!row) throw new Error(`unknown ${table}.${id}`);
  setPath(row, path, value);
  markEdited(row);
  s.keep = s.result.pack;
  s.exported = packToFiles(s.result.pack, { existingArt: s.existingArt, beatSheet: s.sheet, trace: s.result.trace });
  return s.exported;
}

function setPath(target: object, path: string, value: Text): void {
  const keys = path.replace(/\[(\d+)\]/g, ".$1").split(".");
  let o = target as Record<string, unknown>;
  for (const k of keys.slice(0, -1)) {
    const next = o[k];
    if (!next || typeof next !== "object") throw new Error(`bad path ${path}`);
    o = next as Record<string, unknown>;
  }
  o[keys[keys.length - 1]!] = value;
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
export function importFiles(s: Session, files: Record<string, string>): { kind: "studio_pack" | "studio_sources" | "beat_sheet" | "outline" | "chain_parent"; warnings: string[] } {
  const rel = stripCommonRoot(files);
  if (isRuntimePack(rel)) {
    s.chain = chainSourceFromFiles(rel);
    if (s.source) analyze(s, s.source);
    return { kind: "chain_parent", warnings: [] };
  }
  const art = rel["art/art_slots.json"];
  s.existingArt = art ? (JSON.parse(art) as ArtManifest) : undefined;
  const saved = rel[`${STUDIO_DIR}/beat_sheet.json`];
  const model = rel[`${STUDIO_DIR}/model.json`];
  s.keep = model ? modelToPack(JSON.parse(model) as StudioModel, s.existingArt) : undefined;
  if (saved) {
    setSheet(s, JSON.parse(saved));
    return { kind: "studio_pack", warnings: [] };
  }
  const prefix = studioSourcePrefix(rel);
  if (prefix !== undefined) {
    const sources = subtree(rel, prefix);
    const cont = studioContinues(sources);
    const parentFiles = cont?.runtime_dir ? subtree(rel, joinRel(prefix, cont.runtime_dir)) : {};
    const parent = parentFiles["manifest.json"] ? chainSourceFromFiles(parentFiles) : undefined;
    const { sheet, warnings } = importStudioSources(sources, { parent });
    if (parent) s.chain = parent;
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

/**
 * Folder of the studio/ source tree to import ("" for the root). With several (a whole packs/
 * folder dropped), the latest chapter wins: the one no other tree `continues`.
 */
function studioSourcePrefix(rel: Record<string, string>): string | undefined {
  const roots = Object.keys(rel)
    .filter((p) => p === "beats.json" || p.endsWith("/beats.json"))
    .map((p) => p.slice(0, -"beats.json".length).replace(/\/$/, ""))
    .filter((d) => isStudioSourceTree(subtree(rel, d)));
  const parents = new Set(roots.map((d) => {
    const c = studioContinues(subtree(rel, d));
    return c?.studio ? joinRel(d, c.studio) : "";
  }));
  return roots.find((d) => !parents.has(d)) ?? roots[0];
}

/** A runtime pack folder without Studio sources: loaded as the previous chapter for `continues:`. */
function isRuntimePack(rel: Record<string, string>): boolean {
  if (!rel["manifest.json"] || !rel["characters.json"] || rel[`${STUDIO_DIR}/beat_sheet.json`] || studioSourcePrefix(rel) !== undefined) return false;
  try {
    return !!(JSON.parse(rel["manifest.json"]) as { schema_version?: string }).schema_version;
  } catch {
    return false;
  }
}
