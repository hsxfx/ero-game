import { difficultyOf } from "../core/srd";
import type { InjectedContext, ScoreDimension, Scorer, SlotResult, SlotSpec } from "../generators/contracts";
import { SLOT_TABLE } from "../generators/contracts";
import type { Effect, Text } from "../ir/types";
import { textOf } from "../core/ids";
import { cjkRatio } from "../llm/screen";

/** All player-facing strings in a record, for similarity scoring. */
export function textsOf(value: unknown, out: string[] = []): string[] {
  if (typeof value === "string") {
    if (value.includes(" ") || /[\u4e00-\u9fff]/.test(value)) out.push(value);
  } else if (Array.isArray(value)) value.forEach((v) => textsOf(v, out));
  else if (value && typeof value === "object") {
    for (const [k, v] of Object.entries(value)) if (k !== "provenance" && k !== "id") textsOf(v, out);
  }
  return out;
}

/** Latin words of 3+ letters plus CJK character bigrams, so Chinese text is comparable too. */
export function tokens(s: string): Set<string> {
  const out = new Set<string>();
  for (const w of s.toLowerCase().split(/[^a-z0-9\u4e00-\u9fff]+/)) {
    if (/[\u4e00-\u9fff]/.test(w)) {
      const han = w.replace(/[^\u4e00-\u9fff]/g, "");
      for (let i = 0; i + 1 < han.length; i++) out.add(han.slice(i, i + 2));
    } else if (w.length > 2) out.add(w);
  }
  return out;
}

/** Player-facing strings of a record in one language (locale maps resolved, ids and art prompts skipped). */
export function proseIn(value: unknown, lang: string, out: string[] = []): string[] {
  if (typeof value === "string") {
    if (value.includes(" ") || /[\u4e00-\u9fff]/.test(value)) out.push(value);
  } else if (Array.isArray(value)) value.forEach((v) => proseIn(v, lang, out));
  else if (value && typeof value === "object") {
    const o = value as Record<string, unknown>;
    const vals = Object.values(o);
    if (vals.length && vals.every((v) => typeof v === "string") && Object.keys(o).every((k) => /^[a-z]{2}(-[A-Z]{2})?$/.test(k))) {
      out.push(textOf(o as Text, lang));
      return out;
    }
    for (const [k, v] of Object.entries(o)) if (!["provenance", "id", "prompt_fields", "appearance", "tags", "style"].includes(k)) proseIn(v, lang, out);
  }
  return out;
}

export function jaccard(a: Set<string>, b: Set<string>): number {
  if (a.size === 0 && b.size === 0) return 0;
  let inter = 0;
  for (const t of a) if (b.has(t)) inter++;
  return inter / (a.size + b.size - inter);
}

function effectsIn(value: unknown, out: Effect[] = []): Effect[] {
  if (Array.isArray(value)) value.forEach((v) => effectsIn(v, out));
  else if (value && typeof value === "object") {
    const o = value as Record<string, unknown>;
    if (typeof o.op === "string") out.push(o as unknown as Effect);
    else Object.values(o).forEach((v) => effectsIn(v, out));
  }
  return out;
}

/** Rules legality beyond JSON Schema: 5e sanity and the pack's hard content rules. */
export const rulesLegal: Scorer = {
  id: "rules_legal@1",
  dimension: "rules_legal",
  score(res: SlotResult, ctx: InjectedContext, slot: SlotSpec): number {
    const checks: boolean[] = [];
    const r = res.record as unknown as Record<string, unknown>;
    if ("age" in r) checks.push((r.age as number) >= 18 && r.adult === true && ((r.apparent_age as number | undefined) ?? 18) >= 18);
    switch (slot.kind) {
      case "check": {
        const dc = r.dc as number;
        checks.push(dc >= 8 && dc <= 12 + 2 * ctx.constraints.level);
        break;
      }
      case "encounter": {
        const e = res.record as import("../ir/types").Encounter;
        checks.push(difficultyOf(e.budget.adjusted_xp, e.party.size, e.party.level) === e.difficulty);
        break;
      }
      case "nsfw_beat": {
        const n = res.record as import("../ir/types").NsfwBeat;
        const numeric = (fx: Effect[]) => fx.some((e) => e.op === "stat" || e.op === "modifier");
        checks.push(numeric(n.outcomes.success.effects), numeric(n.outcomes.failure.effects));
        checks.push(n.consent === true);
        if (n.framing === "dark") {
          checks.push(effectsIn(n.outcomes).some((e) => e.op === "stat" && e.stat === ctx.constraints.morality.axis_stat));
        }
        break;
      }
      case "companion": {
        const c = res.record as import("../ir/types").Companion;
        checks.push(c.hp_max >= c.level, c.ac >= 10 && c.ac <= 20);
        break;
      }
      case "branch": {
        const b = res.record as import("../ir/types").Branch;
        const axis = b.on_commit.find((e) => e.op === "stat" && e.stat === ctx.constraints.morality.axis_stat) as { delta: number } | undefined;
        checks.push(b.path !== "heroic" || (axis?.delta ?? 0) > 0, b.path !== "evil" || (axis?.delta ?? 0) < 0);
        break;
      }
    }
    const statIds = new Set(ctx.constraints.stat_defs.map((s) => s.id));
    for (const e of effectsIn(res.record)) if (e.op === "stat") checks.push(statIds.has(e.stat));
    if (checks.length === 0) return 1;
    return checks.filter(Boolean).length / checks.length;
  },
};

