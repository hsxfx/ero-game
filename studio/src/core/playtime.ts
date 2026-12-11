import type { BeatDraft, BeatSheet } from "../analyzer/types";
import type { Pack, Skill } from "../ir/types";
import { isZh } from "../i18n/strings";

/**
 * Playtime scale. Minutes per unit of content, for one playthrough by a player who reads
 * everything and explores what the map offers:
 *
 *   scene (intro, hub, outro)        1.5 min, +0.5 when an NPC greets the player
 *   skill check                      2   min (choose, roll, read the consequence)
 *   fight                            5   min, +1 per enemy beyond the second (at most +2)
 *   intimate beat                    4   min (approach, check or choice, aftermath)
 *   branch decision                  1   min
 *   moral roll                       0.5 min
 *
 * Content only one path sees (path-locked) or behind a flag gate counts at half weight: a single
 * playthrough sees about half of it. These numbers are rough and documented in README; they are
 * calibrated on the hand-authored chapters, not measured with players.
 */
export const MINUTES = { scene: 1.5, greet: 0.5, check: 2, fight: 5, extraEnemy: 1, intimate: 4, branch: 1, moral: 0.5 } as const;
/** Smallest chapter Studio is asked to build (locked: about 30 minutes). */
export const MIN_CHAPTER_MINUTES = 30;

const half = (gated: boolean) => (gated ? 0.5 : 1);
const pathGated = (p: string | undefined) => !!p && p !== "neutral";

export function beatMinutes(b: BeatDraft): number {
  // Counts the outline's own enemy counts: the encounter builder only ever raises them, so the pack never comes in below this.
  const fights = b.fights.reduce((n, f) => n + (MINUTES.fight + MINUTES.extraEnemy * Math.min(2, Math.max(0, f.enemies.reduce((k, e) => k + (e.count ?? 1), 0) - 2))) * half(pathGated(f.path) || !!f.requires), 0);
  const inner = MINUTES.scene + (b.npc_ids.length ? MINUTES.greet : 0)
    + b.checks.reduce((n, c) => n + MINUTES.check * half(pathGated(c.path) || !!c.requires), 0)
    + fights
    + b.nsfw.reduce((n, x) => n + MINUTES.intimate * half(pathGated(x.path) || !!x.requires), 0)
    + b.branches.length * MINUTES.branch
    + (b.moral ? MINUTES.moral : 0);
  return inner * half(pathGated(b.path) || !!b.requires);
}

export interface PlaytimeEstimate {
  minutes: number;
  parts: { scenes: number; checks: number; fights: number; intimate: number; branches: number };
}

/** Estimated minutes of an outline (beat sheet) before generation. */
export function estimateSheet(sheet: BeatSheet): PlaytimeEstimate {
  const minutes = Math.round(sheet.beats.reduce((n, b) => n + beatMinutes(b), 0) * 10) / 10;
  return {
    minutes,
    parts: {
      scenes: sheet.beats.length,
      checks: sheet.beats.reduce((n, b) => n + b.checks.length, 0),
      fights: sheet.beats.reduce((n, b) => n + b.fights.length, 0),
      intimate: sheet.beats.reduce((n, b) => n + b.nsfw.length, 0),
      branches: sheet.beats.reduce((n, b) => n + b.branches.length, 0),
    },
  };
}

