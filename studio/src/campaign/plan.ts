import { analyzeOutline } from "../analyzer/outline";
import type { BeatDraft, BeatSheet, BranchRequest, CompanionDraft, LocationDraft, NpcDraft } from "../analyzer/types";
import { beatMinutes, MIN_CHAPTER_MINUTES } from "../core/playtime";
import { SHOP_STOCK_BY_ACT } from "../core/items";
import type { Condition } from "../ir/types";
import { ids } from "../pipeline/plan";
import { campaignText } from "./text";

export type Act = 1 | 2 | 3;
export type ThreadKind = "romance" | "rival" | "reward" | "shop" | "pivot";

/** One planted point of a cross-chapter thread. */
export interface ThreadStage {
  /** 0-based chapter index. */
  chapter: number;
  beat: string;
  /** Flag the stage sets (carried to later chapters), if any. */
  flag?: string;
  /** What later chapters read: the gate or variant condition this stage feeds. */
  gate?: Condition;
  note: string;
}

export interface CampaignThread {
  id: string;
  kind: ThreadKind;
  label: string;
  /** Character the thread follows (romance partner, rival, shopkeeper). */
  subject?: string;
  stages: ThreadStage[];
}

export interface ChapterPlan {
  index: number;
  title: string;
  act: Act;
  /** Playtime budget in minutes; the chapter sheet's `playtime_minutes`, so the scaler fills it. */
  budget: number;
  /** Outline estimate before scaling. */
  outline_minutes: number;
  beat_ids: string[];
  sheet: BeatSheet;
}

export interface CampaignPlan {
  schema: "ero-studio.campaign/1";
  campaign_id: string;
  title: string;
  language: string;
  total_minutes: number;
  chapter_min: number;
  chapters: ChapterPlan[];
  threads: CampaignThread[];
  warnings: string[];
}

export interface CampaignOptions {
  /** Total playtime in minutes (default: chapters × chapter minimum). */
  total?: number;
  /** Minimum chapter length in minutes (default 30). */
  chapterMin?: number;
  /** Force a chapter count; otherwise H1 chapter markers, else total ÷ minimum. */
  chapters?: number;
}