/** References resolve to canon or planned ids; scene speakers belong to the beat's cast. */
export const coherence: Scorer = {
  id: "coherence@1",
  dimension: "coherence",
  score(res, ctx, slot) {
    const checks: boolean[] = [];
    const planned = (t: import("../ir/types").TableName, id: string) => ctx.canon.has(t, id) || ctx.canon.planned(t).has(id);
    const r = res.record as unknown as Record<string, unknown>;
    if (typeof r.location_id === "string") checks.push(planned("locations", r.location_id));
    if (slot.kind === "scene") {
      const s = res.record as import("../ir/types").Scene;
      const cast = new Set(["pc", "narrator", ...(ctx.beat?.npc_ids ?? []), ...(ctx.beat?.companion_ids ?? []), ...ctx.sheet.companions.map((c) => c.id)]);
      for (const n of s.nodes) if (n.speaker) checks.push(cast.has(n.speaker));
    }
    if (slot.kind === "nsfw_beat") {
      const n = res.record as import("../ir/types").NsfwBeat;
      const cast = new Set([...(ctx.beat?.npc_ids ?? []), ...(ctx.beat?.companion_ids ?? []), ...(slot as SlotSpec<"nsfw_beat">).request.req.with]);
      for (const p of n.participants) checks.push(cast.has(p));
    }
    if (slot.kind === "npc" || slot.kind === "companion") {
      const text = textsOf(res.record).join(" ").toLowerCase();
      for (const f of ctx.constraints.forbid) checks.push(!text.includes(f.toLowerCase()));
    }
    if (checks.length === 0) return 1;
    return checks.filter(Boolean).length / checks.length;
  },
};

/** Gameplay density: real choices, branches with consequences, encounters near budget. */
export const playability: Scorer = {
  id: "playability@1",
  dimension: "playability",
  kinds: ["scene", "nsfw_beat", "encounter", "check", "branch"],
  score(res, _ctx, slot) {
    switch (slot.kind) {
      case "scene": {
        const s = res.record as import("../ir/types").Scene;
        const hub = s.nodes.find((n) => n.kind === "choice");
        const nChoices = hub?.choices?.length ?? 0;
        const branching = s.nodes.filter((n) => n.kind === "check" || n.kind === "nsfw" || n.kind === "encounter" || n.kind === "moral").length
          + (hub?.choices?.filter((c) => c.check_id || c.effects?.some((e) => e.op === "branch")).length ?? 0);
        return Math.min(1, nChoices / 3) * 0.5 + Math.min(1, branching / 2) * 0.5;
      }
      case "nsfw_beat": {
        const n = res.record as import("../ir/types").NsfwBeat;
        const distinct = JSON.stringify(n.outcomes.success.effects) !== JSON.stringify(n.outcomes.failure.effects);
        return (n.costs?.length ? 0.3 : 0) + (distinct ? 0.4 : 0) + (n.mechanic.type !== "resource" ? 0.3 : 0.15);
      }
      case "encounter": {
        const e = res.record as import("../ir/types").Encounter;
        const ratio = e.budget.adjusted_xp / Math.max(1, e.budget.threshold_xp);
        return Math.max(0, 1 - Math.abs(ratio - 1.2) / 1.2);
      }
      case "check": {
        const c = res.record as import("../ir/types").Check;
        return ((c.success.effects?.length ?? 0) > 0 ? 0.5 : 0) + ((c.failure.effects?.length ?? 0) > 0 ? 0.5 : 0);
      }
      case "branch": {
        const b = res.record as import("../ir/types").Branch;
        return Math.min(1, b.on_commit.length / 3) * 0.7 + (b.companion_reactions?.length ? 0.3 : 0);
      }
      default:
        return 1;
    }
  },
};