/** Estimated minutes of a generated pack, from what it actually contains. */
export function estimatePack(pack: Pack): PlaytimeEstimate {
  const t = pack.tables;
  const beatOf = new Map(t.beats.map((b) => [b.id, b]));
  const beatGated = (id: string | undefined) => {
    const b = id ? beatOf.get(id) : undefined;
    return !!b && (pathGated(b.path) || !!(b as { requires?: unknown }).requires);
  };
  let m = 0;
  for (const s of t.scenes) {
    const greet = s.nodes.some((n) => n.id === "greet");
    const moral = s.nodes.some((n) => n.kind === "moral");
    m += (MINUTES.scene + (greet ? MINUTES.greet : 0) + (moral ? MINUTES.moral : 0)) * half(pathGated(s.path) || beatGated(s.beat_id));
  }
  const nsfwChecks = new Set(t.nsfw_beats.flatMap((n) => [n.mechanic.check_id, ...(n.mechanic.approaches ?? []).map((a) => a.check_id), n.alternate?.check_id]).filter(Boolean));
  const story = t.checks.filter((c) => !nsfwChecks.has(c.id));
  for (const c of story) m += MINUTES.check * half(pathGated(c.path) || !!c.requires || beatGated(c.beat_id));
  for (const e of t.encounters) {
    const n = e.enemies.reduce((k, x) => k + x.count, 0);
    m += (MINUTES.fight + MINUTES.extraEnemy * Math.min(2, Math.max(0, n - 2))) * half(pathGated(e.path) || !!e.requires || beatGated(e.beat_id));
  }
  for (const x of t.nsfw_beats) m += MINUTES.intimate * half(pathGated(x.path) || !!x.requires || beatGated(x.beat_id));
  const groups = new Set(t.branches.map((b) => b.group_id));
  m += groups.size * MINUTES.branch;
  return {
    minutes: Math.round(m * 10) / 10,
    parts: { scenes: t.scenes.length, checks: story.length, fights: t.encounters.length, intimate: t.nsfw_beats.length, branches: groups.size },
  };
}

/** `30`, `30m`, `30分钟`, `1.5h`, `1小时`, `1h30m` → minutes. Undefined when it isn't a duration. */
export function parseMinutes(s: string): number | undefined {
  const t = s.trim().toLowerCase().replace(/\s+/g, "");
  if (!t) return undefined;
  const m = /^(?:(\d+(?:\.\d+)?)(?:h|hr|hours?|小时|个小时))?(?:(\d+(?:\.\d+)?)(?:m|min|mins|minutes?|分钟|分)?)?$/.exec(t);
  if (!m || (!m[1] && !m[2])) return undefined;
  const minutes = Number(m[1] ?? 0) * 60 + Number(m[2] ?? 0);
  return minutes > 0 ? Math.round(minutes) : undefined;
}

const SIDE_SKILLS: Skill[] = ["investigation", "persuasion", "stealth", "insight", "perception", "athletics", "deception", "survival", "intimidation", "sleight_of_hand"];

const SIDE_ZH = {
  title: [(n: string, l: string) => `${n}的私事`, (_n: string, l: string) => `${l}夜里的动静`, (n: string) => `替${n}跑一趟`, (n: string) => `${n}的旧账`, (_n: string, l: string) => `${l}的怪事`, (n: string) => `${n}没说出口的请求`],
  hook: ["一批货在半路上不见了", "有人在夜里撬过后门", "一封信送错了人", "一个欠债的人失踪了", "码头上来了个生面孔", "有人在井边留下了奇怪的记号", "一桩旧案又被翻了出来", "有人花大价钱打听你的来历"],
  summary: (n: string, l: string, hook: string) => `${n}在${l}拦住你，压低声音说有件事只能托付给外人：${hook}。答不答应、怎么查、查到之后怎么办，全看你。`,
  summaryNoNpc: (l: string, hook: string) => `${l}里流言四起：${hook}。没人愿意出头，你却闻到了机会——或者麻烦。`,
};
const SIDE_EN = {
  title: [(n: string) => `${n}'s private matter`, (_n: string, l: string) => `Noises in ${l} at night`, (n: string) => `An errand for ${n}`],
  hook: ["a shipment vanished on the road", "someone forced the back door overnight", "a letter went to the wrong hands", "a debtor has disappeared"],
  summary: (n: string, l: string, hook: string) => `${n} stops you in ${l} and asks a stranger's favour: ${hook}. Whether you help, and how, is up to you.`,
  summaryNoNpc: (l: string, hook: string) => `Rumours run through ${l}: ${hook}. Nobody wants to step in.`,
};

export interface ScaleResult {
  sheet: BeatSheet;
  before: number;
  after: number;
  /** What was added, in the pack language. */
  added: string[];
}

/**
 * Expand an outline until its estimate reaches `target` minutes. The author's beats are never removed
 * or reordered. In order, Studio:
 *   1. gives every non-final beat without a check one check (+2 min each);
 *   2. adds optional side quests (支线) set at the outline's own locations with its own NPCs: two checks
 *      each, and every second one ends in a fight with enemies the outline already uses (+5.5 or +10.5 min).
 * Intimate beats are never invented: they need a partner the author chose. Deterministic for a given outline.
 */
