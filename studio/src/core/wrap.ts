import { isZh } from "../i18n/strings";
import type { BeatDraft, BeatSheet } from "../analyzer/types";

/**
 * Generated packs must end on an explicit wrap-up beat so threads do not cut off.
 * Sibling PACA-94 owns the runtime walking/wrap UI; Studio only requires the beat
 * and compiles `chapters[].wrap_node` (the end node of that scene).
 */
export function isMainBeat(b: BeatDraft): boolean {
  return !b.optional && !b.path && !b.requires;
}

/** Mark the last main resolution as wrap when the author did not tag one. */
export function markWrapBeats(beats: BeatDraft[]): void {
  if (beats.some((b) => b.wrap)) return;
  const mains = beats.filter(isMainBeat);
  const lastRes = [...mains].reverse().find((b) => b.kind === "resolution");
  if (lastRes) lastRes.wrap = true;
}

function uniqueId(taken: Set<string>, base: string): string {
  if (!taken.has(base)) return base;
  let i = 2;
  while (taken.has(`${base}_${i}`)) i++;
  return `${base}_${i}`;
}

/**
 * Guarantee a wrap beat on the sheet. Existing wrap/resolution stays; otherwise a
 * resolution beat is appended after the last beat so playtime scaling treats it as last.
 */
export function ensureWrapBeat(sheet: BeatSheet): BeatSheet {
  const copy: BeatSheet = structuredClone(sheet);
  markWrapBeats(copy.beats);
  let wrap = copy.beats.find((b) => b.wrap);
  if (!wrap) {
    const last = [...copy.beats].sort((a, b) => a.order - b.order).at(-1);
    const zh = isZh(copy.meta.language);
    const loc = last?.location_ids[0] ? last.location_ids : copy.locations[0] ? [copy.locations[0].id] : ["loc_wrap"];
    const npcIds = [...new Set(copy.beats.flatMap((b) => b.npc_ids))];
    const companionIds = [...new Set(copy.beats.flatMap((b) => b.companion_ids))];
    wrap = {
      id: uniqueId(new Set(copy.beats.map((b) => b.id)), "b_wrap"),
      order: (last?.order ?? 0) + 1,
      kind: "resolution",
      wrap: true,
      title: zh ? "章末" : "Chapter close",
      summary: zh
        ? "你把这一章在心里过了一遍。有些线头没解开，但这一章到此为止。"
        : "You walk the chapter back in your head. Some threads stay loose, but this chapter ends here.",
      tone: [],
      optional: false,
      location_ids: loc,
      npc_ids: npcIds,
      companion_ids: companionIds,
      checks: [],
      fights: [],
      nsfw: [],
      flags: [],
      notes: zh ? "生成时补上的章末收束；运行时走 wrap_node。" : "Wrap-up beat injected so the chapter does not cut off.",
      branches: [],
      variants: [],
    };
    copy.beats.push(wrap);
  }
  const max = Math.max(...copy.beats.map((b) => b.order));
  if (wrap.order < max) wrap.order = max + 1;
  copy.beats.sort((a, b) => a.order - b.order).forEach((b, i) => { b.order = i; });
  return copy;
}

export function wrapBeatOf(sheet: BeatSheet): BeatDraft | undefined {
  return sheet.beats.find((b) => b.wrap);
}