/** Penalise text overlap with records already in the same table. */
export const repetition: Scorer = {
  id: "repetition@1",
  dimension: "repetition",
  score(res, ctx, slot) {
    const mine = tokens(textsOf(res.record).join(" "));
    let worst = 0;
    for (const other of ctx.canon.all(SLOT_TABLE[slot.kind])) {
      worst = Math.max(worst, jaccard(mine, tokens(textsOf(other).join(" "))));
    }
    return 1 - worst;
  },
};

/** Reward adult beats that add new tags, mechanics or consent framings to the pack. */
export const nsfwDiversity: Scorer = {
  id: "nsfw_diversity@1",
  dimension: "nsfw_diversity",
  kinds: ["nsfw_beat"],
  score(res, ctx) {
    const n = res.record as import("../ir/types").NsfwBeat;
    const usedTags = new Set(ctx.constraints.nsfw.used_tags);
    const fresh = n.tags.filter((t) => !usedTags.has(t)).length / Math.max(1, n.tags.length);
    const mech = ctx.constraints.nsfw.used_mechanics.includes(n.mechanic.type) ? 0 : 1;
    return fresh * 0.6 + mech * 0.4;
  },
};

/** Chinese packs: share of CJK in the record's player-facing text (1 for other languages). */
export const languageFit: Scorer = {
  id: "language_fit@1",
  dimension: "language",
  kinds: ["scene", "nsfw_beat", "npc", "companion", "check", "branch", "location"],
  score(res, ctx) {
    const lang = ctx.constraints.language;
    if (!lang.startsWith("zh")) return 1;
    const lines = proseIn(res.record, lang).filter((t) => t.length >= 4);
    if (!lines.length) return 1;
    return lines.reduce((a, t) => a + Math.min(1, cjkRatio(t) / 0.8), 0) / lines.length;
  },
};

/** Scenes and adult beats name their own cast and do not drag in canon NPCs from other beats. */
export const contextFit: Scorer = {
  id: "context_fit@1",
  dimension: "context",
  kinds: ["scene", "nsfw_beat"],
  score(res, ctx) {
    const lang = ctx.constraints.language;
    const text = proseIn(res.record, lang).join("\n");
    const nameOf = (id: string) => {
      const r = ctx.canon.get("npcs", id) ?? ctx.canon.get("companions", id);
      return r ? textOf(r.name, lang) : undefined;
    };
    const cast = new Set([...(ctx.beat?.npc_ids ?? []), ...(ctx.beat?.companion_ids ?? [])]);
    const castNames = [...cast].map(nameOf).filter((n): n is string => !!n && n.length > 1);
    const outsiders = ctx.canon.all("npcs").filter((n) => !cast.has(n.id)).map((n) => textOf(n.name, lang)).filter((n) => n.length > 1);
    const coverage = castNames.length ? castNames.filter((n) => text.includes(n)).length / castNames.length : 1;
    const strays = outsiders.filter((n) => text.includes(n)).length;
    return coverage * 0.6 + (strays === 0 ? 0.4 : Math.max(0, 0.4 - 0.2 * strays));
  },
};

/** A candidate whose prose is ≥ this share near-copied from the stub draft scores 0 on novelty. */
export const DRAFT_COPY_LIMIT = 0.5;

/** Writer candidates that hand the stub draft back unchanged lose to ones that actually rewrote it. */
export const novelty: Scorer = {
  id: "novelty@1",
  dimension: "novelty",
  score(res) {
    if (res.draft_copy === undefined) return undefined;
    return Math.max(0, 1 - res.draft_copy / DRAFT_COPY_LIMIT);
  },
};

export const DEFAULT_SCORERS: Scorer[] = [rulesLegal, coherence, playability, repetition, nsfwDiversity, languageFit, contextFit, novelty];

export const DEFAULT_WEIGHTS: Record<ScoreDimension, number> = {
  rules_legal: 3,
  coherence: 2,
  playability: 2,
  repetition: 1,
  nsfw_diversity: 1.5,
  language: 2,
  context: 1.5,
  novelty: 3,
};