export function scaleSheet(input: BeatSheet, target: number): ScaleResult {
  const sheet: BeatSheet = structuredClone(input);
  const zh = isZh(sheet.meta.language);
  const before = estimateSheet(sheet).minutes;
  const added: string[] = [];
  let now = before;
  sheet.meta.playtime_minutes = target;
  if (now >= target) return { sheet, before, after: now, added };

  const last = sheet.beats.reduce((a, b) => (b.order > a.order ? b : a), sheet.beats[0]!);
  let k = 0;
  for (const b of [...sheet.beats].sort((a, c) => a.order - c.order)) {
    if (now >= target) break;
    if (b === last || b.checks.length) continue;
    b.checks.push({ skill: SIDE_SKILLS[k++ % SIDE_SKILLS.length]!, difficulty: "medium" });
    now += MINUTES.check * half(pathGated(b.path) || !!b.requires);
    added.push(zh ? `节拍「${b.title}」加一次检定` : `check added to "${b.title}"`);
  }

  const S = zh ? SIDE_ZH : SIDE_EN;
  const name = (id: string | undefined) => [...sheet.npcs, ...sheet.companions, ...sheet.locations].find((x) => x.id === id)?.name ?? id ?? "";
  const hints = [...new Set(sheet.beats.flatMap((b) => b.fights.flatMap((f) => f.enemies.map((e) => e.hint))))];
  const enemy = hints.find((h) => !/captain|leader|boss|头目|首领/i.test(h)) ?? (zh ? "拦路匪徒" : "bandit");
  const mains = [...sheet.beats].filter((b) => b !== last).sort((a, c) => a.order - c.order);
  const sides: { after: BeatDraft; beat: BeatDraft }[] = [];
  for (let i = 0; now < target && i < 40; i++) {
    const after = mains[i % Math.max(1, mains.length)] ?? last;
    const loc = sheet.locations[i % sheet.locations.length]?.id ?? after.location_ids[0]!;
    const npc = sheet.npcs.length ? sheet.npcs[i % sheet.npcs.length]!.id : undefined;
    const hook = S.hook[i % S.hook.length]!;
    const title = S.title[i % S.title.length]!(npc ? name(npc) : name(loc), name(loc));
    const beat: BeatDraft = {
      id: `side_${String(i + 1).padStart(2, "0")}`,
      order: 0,
      kind: "side",
      title,
      summary: npc ? S.summary(name(npc), name(loc), hook) : S.summaryNoNpc(name(loc), hook),
      tone: [],
      optional: true,
      location_ids: [loc],
      npc_ids: npc ? [npc] : [],
      companion_ids: [],
      checks: [
        { skill: SIDE_SKILLS[(k + 2 * i) % SIDE_SKILLS.length]!, difficulty: "medium" },
        { skill: SIDE_SKILLS[(k + 2 * i + 1) % SIDE_SKILLS.length]!, difficulty: i % 3 === 2 ? "hard" : "easy", moral: { weights: { good: 2, grey: 2, evil: 2 } } },
      ],
      fights: i % 2 === 1 ? [{ difficulty: "medium", enemies: [{ hint: enemy, count: 2 }] }] : [],
      nsfw: [],
      flags: [],
      notes: zh ? "由目标时长自动补充的支线" : "side quest added to reach the target playtime",
      branches: [],
      variants: [],
    };
    sides.push({ after, beat });
    now += beatMinutes(beat);
    added.push(zh ? `支线「${title}」` : `side quest "${title}"`);
  }
  // Each side quest sits right after the main beat it hangs off, so it unlocks there.
  const ordered: BeatDraft[] = [];
  for (const b of [...sheet.beats].sort((a, c) => a.order - c.order)) {
    ordered.push(b);
    ordered.push(...sides.filter((s) => s.after === b).map((s) => s.beat));
  }
  ordered.forEach((b, i) => { b.order = i; });
  sheet.beats = ordered;
  return { sheet, before, after: Math.round(now * 10) / 10, added };
}
