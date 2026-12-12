import { strToU8, zipSync } from "fflate";
import { isZh } from "../i18n/strings";
import { balanceErrors, balanceReport, type BalanceStat } from "./balance";
import { attachStudioContracts } from "../core/studio-contracts";
import { carryoverErrors } from "./carryover";
import { intimateProseQa, intimateQa } from "./intimate-qa";
import { estimatePack, type PlaytimeEstimate } from "../core/playtime";
import { languageGate } from "./language-gate";
import { crossChapterReport, styleReport } from "./style-report";
import type { PriorChapter } from "../chain/prior";
import type { ArtManifest, ArtSlot, Pack } from "../ir/types";
import type { SlotTrace } from "../generators/contracts";
import { tableFile } from "../ir/validate";
import { compileRuntimePack, type CompileOptions } from "../runtime/compile";
import type { RuntimePack } from "../runtime/types";
import { RUNTIME_COLLECTIONS } from "../runtime/types";
import { validateRuntimeFiles, validateRuntimePack, type RuntimeReport } from "../runtime/validate";

/** Per-pack copy of the SRD 5.1 notice; the repository-wide notice is /ATTRIBUTION.md. */
export const SRD_ATTRIBUTION = `# Attribution

This work includes material taken from the System Reference Document 5.1 ("SRD 5.1")
by Wizards of the Coast LLC and available at
https://dnd.wizards.com/resources/systems-reference-document.
The SRD 5.1 is licensed under the Creative Commons Attribution 4.0 International License
available at https://creativecommons.org/licenses/by/4.0/legalcode.

SRD-derived material in this pack: ability checks and DCs, skills, encounter XP
thresholds and multipliers, creature stat blocks adapted from SRD creatures (each
monster lists its source in \`srd\`), and class hit dice / proficiencies.
House rules (charm, stamina, intimate scenes, morality, the moral die) are original to
ero-game and are not SRD content. Setting, characters, names and story are original.
See ATTRIBUTION.md at the repository root for the project-wide notice.
`;

/** Studio working state inside a pack folder. The runtime ignores it (not listed in manifest.content). */
export const STUDIO_DIR = "_studio";

export function canonicalJson(value: unknown): string {
  return `${JSON.stringify(value, null, 2)}\n`;
}

/**
 * Merge Studio-declared art slots into an existing art/art_slots.json owned by the art
 * pipeline. Existing slots are kept verbatim; Studio only appends slots that do not exist yet.
 */
export function mergeArtSlots(existing: ArtManifest | undefined, generated: ArtSlot[]): ArtSlot[] {
  if (!existing) return generated;
  const have = new Set(existing.slots.map((s) => s.id));
  return [...existing.slots, ...generated.filter((g) => !have.has(g.id))];
}

/** Slot types runtime/scripts/pack/art_resolver.gd loads; docs/art-slots.md reserves the rest for later packs. */
export const RUNTIME_ART_TYPES = ["portrait", "bust", "full", "scene_bg", "cg", "ui", "token", "icon"] as const;
export const PENDING_ART_FILE = `${STUDIO_DIR}/art_pending.json`;

const runtimeArt = (s: ArtSlot) => (RUNTIME_ART_TYPES as readonly string[]).includes(s.type);

export interface ExportOptions extends CompileOptions {
  /** Current contents of art/art_slots.json in the destination pack, if any. */
  existingArt?: ArtManifest;
  /** Beat sheet to store next to the Studio model, so the pack can be reopened and edited. */
  beatSheet?: unknown;
  /** Pipeline trace; the writer's prose rewrites and rewrite-exhausted rejections go to `style`. */
  trace?: SlotTrace[];
  /** Earlier chapters to check for cross-chapter repetition (style warnings). */
  prior?: readonly PriorChapter[];
}

/** Style-report lines for writer rewrites: fixed on the chosen candidate, or still failing after the last round. */
export function writerRewriteReport(trace: SlotTrace[]): string[] {
  const out: string[] = [];
  for (const s of trace) {
    for (const c of [...s.candidates, ...(s.rejected ?? [])]) {
      const chosen = !s.fallback && c.index === s.chosen;
      if (chosen) for (const r of c.rewrites ?? []) out.push(`writer: ${s.key}#c${c.index} 自动改写已修正 — ${r}`);
      const left = c.errors.find((e) => /rejected after \d+ rewrite/.test(e));
      if (left) out.push(`writer: ${s.key}#c${c.index} 改写后仍未通过，未采用 — ${left.replace(/^generator threw: /, "")}`);
    }
  }
  return out;
}

export interface ExportResult {
  /** Relative path → file text, ready to write under packs/<pack_id>/ or zip. */
  files: Record<string, string>;
  runtime: RuntimePack;
  /** Constructs the runtime cannot express exactly, and what was emitted instead. */
  notes: string[];
  /** packs/schema/ validation plus the pack_validator.gd port. */
  report: RuntimeReport;
  /** Locked writing-rule warnings (export/style-report.ts); they never block the export. */
  style: string[];
  /** Simulated win rates per encounter (export/balance.ts); a fight outside its band fails the report. */
  balance: BalanceStat[];
  /** Estimated minutes of play (core/playtime.ts), and the requested floor when the outline set one. */
  playtime: PlaytimeEstimate & { target?: number };
}

/**
 * Serialize a Studio pack as a runtime content pack:
 *   manifest.json, characters.json, chapters.json, nodes.json, encounters.json, items.json,
 *   art/art_slots.json, ATTRIBUTION.md, and _studio/ (Studio model + beat sheet).
 */