/** `# Chapter` lines after the title mark chapter starts; returns the outline without them and the beat index each starts at. */
export function splitChapterMarkers(src: string): { outline: string; starts: { beat: number; title: string }[] } {
  const lines = src.replace(/\r\n?/g, "\n").split("\n");
  const out: string[] = [];
  const starts: { beat: number; title: string }[] = [];
  let title = false;
  let beats = 0;
  for (const line of lines) {
    const h1 = /^#\s+(.+)$/.exec(line);
    if (h1 && !title && beats === 0 && !starts.length) { title = true; out.push(line); continue; }
    if (h1) { starts.push({ beat: beats, title: h1[1]!.trim() }); continue; }
    if (/^#{2,3}\s+/.test(line)) beats++;
    out.push(line);
  }
  return { outline: out.join("\n"), starts: starts.filter((s, i) => i === starts.length - 1 || starts[i + 1]!.beat !== s.beat) };
}

const plain = (b: BeatDraft) => !b.optional && !b.path && !b.requires;
const refs = (b: BeatDraft) => [...b.npc_ids, ...b.companion_ids, ...b.nsfw.flatMap((n) => [...n.with, ...(n.module?.observers ?? [])]), ...(b.shop?.keeper ? [b.shop.keeper] : [])].filter((id) => id !== "pc");
const and = (a: Condition | undefined, b: Condition): Condition => (a ? { all: [a, b] } : b);

/** Contiguous split of `weights` into `n` groups of at least `minSize`, closest to equal sums. */
export function partition(weights: number[], n: number, minSize = 1): number[][] {
  const total = weights.reduce((a, b) => a + b, 0);
  const groups: number[][] = [];
  let i = 0;
  let acc = 0;
  for (let g = 0; g < n; g++) {
    const group: number[] = [];
    const target = (total * (g + 1)) / n;
    const reserve = (n - g - 1) * minSize;
    while (i < weights.length - reserve) {
      const w = weights[i]!;
      if (g < n - 1 && group.length >= minSize && Math.abs(acc + w - target) > Math.abs(acc - target)) break;
      group.push(i++);
      acc += w;
    }
    groups.push(group);
  }
  return groups;
}

/** Budgets of at least `min`, rounded to 5, proportional to `weights`, summing to `total`. */
export function budgets(weights: number[], total: number, min: number): number[] {
  const n = weights.length;
  const out = weights.map(() => min);
  let rest = total - n * min;
  if (rest <= 0) return out;
  const sum = weights.reduce((a, b) => a + b, 0) || n;
  const share = weights.map((w) => (rest * (w || sum / n)) / sum);
  const fives = share.map((s) => Math.floor(s / 5) * 5);
  fives.forEach((f, k) => { out[k]! += f; rest -= f; });
  const order = share.map((s, k) => ({ k, frac: s - fives[k]! })).sort((a, b) => b.frac - a.frac || a.k - b.k);
  for (let j = 0; rest >= 5; j = (j + 1) % n) { out[order[j]!.k]! += 5; rest -= 5; }
  out[n - 1]! += rest;
  return out;
}

export function actOf(k: number, n: number): Act {
  if (k === 0) return 1;
  return k === n - 1 ? 3 : 2;
}

/**
 * Split one long outline into a chained campaign. The analyzer reads the whole outline once (so every
 * chapter knows the full cast), then beats are cut into chapters, each gets a playtime budget, and
 * cross-chapter threads are planted as beat-sheet edits (flags, gates, variants, shops, rewards).
 */
export function planCampaign(src: string, opts: CampaignOptions = {}): CampaignPlan {
  const chapterMin = opts.chapterMin ?? MIN_CHAPTER_MINUTES;
  const { outline, starts } = splitChapterMarkers(src);
  const master = analyzeOutline(outline);
  const lang = master.meta.language;
  const T = campaignText(lang);
  // Pivots below plant the heroic/evil decision the analyzer asks for.
  const warnings = master.warnings.filter((w) => !w.startsWith("No @branch with both heroic and evil"));
  const beats = master.beats;
  // `playtime:` / `时长:` front matter is the campaign total unless the caller passes one.
  const totalIn = opts.total ?? master.meta.playtime_minutes;
  if (beats.length < 2) throw new Error(`campaign: the outline has ${beats.length} beat(s); a campaign needs at least two`);

  // Chapter split: explicit markers win, then a forced count, then total ÷ minimum.
  let groups: number[][];
  const weights = beats.map(beatMinutes);
  if (starts.length && !opts.chapters) {
    const cuts = starts.map((s) => s.beat).filter((b) => b > 0 && b < beats.length);
    const bounds = [0, ...cuts, beats.length];
    groups = bounds.slice(1).map((end, k) => Array.from({ length: end - bounds[k]! }, (_, j) => bounds[k]! + j)).filter((g) => g.length);
  } else {
    const byTime = totalIn ? Math.floor(totalIn / chapterMin) : 1;
    const n = Math.max(1, Math.min(opts.chapters ?? byTime, Math.floor(beats.length / 2) || 1));
    if (opts.chapters && n < opts.chapters) warnings.push(`campaign: ${opts.chapters} chapters asked but the outline has only ${beats.length} beats; using ${n}`);
    groups = partition(weights, n, beats.length >= 2 * n ? 2 : 1);
  }
  const n = groups.length;
  const total = totalIn ?? n * chapterMin;
  if (total < n * chapterMin) warnings.push(`campaign: ${n} chapters × ${chapterMin} min exceed the ${total} min total; each chapter still gets ${chapterMin} min`);
  const outlineMin = groups.map((g) => Math.round(g.reduce((a, i) => a + weights[i]!, 0) * 10) / 10);
  const budget = budgets(outlineMin, Math.max(total, n * chapterMin), chapterMin);
  const markerTitle = (k: number) => (starts.length && !opts.chapters ? starts.find((s) => s.beat === groups[k]![0]) ?? (k === 0 && groups[0]![0] === 0 && starts[0]!.beat === 0 ? starts[0] : undefined) : undefined)?.title;

  const chBeats: BeatDraft[][] = groups.map((g) => g.map((i) => structuredClone(beats[i]!)));
  const threads: CampaignThread[] = [];
  const name = (id: string) => master.npcs.find((c) => c.id === id)?.name ?? master.companions.find((c) => c.id === id)?.name ?? id;
  const climax = (bs: BeatDraft[]) => [...bs].reverse().find((b) => b.kind === "climax" && plain(b)) ?? [...bs].reverse().find(plain) ?? bs[bs.length - 1]!;
  const recall = (b: BeatDraft, prefix: string, requires: Condition) => b.variants.push({ path: "neutral", summary: `${prefix}${b.summary}`, requires });

  // Moral-die pivots: end of act 1 and of the last act-2 chapter; the next chapter opens differently per choice.
  const pivotAt = [...new Set([0, n - 2].filter((k) => k >= 0 && k < n - 1))];
  for (const k of pivotAt) {
    const b = climax(chBeats[k]!);
    let bi = b.branches.findIndex((br) => br.options.some((o) => o.path === "heroic") && br.options.some((o) => o.path === "evil"));
    if (bi < 0) {
      const br: BranchRequest = { title: T.pivotTitle(b.title), options: [{ path: "heroic", title: T.pivotHeroic, alignment: ["good"] }, { path: "evil", title: T.pivotEvil, alignment: ["evil"] }] };
      b.branches.push(br);
      bi = b.branches.length - 1;
    }
    b.moral ??= { die: "d8", weights: { good: 1, grey: 1, evil: 1 } };
    (b.key_points ??= []).push(T.pivotKeyPoint);
    // The first option of a path gets index 0 (pipeline/plan.ts numbers repeats per path).
    const opt = (p: "heroic" | "evil") => ids.branch(b.id, bi, p, 0);
    const next = chBeats[k + 1]![0]!;
    const stages: ThreadStage[] = [{ chapter: k, beat: b.id, flag: ids.branchGroup(b.id, bi), note: b.branches[bi]!.title }];
    for (const p of ["heroic", "evil"] as const) {
      const gate: Condition = { flag: ids.branchGroup(b.id, bi), eq: opt(p) };
      recall(next, T.pivotRecall(p), gate);
      stages.push({ chapter: k + 1, beat: next.id, gate, note: p });
    }
    threads.push({ id: `pivot_${k + 1}`, kind: "pivot", label: b.branches[bi]!.title, stages });
  }

  // Rival: an NPC tagged or named as one, else the NPC seen in the most chapters.
  const appear = new Map<string, number[]>();
  chBeats.forEach((bs, k) => { for (const id of new Set(bs.flatMap(refs))) appear.set(id, [...(appear.get(id) ?? []), k]); });
  const rivalRe = /rival|nemesis|宿敌|对手|仇敌/i;
  const rival = master.npcs.find((c) => rivalRe.test([c.role, c.name, ...c.tags].join(" ")))
    ?? [...master.npcs].sort((a, b) => (appear.get(b.id)?.length ?? 0) - (appear.get(a.id)?.length ?? 0) || a.id.localeCompare(b.id)).find((c) => (appear.get(c.id)?.length ?? 0) >= 2);
  if (rival && n >= 2) {
    const stages: ThreadStage[] = [];
    let prev: string | undefined;
    for (let k = 0; k < n; k++) {
      const b = climax(chBeats[k]!);
      if (!b.npc_ids.includes(rival.id)) b.npc_ids.push(rival.id);
      const flag = `rival_${rival.id}_${k + 1}`;
      b.flags.push(flag);
      (b.key_points ??= []).push(T.rivalKeyPoint(rival.name));
      if (prev) recall(b, k === n - 1 ? T.rivalFinale(rival.name) : T.rivalRecall(rival.name), { flag: prev });
      if (k === n - 1 && !b.fights.length) {
        const hint = chBeats[k]!.flatMap((x) => x.fights.flatMap((f) => f.enemies.map((e) => e.hint)))[0] ?? beats.flatMap((x) => x.fights.flatMap((f) => f.enemies.map((e) => e.hint)))[0] ?? T.rivalEnemy;
        b.fights.push({ difficulty: "hard", enemies: [{ hint, count: 3 }] });
      }
      stages.push({ chapter: k, beat: b.id, flag, ...(prev ? { gate: { flag: prev } as Condition } : {}), note: k === n - 1 ? "finale" : "encounter" });
      prev = flag;
    }
    threads.push({ id: `rival_${rival.id}`, kind: "rival", label: rival.name, subject: rival.id, stages });
  }

  // Romance arcs: partners of intimate beats seen in two or more chapters advance one stage per chapter.
  const partners = [...new Set(beats.flatMap((b) => b.nsfw.flatMap((x) => x.with)))].filter((id) => id !== "pc" && id !== rival?.id && (appear.get(id)?.length ?? 0) >= 2).sort();
  for (const p of partners) {
    const stages: ThreadStage[] = [];
    let prev: string | undefined;
    for (let k = 0; k < n; k++) {
      // Optional beats count: a romance only advances for players who pursue it. Path-locked ones don't.
      const b = chBeats[k]!.find((x) => plain(x) && refs(x).includes(p)) ?? chBeats[k]!.find((x) => !x.path && refs(x).includes(p));
      if (!b) continue;
      const flag = `arc_${p}_${stages.length + 1}`;
      b.flags.push(flag);
      if (prev) {
        recall(b, T.romanceRecall(name(p)), { flag: prev });
        for (const x of chBeats[k]!) for (const ns of x.nsfw) if (ns.with.includes(p)) ns.requires = and(ns.requires, { flag: prev });
      }
      stages.push({ chapter: k, beat: b.id, flag, ...(prev ? { gate: { flag: prev } as Condition } : {}), note: `stage ${stages.length + 1}` });
      prev = flag;
    }
    if (stages.length >= 2) threads.push({ id: `romance_${p}`, kind: "romance", label: name(p), subject: p, stages });
  }

  // Shops: one per chapter at the merchant's (or first NPC's) beat, stocked for the act.
  const merchantRe = /merchant|shop|trader|vendor|innkeeper|商|店|掌柜|老板|货郎/i;
  const shopStages: ThreadStage[] = [];
  const isMerchant = (id: string) => { const c = master.npcs.find((x) => x.id === id); return !!c && merchantRe.test([c.role, c.name, ...c.tags].join(" ")); };
  const merchant = master.npcs.find((c) => isMerchant(c.id) && c.id !== rival?.id);
  for (let k = 0; k < n; k++) {
    const bs = chBeats[k]!;
    const existing = bs.find((b) => b.shop);
    if (existing) { shopStages.push({ chapter: k, beat: existing.id, note: existing.shop!.name }); continue; }
    const b = bs.find((x) => plain(x) && x.npc_ids.some(isMerchant)) ?? bs.find((x) => plain(x) && x.npc_ids.some((id) => id !== rival?.id)) ?? bs.find(plain) ?? bs[0]!;
    // A merchant met earlier travels with the story and keeps the shop, so every chapter's shop has a keeper.
    const keeper = b.npc_ids.find(isMerchant) ?? merchant?.id ?? b.npc_ids.find((id) => id !== rival?.id);
    if (keeper && !b.npc_ids.includes(keeper)) b.npc_ids.push(keeper);
    b.shop = { id: `shop_${keeper ?? master.meta.pack_id}`, name: T.shopName(keeper ? name(keeper) : undefined), ...(keeper ? { keeper } : {}), stock: SHOP_STOCK_BY_ACT[actOf(k, n)].map((item) => ({ item })) };
    shopStages.push({ chapter: k, beat: b.id, note: b.shop.name });
  }
  threads.push({ id: "shops", kind: "shop", label: lang.startsWith("zh") ? "商店" : "Shops", ...(merchant ? { subject: merchant.id } : {}), stages: shopStages });

  // Rewards: each chapter's last always-seen beat pays out; act 2 adds a stronger potion, the finale more gold.
  const rewardStages: ThreadStage[] = [];
  for (let k = 0; k < n; k++) {
    const bs = chBeats[k]!;
    const b = [...bs].reverse().find(plain) ?? bs[bs.length - 1]!;
    const act = actOf(k, n);
    b.rewards = [...(b.rewards ?? []), { gold: 25 * (k + 1) * (act === 3 ? 2 : 1) }, { item: "potion_healing", count: 1 }, ...(act === 2 ? [{ item: "potion_greater_healing", count: 1 }] : [])];
    rewardStages.push({ chapter: k, beat: b.id, note: b.rewards.map((r) => (r.item ? `${r.item}×${r.count ?? 1}` : `${r.gold}g`)).join(" ") });
  }
  threads.push({ id: "rewards", kind: "reward", label: lang.startsWith("zh") ? "奖励" : "Rewards", stages: rewardStages });

  const chapters: ChapterPlan[] = chBeats.map((bs, k) => {
    const sub = markerTitle(k) ?? bs[0]!.title;
    return {
      index: k,
      title: sub,
      act: actOf(k, n),
      budget: budget[k]!,
      outline_minutes: outlineMin[k]!,
      beat_ids: bs.map((b) => b.id),
      sheet: chapterSheet(master, bs, k, budget[k]!, T.chapterTitle(master.meta.title, k + 1, sub)),
    };
  });
  return { schema: "ero-studio.campaign/1", campaign_id: master.meta.pack_id, title: master.meta.title, language: lang, total_minutes: budget.reduce((a, b) => a + b, 0), chapter_min: chapterMin, chapters, threads, warnings };
}

/** One chapter's beat sheet: its beats plus only the cast and places they use. Carried cast is merged in at build time. */
function chapterSheet(master: BeatSheet, beats: BeatDraft[], k: number, budget: number, title: string): BeatSheet {
  const used = new Set(beats.flatMap(refs));
  const locIds = new Set(beats.flatMap((b) => b.location_ids));
  const byId = new Map(master.locations.map((l) => [l.id, l]));
  for (const id of [...locIds]) for (let p = byId.get(id)?.parent_id; p && !locIds.has(p); p = byId.get(p)?.parent_id) locIds.add(p);
  const locations: LocationDraft[] = master.locations.filter((l) => locIds.has(l.id)).map((l) => structuredClone(l));
  const npcs: NpcDraft[] = master.npcs.filter((c) => used.has(c.id)).map((c) => structuredClone(c));
  const companions: CompanionDraft[] = master.companions.filter((c) => used.has(c.id)).map((c) => structuredClone(c));
  return {
    meta: { ...structuredClone(master.meta), title, pack_id: `${master.meta.pack_id}_ch${String(k + 1).padStart(2, "0")}`, chapter: k + 1, playtime_minutes: budget },
    beats: beats.map((b, i) => ({ ...b, order: i + 1 })),
    locations: locations.length ? locations : structuredClone(master.locations.slice(0, 1)),
    npcs,
    companions,
    warnings: [],
  };
}
