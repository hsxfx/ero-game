import { textOf } from "./ids";
import { ids } from "../pipeline/plan";
import { isZh } from "../i18n/strings";
import type { BeatSheet } from "../analyzer/types";
import type { Companion, Condition, Npc, Pack, Text } from "../ir/types";

/**
 * Storybook character intros: protagonist POV, second person (你), changing by story
 * stage. Encoded in `_studio/storybook.json` and compiled onto `characters[].storybook`
 * for the storybook-log-ui sibling. Studio does not draw the log.
 */
export const STORYBOOK_SCHEMA = "ero-studio.storybook/1";

export type StorybookStage = "meet" | "party" | "climax" | "wrap";

export interface StorybookIntro {
  stage: StorybookStage;
  text: string;
  requires?: Condition;
}

export interface StorybookEntry {
  character_id: string;
  name: string;
  kind: "npc" | "companion";
  pov: "pc";
  intros: StorybookIntro[];
}

export interface StorybookBook {
  schema: typeof STORYBOOK_SCHEMA;
  pack_id: string;
  pov: "pc";
  language: string;
  entries: StorybookEntry[];
}

function stageText(lang: string, stage: StorybookStage, name: string, beatTitle: string): string {
  if (isZh(lang)) {
    switch (stage) {
      case "meet":
        return `你第一次看见她——${name}。当时你还不知道这一章会把你们绑在同一条线上。`;
      case "party":
        return `从她入队起，你走路都会下意识听${name}兵器轻响。她跟在你身边，这事已经不必再问。`;
      case "climax":
        return `到了「${beatTitle}」最紧的时候，你回头就能看见${name}。她没有退开。`;
      case "wrap":
        return `这一章收束时，你在心里又看了${name}一眼。有些话没说完，但她还在。`;
    }
  }
  switch (stage) {
    case "meet":
      return `You see her first — ${name}. You do not yet know this chapter will put you on the same line.`;
    case "party":
      return `Once ${name} is at your shoulder you listen for her step without meaning to. She is in the party; that question is closed.`;
    case "climax":
      return `At the tightest point of "${beatTitle}" you look back and ${name} is still there. She does not step off the line.`;
    case "wrap":
      return `When the chapter closes you look at ${name} again in your head. Some words stay unsaid. She is still here.`;
  }
}

function firstBeatId(beats: { id: string; order: number; npc_ids?: string[]; companion_ids?: string[] }[], charId: string): string | undefined {
  return [...beats]
    .filter((b) => (b.npc_ids ?? []).includes(charId) || (b.companion_ids ?? []).includes(charId))
    .sort((a, c) => a.order - c.order)[0]?.id;
}

function introsFor(
  lang: string,
  id: string,
  name: string,
  kind: "npc" | "companion",
  beats: { id: string; order: number; kind: string; title: string; wrap?: boolean; npc_ids?: string[]; companion_ids?: string[] }[],
): StorybookIntro[] {
  const meetBeat = firstBeatId(beats, id);
  const climax = [...beats].filter((b) => b.kind === "climax" && ((b.npc_ids ?? []).includes(id) || (b.companion_ids ?? []).includes(id))).sort((a, c) => a.order - c.order)[0]
    ?? [...beats].filter((b) => b.kind === "climax").sort((a, c) => a.order - c.order)[0];
  const wrap = beats.find((b) => b.wrap);
  const out: StorybookIntro[] = [];
  if (meetBeat) {
    out.push({
      stage: "meet",
      text: stageText(lang, "meet", name, ""),
      requires: { flag: ids.doneFlag(meetBeat), eq: true },
    });
  }
  if (kind === "companion") {
    out.push({
      stage: "party",
      text: stageText(lang, "party", name, ""),
      requires: { flag: ids.recruitedFlag(id), eq: true },
    });
  }
  if (climax) {
    out.push({
      stage: "climax",
      text: stageText(lang, "climax", name, climax.title),
      requires: { flag: ids.doneFlag(climax.id), eq: true },
    });
  }
  if (wrap) {
    out.push({
      stage: "wrap",
      text: stageText(lang, "wrap", name, wrap.title),
      requires: { flag: ids.doneFlag(wrap.id), eq: true },
    });
  }
  return out;
}

/** From the beat sheet (pipeline attach, before IR rows exist). */
export function buildStorybook(sheet: BeatSheet): StorybookBook {
  const lang = sheet.meta.language;
  const beats = sheet.beats.map((b) => ({
    id: b.id, order: b.order, kind: b.kind, title: b.title, wrap: b.wrap,
    npc_ids: b.npc_ids, companion_ids: b.companion_ids,
  }));
  const entries: StorybookEntry[] = [
    ...sheet.npcs.map((n) => ({
      character_id: n.id, name: n.name, kind: "npc" as const, pov: "pc" as const,
      intros: introsFor(lang, n.id, n.name, "npc", beats),
    })),
    ...sheet.companions.map((c) => ({
      character_id: c.id, name: c.name, kind: "companion" as const, pov: "pc" as const,
      intros: introsFor(lang, c.id, c.name, "companion", beats),
    })),
  ].filter((e) => e.intros.length);
  return { schema: STORYBOOK_SCHEMA, pack_id: sheet.meta.pack_id, pov: "pc", language: lang, entries };
}

/** From a generated pack (sidecar rebuild on export). */
export function storybookFromPack(pack: Pack): StorybookBook {
  const lang = pack.manifest.language;
  const beats = pack.tables.beats.map((b) => ({
    id: b.id, order: b.order, kind: b.kind, title: textOf(b.title as Text, lang), wrap: b.wrap,
    npc_ids: b.npc_ids, companion_ids: b.companion_ids,
  }));
  const fromRow = (row: Npc | Companion, kind: "npc" | "companion"): StorybookEntry => ({
    character_id: row.id,
    name: textOf(row.name, lang),
    kind,
    pov: "pc",
    intros: row.storybook?.length
      ? row.storybook.map((s) => ({ stage: s.stage, text: textOf(s.text, lang), ...(s.requires ? { requires: s.requires } : {}) }))
      : introsFor(lang, row.id, textOf(row.name, lang), kind, beats),
  });
  const entries = [
    ...pack.tables.npcs.map((n) => fromRow(n, "npc")),
    ...pack.tables.companions.map((c) => fromRow(c, "companion")),
  ].filter((e) => e.intros.length);
  return { schema: STORYBOOK_SCHEMA, pack_id: pack.manifest.pack_id, pov: "pc", language: lang, entries };
}

/** Write IR storybook onto npc/companion rows so the compiler can emit characters[].storybook. */
export function attachStorybook(pack: Pack, book: StorybookBook): void {
  const byId = new Map(book.entries.map((e) => [e.character_id, e]));
  const apply = (row: Npc | Companion) => {
    const e = byId.get(row.id);
    if (!e?.intros.length) return;
    row.storybook = e.intros.map((i) => ({ stage: i.stage, text: i.text, ...(i.requires ? { requires: i.requires } : {}) }));
  };
  for (const n of pack.tables.npcs) apply(n);
  for (const c of pack.tables.companions) apply(c);
}
