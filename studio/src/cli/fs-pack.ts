import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { modelToPack, PENDING_ART_FILE, STUDIO_DIR, type StudioModel } from "../export/pack-files";
import type { ArtManifest, Pack } from "../ir/types";
import type { RtManifest, RuntimePack } from "../runtime/types";
import { RUNTIME_COLLECTIONS } from "../runtime/types";
import type { ChainSource } from "../chain/chain";
import { priorFromRuntime, type PriorChapter } from "../chain/prior";

const readJson = (p: string) => JSON.parse(readFileSync(p, "utf8")) as Record<string, unknown>;

/** Load a pack folder the way the runtime does: manifest, then every file in manifest.content, merged. */
export function readRuntimeDir(dir: string): { pack: RuntimePack; docs: Record<string, unknown> } {
  const manifest = readJson(join(dir, "manifest.json")) as unknown as RtManifest;
  const docs: Record<string, unknown> = { "manifest.json": manifest };
  const pack = { manifest, characters: [], chapters: [], nodes: [], encounters: [], items: [] } as RuntimePack;
  for (const k of RUNTIME_COLLECTIONS) {
    const inline = (manifest as unknown as Record<string, unknown>)[k];
    if (Array.isArray(inline)) (pack[k] as unknown[]).push(...inline);
  }
  for (const f of manifest.content ?? []) {
    const doc = readJson(join(dir, f));
    docs[f] = doc;
    for (const k of RUNTIME_COLLECTIONS) if (Array.isArray(doc[k])) (pack[k] as unknown[]).push(...(doc[k] as unknown[]));
    if (Array.isArray(doc.shops)) (pack.shops ??= []).push(...(doc.shops as NonNullable<RuntimePack["shops"]>));
  }
  const art = readExistingArt(dir);
  if (art) docs["art/art_slots.json"] = art;
  return { pack, docs };
}

/** The previous chapter's runtime pack for chaining, or undefined when the folder has no manifest. */
export function readChainSource(dir: string): ChainSource | undefined {
  if (!existsSync(join(dir, "manifest.json"))) return undefined;
  const { pack, docs } = readRuntimeDir(dir);
  const art = docs["art/art_slots.json"] as ArtManifest | undefined;
  return { pack, ...(art ? { art } : {}) };
}

/**
 * A pack and every chapter it continues (its runtime `start.carry.from_pack`, looked up next to it),
 * oldest first, as cross-chapter variety input.
 */
export function readPriorChain(dir: string, depth = 0): PriorChapter[] {
  const src = readChainSource(dir);
  if (!src) return [];
  const from = src.pack.manifest.start?.carry?.from_pack;
  const up = from && depth < 8 ? readPriorChain(join(dir, "..", from), depth + 1) : [];
  return [...up, priorFromRuntime(src.pack)];
}

/** Reopen the Studio model saved next to an exported pack, if there is one. */
export function readStudioModel(dir: string): Pack | undefined {
  const p = join(dir, STUDIO_DIR, "model.json");
  if (!existsSync(p)) return undefined;
  const pending = join(dir, PENDING_ART_FILE);
  const pendingArt = existsSync(pending) ? (readJson(pending).slots as ArtManifest["slots"]) : [];
  return modelToPack(JSON.parse(readFileSync(p, "utf8")) as StudioModel, readExistingArt(dir), pendingArt);
}

export function readExistingArt(dir: string): ArtManifest | undefined {
  const p = join(dir, "art", "art_slots.json");
  return existsSync(p) ? (JSON.parse(readFileSync(p, "utf8")) as ArtManifest) : undefined;
}

export function writeFiles(dir: string, files: Record<string, string>): void {
  for (const [rel, text] of Object.entries(files)) {
    const p = join(dir, rel);
    mkdirSync(dirname(p), { recursive: true });
    writeFileSync(p, text);
  }
}

/** Every value of a repeatable `--name <value>` flag. */
export function argAll(name: string): string[] {
  return process.argv.flatMap((a, i) => (a === `--${name}` && process.argv[i + 1] !== undefined ? [process.argv[i + 1]!] : []));
}

export function arg(name: string, fallback?: string): string | undefined {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : fallback;
}
