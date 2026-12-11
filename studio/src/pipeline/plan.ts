import type { BeatDraft, BeatSheet } from "../analyzer/types";
import { slugify } from "../core/ids";
import type { SlotKind, SlotSpec } from "../generators/contracts";
import { SLOT_ORDER } from "../generators/contracts";
import { CREATURE_TEMPLATES } from "../generators/stub/pools";
import type { ArtKind, ArtSubjectTable, BranchGroup, Path, TableName } from "../ir/types";

/** Deterministic id conventions shared by planner, generators and docs. */
export const ids = {
  scene: (beatId: string) => `sc_${beatId}`,
  check: (beatId: string, i: number) => `chk_${beatId}_${i}`,
  encounter: (beatId: string, i: number) => `enc_${beatId}_${i}`,
  nsfw: (beatId: string, i: number) => `nsfw_${beatId}_${i}`,
  nsfwCheck: (nsfwId: string) => `chk_${nsfwId}`,
  creature: (hint: string) => `cr_${creatureKey(hint)}`,
  /** Art slot ids follow docs/art-slots.md: portraits carry the default expression variant. */
  art: (subjectId: string, kind: ArtKind) => `${subjectId}.${kind}`,
  pc: "pc_default",
  relPc: (charId: string) => `rel_pc_${charId}`,
  doneFlag: (beatId: string) => `${beatId}_done`,
  metFlag: (charId: string) => `met_${charId}`,
  recruitedFlag: (compId: string) => `recruited_${compId}`,
  branchGroup: (beatId: string, i: number) => `bg_${beatId}_${i}`,
  branch: (beatId: string, i: number, path: string, j: number) => `br_${beatId}_${i}_${path}${j > 0 ? `_${j}` : ""}`,
  reputation: (factionId: string) => `rep_${factionId}`,
};

export function creatureKey(hint: string): string {
  const t = CREATURE_TEMPLATES.find((c) => c.match.test(hint));
  return t ? t.key : slugify(hint, "creature").slice(0, 40);
}

/** Which art kinds each subject table gets. */
export const ART_KINDS: Record<ArtSubjectTable, ArtKind[]> = {
  pc: ["portrait", "bust", "full"],
  npcs: ["portrait", "bust"],
  companions: ["portrait", "bust", "full"],
  locations: ["scene_bg"],
  nsfw_beats: ["cg"],
  bestiary: ["icon"],
};

export interface Plan {
  slots: SlotSpec[];
  /** Ids each table will contain once generation finishes. */
  planned: Record<TableName, Set<string>>;
  /** Per-beat generated id lists, used to write beats.json. */
  beatRefs: Map<string, { check_ids: string[]; encounter_ids: string[]; nsfw_beat_ids: string[]; scene_ids: string[] }>;
  entryScene: string;
  entryLocation: string;
  branchGroups: BranchGroup[];
}

function emptyPlanned(): Record<TableName, Set<string>> {
  return {
    beats: new Set(), locations: new Set(), npcs: new Set(), companions: new Set(), checks: new Set(),
    encounters: new Set(), flags: new Set(), relationships: new Set(), nsfw_beats: new Set(),
    art_slots: new Set(), scenes: new Set(), bestiary: new Set(), branches: new Set(),
  };
}

/**
 * Expand a beat sheet into generation slots. Pure function of the sheet: the same
 * sheet always yields the same slot keys, which is what makes seeded runs stable.
 */
