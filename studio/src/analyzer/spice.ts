import { isMale } from "../core/female-only";
import type { IntimateModuleKind } from "../ir/types";
import { MODULE_KINDS } from "../ir/types";
import type { BeatDraft, CompanionDraft, NpcDraft, NsfwRequest } from "./types";

/** Prefer unused kinds so a chapter does not repeat one pattern. */
export const SPICE_ROTATION: IntimateModuleKind[] = [
  "fondle", "oral", "discreet", "quest_tease", "mark", "clothes", "mid_task", "exhibition", "observed",
];

const TALK_KINDS = new Set(["hook", "recruit", "twist", "side"]);
const SKIP_KINDS = new Set(["intro", "climax", "resolution"]);

export function pickSpiceKinds(
  used: ReadonlySet<string>,
  opts: { observers: number; hasCheck: boolean },
): IntimateModuleKind[] {
  const ok = (k: IntimateModuleKind) => {
    if ((k === "exhibition" || k === "observed") && opts.observers < 1) return false;
    return true;
  };
  const unused = SPICE_ROTATION.filter((k) => ok(k) && !used.has(k));
  const first = unused[0] ?? SPICE_ROTATION.find(ok) ?? "fondle";
  if (
    opts.hasCheck
    && first !== "quest_tease"
    && first !== "mid_task"
    && !used.has("quest_tease")
    && (first === "fondle" || first === "oral" || first === "mark" || first === "clothes")
  ) {
    return [first, "quest_tease"];
  }
  if (first === "exhibition") return opts.observers ? ["exhibition", "observed"] : ["fondle"];
  if (opts.observers && (first === "fondle" || first === "clothes") && !used.has("observed")) return [first, "observed"];
  return [first];
}

/**
 * Attach optional spice to talk/check beats that name a woman and have no adult beat yet.
 * Only fills outlines that still have no @nsfw/@spice, so hand-authored chapters and recorded
 * evals keep their playtime and scene shape. Story-first: empty `carries`, skip never gates plot.
 */
export function fillSpice(
  beats: BeatDraft[],
  companions: Map<string, CompanionDraft>,
  npcs: Map<string, NpcDraft>,
  language: string,
  warnings: string[],
): void {
  const female = (id: string) => {
    const row = companions.get(id) ?? npcs.get(id);
    return !!row && !isMale(row, language);
  };
  const nsfwCount = beats.filter((b) => b.nsfw.length).length;
  const used = new Set(beats.flatMap((b) => b.nsfw.flatMap((n) => n.module?.kinds ?? [])));
  let added = 0;
  const want = nsfwCount === 0 ? 2 : 0;
  for (const beat of beats) {
    if (added >= want) break;
    if (beat.wrap || beat.nsfw.length) continue;
    if (SKIP_KINDS.has(beat.kind)) continue;
    if (beat.fights.length || beat.branches.length) continue;
    if (!TALK_KINDS.has(beat.kind) && !beat.checks.length) continue;
    const partner = [...beat.companion_ids, ...beat.npc_ids].find(female);
    if (!partner) continue;
    const observers = [...beat.npc_ids, ...beat.companion_ids].filter((id) => id !== partner && female(id));
    const kinds = pickSpiceKinds(used, { observers: observers.length, hasCheck: beat.checks.length > 0 });
    for (const k of kinds) used.add(k);
    const nsfw: NsfwRequest = {
      tags: [...kinds],
      with: [partner],
      mechanic: "check",
      intensity: 2,
      framing: beat.path === "evil" ? "dark" : "warm",
      ...(beat.path ? { path: beat.path } : {}),
      module: {
        kinds,
        observers: kinds.some((k) => k === "exhibition" || k === "observed") ? observers : [],
        carries: [],
      },
    };
    beat.nsfw.push(nsfw);
    added++;
  }
  const firsts = beats.flatMap((b) => b.nsfw.map((n) => n.module?.kinds[0]).filter((k): k is IntimateModuleKind => !!k));
  if (firsts.length >= 2 && new Set(firsts).size === 1) {
    warnings.push(`All @spice modules use the same first kind (${firsts[0]}); mix ${MODULE_KINDS.join(", ")}.`);
  }
  const spice = beats.filter((b) => b.nsfw.some((n) => n.module)).length;
  const eligible = beats.filter((b) => !b.wrap && !SKIP_KINDS.has(b.kind) && [...b.companion_ids, ...b.npc_ids].some(female)).length;
  if (nsfwCount === 0 && eligible >= 3 && spice < 2) {
    warnings.push("Optional spice is sparse: attach @spice to more talk beats, or name a female partner so auto-spice can.");
  }
}
