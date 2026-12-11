// Chained chapters: a studio manifest may continue an earlier pack.
//   "continues": { "pack": "<id>", "studio": "<path to that pack's studio dir>",
//                  "characters": ["pc_default", "wren", ...], "flags": ["path", "chapter1_ending", ...] }
// Inherited characters are compiled into the new pack (runtime packs are standalone); inherited flags
// keep the earlier chapter's declaration and default, and are listed in manifest.start.carry so a
// runtime that imports saves knows what to copy across. Chains resolve recursively: a chapter can
// inherit anything its parent inherited, so ch03 can take ch01's cast through ch02.
import { existsSync, readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

export function loadChain(studioDir, manifest) {
  const c = manifest.continues;
  if (!c) return { characters: [], flags: [], art: [], parent: null };
  const parentDir = resolve(studioDir, c.studio);
  const read = (rel) => JSON.parse(readFileSync(join(parentDir, rel), 'utf8'));
  const parent = read('manifest.json');
  if (parent.id !== c.pack) throw new Error(`continues.pack ${c.pack} does not match ${parentDir} (${parent.id})`);
  const grand = loadChain(parentDir, parent);
  const parentChars = [...grand.characters, ...parent.files.characters.map((rel) => ({ rel: join(parentDir, rel), data: read(rel) }))];
  const characters = (c.characters ?? []).map((id) => {
    const hit = parentChars.find((x) => x.data.id === id);
    if (!hit) throw new Error(`continues.characters: ${id} not found in ${c.pack}`);
    return hit;
  });
  const parentFlags = [...(read(parent.files.beats).flags ?? []), ...grand.flags];
  const flags = (c.flags ?? []).map((id) => {
    const hit = parentFlags.find((f) => f.id === id);
    if (!hit) throw new Error(`continues.flags: ${id} not declared in ${c.pack}`);
    return hit;
  });
  const artPath = parent.files.artManifest ? join(parentDir, parent.files.artManifest) : null;
  const art = [
    ...grand.art,
    ...(artPath && existsSync(artPath) ? JSON.parse(readFileSync(artPath, 'utf8')).slots ?? [] : []),
    ...(parent.files.artRequests ? read(parent.files.artRequests).slots ?? [] : []),
  ];
  return { characters, flags, art, parent, parentDir };
}

/** Own characters win over inherited ones with the same id. */
export function mergeCharacters(own, inherited) {
  const ids = new Set(own.map((c) => c.id));
  return [...inherited.filter((c) => !ids.has(c.id)), ...own];
}