export function packToFiles(pack: Pack, opts: ExportOptions = {}): ExportResult {
  const { pack: runtime, notes } = compileRuntimePack(pack, opts);
  const style = opts.existingArt?.style ?? pack.art_style;
  // Carried characters keep the previous chapter's slots (same prompts, same files).
  const carriedArt = (pack.manifest.continues?.art ?? []) as unknown as ArtSlot[];
  const ready = [...carriedArt, ...pack.tables.art_slots.filter((s) => runtimeArt(s) && !carriedArt.some((c) => c.id === s.id))];
  const pending = pack.tables.art_slots.filter((s) => !runtimeArt(s));
  if (pending.length) notes.push(`${pending.length} art slot(s) of reserved types (${[...new Set(pending.map((s) => s.type))].join(", ")}) kept in ${PENDING_ART_FILE} until the runtime loads them`);
  const art: ArtManifest = opts.existingArt
    ? { ...opts.existingArt, slots: mergeArtSlots(opts.existingArt, ready) }
    : { schema: "ero-game.art_slots/1", pack_id: pack.manifest.pack_id, ...(style ? { style } : {}), slots: ready };
  const docs: Record<string, unknown> = { "manifest.json": runtime.manifest };
  for (const c of RUNTIME_COLLECTIONS) docs[`${c}.json`] = { [c]: runtime[c], ...(c === "items" && runtime.shops?.length ? { shops: runtime.shops } : {}) };
  docs["art/art_slots.json"] = art;

  const files: Record<string, string> = {};
  for (const [path, value] of Object.entries(docs)) files[path] = canonicalJson(value);
  files["ATTRIBUTION.md"] = SRD_ATTRIBUTION;
  files[`${STUDIO_DIR}/model.json`] = canonicalJson(studioModel(pack));
  const contracts = attachStudioContracts(pack);
  files[`${STUDIO_DIR}/arcs.json`] = canonicalJson(contracts.arcs);
  files[`${STUDIO_DIR}/storybook.json`] = canonicalJson(contracts.storybook);
  if (opts.beatSheet) files[`${STUDIO_DIR}/beat_sheet.json`] = canonicalJson(opts.beatSheet);
  if (pending.length) files[PENDING_ART_FILE] = canonicalJson({ slots: pending });

  const schemaErrors = validateRuntimeFiles(docs);
  const semantic = validateRuntimePack(runtime, art);
  const foreign = languageGate(runtime);
  // Shipped packs are zh-CN; other languages are dev fixtures, where the QA findings only warn.
  const qa = intimateQa(pack, art.slots);
  const qaBlocks = isZh(pack.manifest.language);
  const carry = carryoverErrors(pack);
  const balance = balanceReport(pack, runtime);
  const unbalanced = balanceErrors(balance);
  const estimate = estimatePack(pack);
  const target = pack.manifest.playtime?.target_minutes;
  const short = target && estimate.minutes < target
    ? [`playtime: 预计约 ${estimate.minutes} 分钟，低于目标 ${target} 分钟（检定 ${estimate.parts.checks}、战斗 ${estimate.parts.fights}、亲密 ${estimate.parts.intimate}、场景 ${estimate.parts.scenes}）`]
    : [];
  const report: RuntimeReport = {
    ok: schemaErrors.length === 0 && semantic.ok && foreign.length === 0 && (!qaBlocks || qa.length === 0) && unbalanced.length === 0 && short.length === 0 && carry.length === 0,
    errors: [...schemaErrors.map((e) => `schema: ${e}`), ...semantic.errors, ...foreign, ...(qaBlocks ? qa : []), ...unbalanced, ...short, ...carry],
    warnings: [...semantic.warnings, ...(qaBlocks ? [] : qa)],
  };
  return { files, runtime, notes, report, style: [...styleReport(pack), ...crossChapterReport(runtime, opts.prior ?? []), ...intimateProseQa(pack, art.slots).warnings, ...writerRewriteReport(opts.trace ?? [])], balance, playtime: { ...estimate, ...(target ? { target } : {}) } };
}

export interface StudioModel {
  format: "ero-studio.model/1";
  manifest: Pack["manifest"];
  branch_groups: Pack["branch_groups"];
  art_style?: string;
  tables: Partial<Record<keyof Pack["tables"], unknown[]>>;
}

/** The whole Studio model in one file, used to reopen a pack in Studio. Art slots live in art/. */
export function studioModel(pack: Pack): StudioModel {
  const names = (Object.keys(pack.tables) as (keyof Pack["tables"])[]).filter((t) => t !== "art_slots").sort();
  return {
    format: "ero-studio.model/1",
    manifest: pack.manifest,
    branch_groups: pack.branch_groups,
    ...(pack.art_style ? { art_style: pack.art_style } : {}),
    tables: Object.fromEntries(names.map((t) => [t, (tableFile(pack, t) as { items: unknown[] }).items])),
  };
}

export function modelToPack(model: StudioModel, art?: ArtManifest, pendingArt: ArtSlot[] = []): Pack {
  const have = new Set((art?.slots ?? []).map((s) => s.id));
  const slots = [...(art?.slots ?? []), ...pendingArt.filter((s) => !have.has(s.id))];
  const tables = { ...model.tables, art_slots: slots } as unknown as Pack["tables"];
  return { manifest: model.manifest, tables, branch_groups: model.branch_groups, art_style: art?.style ?? model.art_style };
}

export function zipFiles(files: Record<string, string>, root: string): Uint8Array {
  const entries: Record<string, Uint8Array> = {};
  for (const [p, text] of Object.entries(files).sort(([a], [b]) => a.localeCompare(b))) entries[`${root}/${p}`] = strToU8(text);
  // Fixed mtime keeps zips byte-identical across runs.
  return zipSync(entries, { level: 6, mtime: new Date("2026-01-01T00:00:00Z") });
}