export function planSlots(sheet: BeatSheet): Plan {
  const planned = emptyPlanned();
  const slots: SlotSpec[] = [];
  const beats = [...sheet.beats].sort((a, b) => a.order - b.order);
  const push = <K extends SlotKind>(s: Omit<SlotSpec<K>, "key">) => slots.push({ ...s, key: `${s.kind}:${s.id}` } as SlotSpec);

  for (const b of beats) planned.beats.add(b.id);

  // Locations, with neighbours = locations of adjacent beats and parent/child links.
  const neighbours = new Map<string, Set<string>>();
  const link = (a?: string, b?: string) => {
    if (!a || !b || a === b) return;
    (neighbours.get(a) ?? neighbours.set(a, new Set()).get(a)!).add(b);
    (neighbours.get(b) ?? neighbours.set(b, new Set()).get(b)!).add(a);
  };
  beats.forEach((b, i) => {
    for (let j = 1; j < b.location_ids.length; j++) link(b.location_ids[0], b.location_ids[j]);
    link(beats[i - 1]?.location_ids[0], b.location_ids[0]);
  });
  for (const l of sheet.locations) link(l.parent_id, l.id);
  for (const l of sheet.locations) {
    planned.locations.add(l.id);
    push<"location">({ kind: "location", id: l.id, request: { draft: l, neighbours: [...(neighbours.get(l.id) ?? [])].sort() } });
  }

  const nsfwTagsFor = (charId: string): string[] => {
    const tags = new Set<string>();
    for (const b of beats) for (const n of b.nsfw) {
      const cast = n.with.length ? n.with : [...b.npc_ids, ...b.companion_ids].slice(0, 1);
      if (cast.includes(charId)) n.tags.forEach((t) => tags.add(t));
    }
    return [...tags].sort();
  };
  const beatsWith = (charId: string) => beats.filter((b) => b.npc_ids.includes(charId) || b.companion_ids.includes(charId)).map((b) => b.id);

  for (const n of sheet.npcs) {
    planned.npcs.add(n.id);
    const tags = nsfwTagsFor(n.id);
    const appearances = beatsWith(n.id);
    if (tags.length > 0 || appearances.length >= 2) planned.relationships.add(ids.relPc(n.id));
    push<"npc">({ kind: "npc", id: n.id, request: { draft: n, beat_ids: appearances, nsfw_tags: tags } });
  }
  for (const c of sheet.companions) {
    planned.companions.add(c.id);
    planned.relationships.add(ids.relPc(c.id));
    const appearances = beatsWith(c.id);
    const recruitBeat = (c.existing ? undefined : beats.find((b) => b.kind === "recruit" && b.companion_ids.includes(c.id)))
      ?? beats.find((b) => b.companion_ids.includes(c.id))
      ?? beats[0];
    push<"companion">({
      kind: "companion", id: c.id,
      request: { draft: c, recruit_beat_id: recruitBeat?.id ?? "", beat_ids: appearances, nsfw_tags: nsfwTagsFor(c.id) },
    });
  }

  // Exclusive moral decisions. Group ids/flags and branch ids are fixed here.
  const branchGroups: BranchGroup[] = [];
  const groupsByBeat = new Map<string, string[]>();
  /** Branches seen so far in beat order, for gating later content by path. */
  const branchTimeline: { beatOrder: number; id: string; path: Path }[] = [];
  for (const b of beats) {
    b.branches.forEach((br, i) => {
      const gid = ids.branchGroup(b.id, i);
      branchGroups.push({ id: gid, beat_id: b.id, title: br.title, flag: gid, exclusive: true });
      (groupsByBeat.get(b.id) ?? groupsByBeat.set(b.id, []).get(b.id)!).push(gid);
      planned.flags.add(gid);
      const seen = new Map<string, number>();
      const branchIds = br.options.map((o) => {
        const j = seen.get(o.path) ?? 0;
        seen.set(o.path, j + 1);
        return ids.branch(b.id, i, o.path, j);
      });
      br.options.forEach((option, k) => {
        const id = branchIds[k]!;
        planned.branches.add(id);
        branchTimeline.push({ beatOrder: b.order, id, path: option.path });
        push<"branch">({
          kind: "branch", id, beat_id: b.id,
          request: { group_id: gid, group_title: br.title, option, sibling_ids: branchIds.filter((x) => x !== id) },
        });
      });
    });
  }
  const latestBranch = (order: number, path: Path | undefined): string | undefined =>
    path && path !== "neutral" ? [...branchTimeline].reverse().find((x) => x.beatOrder <= order && x.path === path)?.id : undefined;

  // Creatures, deduplicated by template key.
  const creatureHints = new Map<string, string>();
  for (const b of beats) for (const f of b.fights) {
    const hints = f.enemies.length ? f.enemies.map((e) => e.hint) : ["bandit"];
    for (const h of hints) {
      const id = ids.creature(h);
      if (!creatureHints.has(id)) creatureHints.set(id, h);
    }
  }
  for (const [id, hint] of creatureHints) {
    planned.bestiary.add(id);
    push<"creature">({ kind: "creature", id, request: { hint } });
  }

  const beatRefs: Plan["beatRefs"] = new Map();
  for (const b of beats) {
    const refs = { check_ids: [] as string[], encounter_ids: [] as string[], nsfw_beat_ids: [] as string[], scene_ids: [ids.scene(b.id)] };
    beatRefs.set(b.id, refs);
    planned.scenes.add(ids.scene(b.id));
    b.checks.forEach((req, i) => {
      const id = ids.check(b.id, i);
      refs.check_ids.push(id);
      planned.checks.add(id);
      push<"check">({ kind: "check", id, beat_id: b.id, request: { req, index: i } });
    });
    b.fights.forEach((req, i) => {
      const id = ids.encounter(b.id, i);
      refs.encounter_ids.push(id);
      planned.encounters.add(id);
      const creature_ids = (req.enemies.length ? req.enemies.map((e) => e.hint) : ["bandit"]).map((h) => ids.creature(h));
      push<"encounter">({ kind: "encounter", id, beat_id: b.id, request: { req, index: i, scene_id: ids.scene(b.id), creature_ids } });
    });
    b.nsfw.forEach((raw, i) => {
      const req = raw.path || !b.path ? raw : { ...raw, path: b.path };
      const id = ids.nsfw(b.id, i);
      refs.nsfw_beat_ids.push(id);
      planned.nsfw_beats.add(id);
      planned.checks.add(ids.nsfwCheck(id));
      const gate = latestBranch(b.order, req.path);
      push<"nsfw_beat">({
        kind: "nsfw_beat", id, beat_id: b.id,
        request: { req, index: i, scene_id: ids.scene(b.id), check_id: ids.nsfwCheck(id), ...(gate ? { gate_branch_id: gate } : {}) },
      });
    });
  }

  // Scenes: main beats chain into the next main beat; side beats unlock after the preceding main beat.
  // Path-locked beats leave the main chain; they unlock by trigger once the path is taken.
  // Flag-gated beats leave it too: a gate nobody meets must not block the chapter.
  const main = beats.filter((b) => !b.optional && (!b.path || b.path === "neutral") && !b.requires);
  for (const b of beats) {
    const refs = beatRefs.get(b.id)!;
    const mainIdx = main.indexOf(b);
    const prevMain = [...main].reverse().find((m) => m.order < b.order);
    planned.flags.add(ids.doneFlag(b.id));
    push<"scene">({
      kind: "scene", id: ids.scene(b.id), beat_id: b.id,
      request: {
        next_scene_id: mainIdx >= 0 && main[mainIdx + 1] ? ids.scene(main[mainIdx + 1]!.id) : undefined,
        unlock_flag: prevMain ? ids.doneFlag(prevMain.id) : undefined,
        final: mainIdx >= 0 && mainIdx === main.length - 1,
        done_flag: ids.doneFlag(b.id),
        check_ids: refs.check_ids,
        encounter_ids: refs.encounter_ids,
        nsfw_beat_ids: refs.nsfw_beat_ids,
        branch_group_ids: groupsByBeat.get(b.id) ?? [],
        ...(b.path ? { path: b.path } : {}),
        ...(b.requires ? { requires: b.requires } : {}),
        path_branches: Object.fromEntries((["heroic", "evil"] as const).map((p) => [p, latestBranch(b.order, p)]).filter(([, v]) => v)),
        recruit_ids: sheet.companions.filter((c) => !c.existing && slots.some((s) => s.kind === "companion" && s.id === c.id && (s as SlotSpec<"companion">).request.recruit_beat_id === b.id)).map((c) => c.id),
      },
    });
  }

  // Art slots last: they describe already-generated subjects.
  const artFor = (table: ArtSubjectTable, id: string) => {
    for (const kind of ART_KINDS[table]) {
      const aid = ids.art(id, kind);
      planned.art_slots.add(aid);
      push<"art_slot">({ kind: "art_slot", id: aid, request: { subject: id, subject_table: table, kind } });
    }
  };
  artFor("pc", ids.pc);
  sheet.npcs.forEach((n) => artFor("npcs", n.id));
  sheet.companions.forEach((c) => artFor("companions", c.id));
  sheet.locations.forEach((l) => artFor("locations", l.id));
  for (const s of slots.filter((x) => x.kind === "nsfw_beat")) artFor("nsfw_beats", s.id);
  for (const b of beats) {
    for (const r of b.art ?? []) {
      const table: ArtSubjectTable | undefined = r.subject === ids.pc ? "pc"
        : sheet.npcs.some((n) => n.id === r.subject) ? "npcs"
        : sheet.companions.some((c) => c.id === r.subject) ? "companions"
        : sheet.locations.some((l) => l.id === r.subject) ? "locations" : undefined;
      if (!table || !ART_KINDS[table].includes(r.kind)) continue;
      const variant = r.variant && /^[a-z][a-z0-9_]{0,31}$/.test(r.variant) ? r.variant : undefined;
      const aid = `${ids.art(r.subject, r.kind)}${variant ? `.${variant}` : ""}`;
      if (planned.art_slots.has(aid)) continue;
      planned.art_slots.add(aid);
      push<"art_slot">({ kind: "art_slot", id: aid, request: { subject: r.subject, subject_table: table, kind: r.kind, ...(variant ? { variant } : {}), ...(r.note ? { note: r.note } : {}) } });
    }
  }

  slots.sort((a, b) => SLOT_ORDER.indexOf(a.kind) - SLOT_ORDER.indexOf(b.kind));
  const first: BeatDraft | undefined = main[0] ?? beats[0];
  return {
    slots,
    planned,
    beatRefs,
    entryScene: first ? ids.scene(first.id) : "",
    entryLocation: first?.location_ids[0] ?? sheet.locations[0]?.id ?? "",
    branchGroups,
  };
}
