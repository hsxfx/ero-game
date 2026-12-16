import { textOf } from "../../core/ids";
import { adjustedXp, difficultyOf, partyThreshold, SKILL_ABILITY } from "../../core/srd";
import type { Branch, Check, Condition, Difficulty, Effect, Encounter, IntimateModuleKind, NsfwBeat, NsfwMechanicType, Skill } from "../../ir/types";
import { ids } from "../../pipeline/plan";
import type { InjectedContext, SlotGenerator } from "../contracts";
import { checkMoralTable, moralDie, nsfwMoralTable } from "./moral";
import { DARK_TAGS, intimateKind, NSFW_TAG_SKILL, WARM_TAGS } from "./pools";
import { leastUsedIndex, nameOf, packCorpus, poolStart, STUB_VERSION } from "./util";
import { hashOf, isZh, rot, strings } from "../../i18n/strings";
import { intimateFrame } from "../../i18n/intimate-prose";
import { screenIntimate } from "../../core/intimate-screen";
import { genderOf, isFemale, isMale } from "../../core/female-only";
import { andCond } from "../../analyzer/outline";

const textOfName = (t: import("../../ir/types").Text) => textOf(t);

/** Authored DCs stay 5e-ish; the runtime adds a +10 story floor so teen DCs rarely fail. */
const DC_BY_DIFFICULTY = { easy: 10, medium: 13, hard: 15, very_hard: 18 } as const;
const SOCIAL: Skill[] = ["persuasion", "deception", "performance", "intimidation"];
const PHYSICAL: Skill[] = ["athletics", "acrobatics", "stealth", "sleight_of_hand"];

function relEffect(ctx: InjectedContext, charId: string | undefined, delta: number): Effect[] {
  if (!charId) return [];
  const rel = ids.relPc(charId);
  return ctx.canon.has("relationships", rel) ? [{ op: "relationship", relationship: rel, delta }] : [];
}

export const stubCheck: SlotGenerator<"check"> = {
  id: "stub.check",
  version: STUB_VERSION,
  kind: "check",
  generate(ctx, slot) {
    const { req } = slot.request;
    const rng = ctx.rng;
    const beat = ctx.beat;
    const S = strings(ctx.constraints.language);
    const skill: Skill | undefined = req.skill ?? (req.ability ? undefined : rng.pick(["persuasion", "insight", "perception", "athletics", "deception"] as Skill[]));
    const ability = req.ability ?? (skill ? SKILL_ABILITY[skill] : "wis");
    const scale = Math.floor((ctx.constraints.level - 1) / 4);
    const dc = req.dc ?? (req.difficulty ? DC_BY_DIFFICULTY[req.difficulty] : rng.pick([10, 12, 13, 15])) + (req.dc ? 0 : scale);
    const npc = beat?.npc_ids[0];
    const success: Effect[] = [{ op: "xp", amount: 10 * ctx.constraints.level }];
    const failure: Effect[] = [];
    if (skill && SOCIAL.includes(skill)) {
      success.push(...relEffect(ctx, npc, 2));
      failure.push(...relEffect(ctx, npc, -1));
    }
    if (skill && PHYSICAL.includes(skill)) failure.push({ op: "stat", target: "pc", stat: "stamina", delta: -1 });
    if (failure.length === 0) {
      failure.push({ op: "modifier", id: `${slot.id}_rattled`, target: "pc", key: skill ? `skill:${skill}` : `ability:${ability}`, delta: -1, duration: "scene", label: S.rattled });
    }
    // Moral die only where morality is in play: explicit request, a moral beat, a branch beat, or a path-locked check.
    const moralReq = req.moral ?? beat?.moral ?? (beat && (beat.branches.length > 0 || req.path || beat.path) ? {
      weights: req.path === "evil" || beat.path === "evil" ? { good: 1, grey: 2, evil: 3 }
        : req.path === "heroic" || beat.path === "heroic" ? { good: 3, grey: 2, evil: 1 } : { good: 2, grey: 2, evil: 2 },
    } : undefined);
    const label = req.label ?? S.skillAction(skill ?? ability);
    const npcName = npc ? nameOf(ctx, npc) : undefined;
    const factionName = (statId: string) => ctx.constraints.morality.factions.find((f) => f.reputation_stat === statId)?.name;
    const describe = (fx: Effect[], ok: boolean, i: number) => {
      const out = describeEach(fx, i);
      const social = fx.some((e) => e.op === "relationship" || e.op === "gold" || (e.op === "stat" && e.stat !== "stamina" && e.stat !== "charm"));
      const named = out.length > 1 ? out.filter((t) => t !== S.fx.xp) : out;
      return social ? named : [S.fx.edge(ok, i, (!!skill && (SOCIAL.includes(skill) || skill === "insight")) || ability === "cha"), ...named.filter((t) => t !== S.fx.xp)];
    };
    const describeEach = (fx: Effect[], i: number) => fx.map((e): string => {
      switch (e.op) {
        case "xp": return S.fx.xp;
        case "gold": return S.fx.gold(e.delta);
        case "relationship": return npcName ? (e.delta > 0 ? S.fx.relUp(npcName, i) : S.fx.relDown(npcName, i)) : "";
        case "stat": return S.fx.stat(e.stat, e.delta, factionName(e.stat) ? textOfName(factionName(e.stat)!) : undefined);
        case "modifier": return S.fx.modifier(e.label ? textOfName(e.label) : S.rattled, e.key, e.delta);
        default: return "";
      }
    }).filter(Boolean);
    // Each phrase of the result rotates until the pack hasn't used it yet, even inside a longer line.
    const corpus = packCorpus(ctx);
    const outcome = (ok: boolean, fx: Effect[]) => {
      const i = leastUsedIndex((j) => describe(fx, ok, j), poolStart(ctx, `${slot.id}:${ok}`), corpus);
      return ok ? S.checkOk(label, describe(fx, ok, i)) : S.checkFail(label, describe(fx, ok, i));
    };
    const record: Check = {
      id: slot.id,
      kind: skill ? "skill" : "ability",
      ability,
      ...(skill ? { skill } : {}),
      dc,
      roller: "pc",
      ...(skill && ["persuasion", "deception", "performance"].includes(skill) ? { stat_bonus: ["charm"] } : {}),
      retry: "never",
      label,
      success: { text: outcome(true, success), effects: success },
      failure: { text: outcome(false, failure), effects: failure },
      ...(slot.beat_id ? { beat_id: slot.beat_id } : {}),
      ...(req.path ? { path: req.path } : {}),
      ...(req.requires ? { requires: req.requires } : {}),
      ...(moralReq ? { moral_die: moralDie(moralReq, checkMoralTable(ctx, slot.id)) } : {}),
      srd_rule: skill ? `skill_${skill}` : "ability_checks",
    };
    return { record };
  },
};

export const stubEncounter: SlotGenerator<"encounter"> = {
  id: "stub.encounter",
  version: STUB_VERSION,
  kind: "encounter",
  generate(ctx, slot) {
    const { req, scene_id, creature_ids } = slot.request;
    const { party_size: size, level } = ctx.constraints;
    const requested: Difficulty = req.tutorial && req.difficulty === "medium" ? "easy" : req.difficulty;
    const threshold = partyThreshold(size, level, requested);
    const next: Record<Difficulty, Difficulty | undefined> = { easy: "medium", medium: "hard", hard: "deadly", deadly: undefined };
    const ceiling = next[requested] ? partyThreshold(size, level, next[requested]!) : threshold * 2;
    const notes: string[] = [];
    const creatures = creature_ids.map((id) => ctx.canon.get("bestiary", id)).filter((c): c is NonNullable<typeof c> => !!c);
    const fixed = req.enemies.map((e) => e.count);
    // Enumerate small count combos, keep those inside the difficulty band, pick near the band's lower third.
    const options: { counts: number[]; adjusted: number; raw: number; multiplier: number }[] = [];
    const maxEach = 8;
    let fixedAreMinimums = false;
    const rec = (i: number, counts: number[]) => {
      if (i === creatures.length) {
        const xp = adjustedXp(creatures.map((c, k) => ({ xp: c.xp, count: counts[k]! })), size);
        options.push({ counts: [...counts], adjusted: xp.adjusted, raw: xp.raw, multiplier: xp.multiplier });
        return;
      }
      const f = fixed[i];
      // Types without an author-fixed count may be dropped (0) when the budget cannot fit them all.
      const min = f ?? (creatures.length > 1 ? 0 : 1);
      const max = f === undefined ? maxEach : fixedAreMinimums ? Math.max(f, maxEach) : f;
      for (let n = min; n <= max; n++) rec(i + 1, [...counts, n]);
    };
    rec(0, []);
    // Author counts are exact unless they leave the fight below the requested band; then they are minimums.
    if (fixed.some((f) => f !== undefined) && options.every((o) => o.adjusted < threshold)) {
      fixedAreMinimums = true;
      options.length = 0;
      rec(0, []);
      notes.push("author enemy counts raised to reach the requested difficulty");
    }
    const viable = options.filter((o) => o.counts.some((c) => c > 0));
    const inBand = viable.filter((o) => o.adjusted >= threshold && o.adjusted < ceiling);
    const target = threshold + (ceiling - threshold) / 3;
    const allTypes = (o: (typeof options)[number]) => o.counts.every((c) => c > 0);
    const pool = (inBand.length ? inBand : viable).sort((a, b) =>
      Number(allTypes(b)) - Number(allTypes(a)) || Math.abs(a.adjusted - target) - Math.abs(b.adjusted - target));
    const chosen = inBand.length ? ctx.rng.pick(pool.slice(0, Math.min(3, pool.length))) : pool[0]!;
    const actual = difficultyOf(chosen.adjusted, size, level);
    let difficulty = requested;
    if (!inBand.length) {
      difficulty = actual === "trivial" ? "easy" : actual;
      notes.push(`no enemy mix fits ${requested} for ${size}×L${level}; declared ${difficulty}`);
    }
    const kept = creatures.filter((_, k) => chosen.counts[k]! > 0);
    if (kept.length < creatures.length) notes.push(`dropped ${creatures.filter((_, k) => chosen.counts[k] === 0).map((c) => c.id).join(", ")} to fit budget`);
    const loc = ctx.beat?.location_ids[0] ?? ctx.sheet.locations[0]?.id ?? "";
    const record: Encounter = {
      id: slot.id,
      name: `${req.tutorial ? strings(ctx.constraints.language).tutorialPrefix : ""}${kept.map((c) => textOf(c.name, ctx.constraints.language)).join(strings(ctx.constraints.language).and)}`,
      ...(slot.beat_id ? { beat_id: slot.beat_id } : {}),
      location_id: loc,
      ...(req.tutorial ? { tutorial: true } : {}),
      difficulty,
      party: { size, level },
      budget: { threshold_xp: threshold, adjusted_xp: chosen.adjusted, raw_xp: chosen.raw, multiplier: chosen.multiplier },
      enemies: creatures.map((c, k) => ({ creature_id: c.id, count: chosen.counts[k]! })).filter((e) => e.count > 0),
      terrain: ctx.canon.get("locations", loc)?.kind === "interior" ? ["tables_half_cover", "narrow_aisles"] : ["open_ground", "trees_half_cover"],
      surprise: "none",
      can_flee: !req.tutorial,
      ...(req.path ? { path: req.path } : {}),
      ...(req.requires ? { requires: req.requires } : {}),
      on_victory: { goto: { scene: scene_id, node: `${slot.id}_won` }, effects: [{ op: "xp", amount: Math.max(1, chosen.raw) }, { op: "gold", delta: 5 * level * chosen.counts.reduce((a, b) => a + b, 0) }] },
      on_defeat: { goto: { scene: scene_id, node: `${slot.id}_lost` }, effects: [{ op: "stat", target: "pc", stat: "stamina", delta: -2 }] },
    };
    return { record, notes };
  },
};

const MECHANICS: NsfwMechanicType[] = ["check", "contest", "choice", "resource"];

function leastUsed<T extends string>(ctx: InjectedContext, options: readonly T[], used: readonly string[]): T {
  const counts = options.map((o) => used.filter((u) => u === o).length);
  const min = Math.min(...counts);
  return ctx.rng.pick(options.filter((_, i) => counts[i] === min));
}

export const stubNsfwBeat: SlotGenerator<"nsfw_beat"> = {
  id: "stub.nsfw_beat",
  version: STUB_VERSION,
  kind: "nsfw_beat",
  generate(ctx, slot) {
    const { req, scene_id, check_id, gate_branch_id } = slot.request;
    const beat = ctx.beat!;
    const used = ctx.constraints.nsfw;
    const lang = ctx.constraints.language;
    const S = strings(lang);
    // Female-only romance: men named in `with=` are dropped; if nobody is left, the beat goes to the first woman present.
    const rowOf = (id: string) => ctx.canon.get("npcs", id) ?? ctx.canon.get("companions", id);
    const notMan = (id: string) => !isMale(rowOf(id), lang);
    const asked = req.with.length ? req.with : [...beat.npc_ids, ...beat.companion_ids].slice(0, 1);
    const present = [...beat.npc_ids, ...beat.companion_ids, ...ctx.canon.all("companions").map((c) => c.id), ...ctx.canon.all("npcs").map((n) => n.id)];
    const kept = asked.filter(notMan);
    const participants = kept.length ? kept : present.filter((id) => isFemale(rowOf(id), lang)).slice(0, 1);
    // A partner nobody gendered is a woman by the female-only rule; record it so later passes know.
    for (const id of participants) { const r = rowOf(id); if (r && genderOf(r, lang) === "unknown") r.pronouns = "she/her"; }
    const prefs = participants.flatMap((p) => ctx.canon.get("npcs", p)?.nsfw_prefs ?? ctx.canon.get("companions", p)?.nsfw_prefs ?? []);
    const framing = req.framing;
    const vocab = framing === "dark" ? DARK_TAGS : WARM_TAGS;
    const fitting = [...new Set(prefs)].filter((t) => vocab.includes(t));
    const tags = req.tags.length ? [...req.tags] : [leastUsed(ctx, fitting.length ? fitting : vocab, used.used_tags)];
    if (tags.length < 2 && ctx.rng.chance(0.5)) {
      const extra = leastUsed(ctx, vocab.filter((t) => !tags.includes(t)), used.used_tags);
      tags.push(extra);
    }
    const mechanic = req.mechanic ?? leastUsed(ctx, MECHANICS, used.used_mechanics);
    const primary = NSFW_TAG_SKILL[tags[0]!] ?? { skill: "persuasion" as Skill, ability: "cha" as const };
    const who = participants.map((p) => nameOf(ctx, p)).join(S.and);
    const intensity = req.intensity ?? ctx.rng.int(2, 4);
    const lead = participants[0];
    const factions = ctx.constraints.morality.factions;
    const victims = framing === "warm" ? undefined : factions.find((f) => ctx.constraints.morality.favours[f.id] !== "evil") ?? factions[0];
    const axis = ctx.constraints.morality.axis_stat;

    const checks: Check[] = [];
    const mkCheck = (id: string, skill: Skill, dc: number, opponent?: string): Check => ({
      id, kind: opponent ? "contest" : "skill", ability: SKILL_ABILITY[skill], skill, dc,
      ...(opponent ? { opponent } : {}),
      stat_bonus: ["charm"], retry: "after_rest",
      success: { effects: [{ op: "stat", target: "pc", stat: "charm", delta: 1 }] },
      failure: { effects: [{ op: "stat", target: "pc", stat: "stamina", delta: -1 }] },
      beat_id: beat.id, srd_rule: `skill_${skill}`,
    });
    // Approach wordings the pack or an earlier chapter already used are skipped (same partner, same tag, new words).
    const approachCorpus = packCorpus(ctx);
    const approachAt = (tag: string, salt: string) => leastUsedIndex((j) => [S.approach(tag, who, j)], poolStart(ctx, `${slot.id}:approach:${salt}`), approachCorpus, 8, (j) => S.approach(tag, who, j));
    const dc = 10 + Math.floor(intensity / 2) + Math.floor((ctx.constraints.level - 1) / 4);
    const mech: NsfwBeat["mechanic"] = { type: mechanic };
    if (mechanic === "check" || mechanic === "contest" || mechanic === "resource") {
      checks.push({ ...mkCheck(check_id, primary.skill, dc, mechanic === "contest" ? lead : undefined), label: S.approach(tags[0]!, who, approachAt(tags[0]!, "main")) });
      mech.check_id = check_id;
    }
    if (mechanic === "choice") {
      const approachTags = [tags[0]!, ...(tags[1] ? [tags[1]] : vocab.filter((t) => t !== tags[0]))].slice(0, 2);
      mech.approaches = approachTags.map((t, i) => {
        const info = NSFW_TAG_SKILL[t] ?? primary;
        const cid = `${check_id}_${String.fromCharCode(97 + i)}`;
        checks.push(mkCheck(cid, info.skill, dc - 1 + i * 2));
        return {
          id: `${slot.id}_${String.fromCharCode(97 + i)}`,
          label: S.approach(t, who, approachAt(t, `alt${i}`) + i),
          check_id: cid,
          effects: i === 0 ? [{ op: "stat", target: "pc", stat: "stamina", delta: -1 }] : [{ op: "stat", target: "pc", stat: "charm", delta: 1 }],
        };
      });
    }
    const consequences: Effect[] = framing === "warm" ? [] : [
      { op: "stat", target: "pc", stat: axis, delta: -5 },
      ...(victims ? [{ op: "stat" as const, target: "pc", stat: victims.reputation_stat, delta: -5 }] : []),
    ];
    // Full player choice on every beat: propose (check + partner's reaction), refuse, or take a non-sexual route.
    const evilFaction = factions.find((f) => ctx.constraints.morality.favours[f.id] === "evil");
    const altId = `${check_id}_alt`;
    const altCheck = mkCheck(altId, framing === "dark" ? "persuasion" : "insight", Math.max(8, dc - 2));
    altCheck.success = { effects: [] };
    altCheck.failure = { effects: [] };
    delete altCheck.stat_bonus;
    checks.push(altCheck);
    const rel = (d: number) => relEffect(ctx, lead, d);
    const orCharm = (fx: Effect[], d: number): Effect[] => (fx.length ? fx : [{ op: "stat", target: "pc", stat: "charm", delta: d }]);
    // Exits fit the moment (a contract gets "talk business", a temptation doesn't) and skip wordings the pack
    // already used, compared with partner and place masked so a partner's second beat reads differently.
    const loc = nameOf(ctx, beat.location_ids[0]!);
    const kind = intimateKind(tags, framing);
    const exits = S.intimateExits(kind, who, loc);
    const masked = S.intimateExits(kind, "\u0000", "\u0001");
    const prior = ctx.canon.all("nsfw_beats").flatMap((n) => {
      const pw = n.participants.map((p) => nameOf(ctx, p)).join(S.and);
      const pl = nameOf(ctx, n.location_id);
      const m = (t: import("../../ir/types").Text | undefined) => (t === undefined ? "" : textOf(t, lang).split(pw).join("\u0000").split(pl).join("\u0001"));
      return [m(n.refusal.label), m(n.refusal.text), m(n.alternate.label), m(n.alternate.success.text), m(n.alternate.failure.text)];
    }).filter(Boolean);
    const pick = <T>(xs: T[], parts: (x: T) => string[], key: string) => {
      const i = leastUsedIndex((j) => parts(xs[((j % xs.length) + xs.length) % xs.length]!), poolStart(ctx, `${slot.id}:${key}`), prior, xs.length);
      return ((i % xs.length) + xs.length) % xs.length;
    };
    const ri = pick(masked.refusals, (r) => [r.label, r.text], "refuse");
    const ai = pick(masked.alternates, (a) => [a.label, a.ok, a.fail], "alternate");
    const refuseLine = exits.refusals[ri]!;
    const altLine = exits.alternates[ai]!;
    const refusal: NsfwBeat["refusal"] = framing === "dark"
      ? {
        label: refuseLine.label,
        text: refuseLine.text,
        effects: [{ op: "stat", target: "pc", stat: axis, delta: 5 }, ...rel(-2), ...(evilFaction ? [{ op: "stat" as const, target: "pc", stat: evilFaction.reputation_stat, delta: -5 }] : [])],
      }
      : {
        label: refuseLine.label,
        text: refuseLine.text,
        effects: orCharm(rel(-1), -1),
      };
    const alternate: NsfwBeat["alternate"] = framing === "dark"
      ? {
        label: altLine.label,
        check_id: altId,
        success: { text: altLine.ok, effects: [{ op: "gold", delta: 10 * ctx.constraints.level }, ...(evilFaction ? [{ op: "stat" as const, target: "pc", stat: evilFaction.reputation_stat, delta: 3 }] : []), ...rel(1)] },
        failure: { text: altLine.fail, effects: [{ op: "gold", delta: -5 * ctx.constraints.level }, ...rel(-1)] },
      }
      : {
        label: altLine.label,
        check_id: altId,
        success: { text: altLine.ok, effects: orCharm(rel(2), 1).concat([{ op: "stat", target: "pc", stat: "stamina", delta: 1 }]) },
        failure: { text: altLine.fail, effects: [{ op: "stat", target: "pc", stat: "stamina", delta: -1 }] },
      };
    const outcomeCorpus = packCorpus(ctx).map((t) => t.split(who).join("\u0000"));
    // Success prose: setting + the partner asking + the beat's core line + aftermath, each part least-used.
    // After the first mention a titled name drops its title (「守灯人」欧丝 → 欧丝), or becomes 她/他.
    const leadRow = participants.length === 1 ? ctx.canon.get("companions", participants[0]!) ?? ctx.canon.get("npcs", participants[0]!) : undefined;
    const pronoun = isZh(lang) && leadRow?.pronouns ? (/^(she|her|她)/i.test(leadRow.pronouns) ? "她" : /^(he|him|他)/i.test(leadRow.pronouns) ? "他" : undefined) : undefined;
    const later = participants.length === 1 ? (who.replace(/「[^」]*」/g, "").trim() || who) : who;
    const locId = beat.location_ids[0]!;
    const locKind = ctx.canon.get("locations", locId)?.kind ?? "interior";
    const frame = intimateFrame(lang, kind, who, pronoun ?? later, nameOf(ctx, locId), locKind, framing);
    // Frame parts are counted with every character and location name masked, and a beat that already shares a chosen part
    // weighs ten times, so no two beats end up sharing half their prose.
    const castNames = [...ctx.canon.all("npcs"), ...ctx.canon.all("companions"), ...ctx.canon.all("locations")].map((r) => textOf(r.name, lang)).filter((x) => x.length > 1)
      .flatMap((x) => [x, x.replace(/「[^」]*」/g, "").trim()]).filter((x) => x.length > 1).sort((x, y) => y.length - x.length);
    const maskCast = (x: string) => castNames.reduce((acc, nm) => acc.split(nm).join("\u0000"), [who, later].reduce((acc, nm) => acc.split(nm).join("\u0000"), x));
    const proseCorpus = ctx.canon.all("nsfw_beats").map((n) => maskCast(textOf(n.outcomes.success.text ?? "", lang))).filter(Boolean);
    const chosen: string[] = [];
    const corpusNow = () => [...proseCorpus, ...Array.from({ length: 10 }, () => proseCorpus.filter((c) => chosen.some((p) => c.includes(p)))).flat()];
    const pickIndex = (pool: string[], salt: string) => leastUsedIndex((k) => [maskCast(rot(pool, k))], poolStart(ctx, `${slot.id}:${salt}`), corpusNow());
    const pickPart = (pool: string[], salt: string) => {
      const part = rot(pool, pickIndex(pool, salt));
      chosen.push(maskCast(part));
      return part;
    };
    const setting = pickPart(frame.setting, "set");
    const ask = pickPart(frame.ask, "ask");
    // The core line must not restate the setting's or the beat's weather or hour (no 「后半夜下起了雨」 under a rainy roof).
    const scene = `${setting}${ask}${beat.summary}`;
    // ...and no other beat in this pack may already use the same core line (masked names), or two beats read as one template.
    const usedCore = (j: number) => outcomeCorpus.some((c) => c.includes(S.nsfwSuccess("", j)));
    const clean = (j: number) => screenIntimate(S.nsfwSuccess(later, j), "failure", { kind, language: lang, textOnly: true }).length === 0 && !S.markerClash(S.nsfwSuccess(later, j), scene) && !usedCore(j);
    let okI = leastUsedIndex((j) => [S.nsfwSuccess("\u0000", j)], poolStart(ctx, `${slot.id}:ok`), outcomeCorpus);
    for (let k = 0; k < 24 && !clean(okI); k++) okI++;
    if (!clean(okI)) for (let k = 0; k < 24 && !clean(okI); k++) okI = k;
    const head = [setting, ask, S.nsfwSuccess(later, okI)];
    const join = (parts: string[]) => parts.join(isZh(lang) ? "" : " ");
    chosen.push(maskCast(head[2]!));
    const cost = (d: string) => corpusNow().filter((c) => c.includes(maskCast(d))).length + (S.markerClash(d, `${scene}${head[2]}`) ? 1000 : 0);
    const afters = [...frame.after].sort((x, y) => cost(x) - cost(y) || frame.after.indexOf(x) - frame.after.indexOf(y));
    const fits = (t: string) => !screenIntimate(t, "success", { kind, language: lang, textOnly: true }).some((h) => h.severity === "error");
    const compose = (core: string) => afters.map((d) => join([head[0]!, head[1]!, core, d])).find(fits) ?? join([head[0]!, head[1]!, core, afters[0]!]);
    const successText = compose(head[2]!);
    const failI = leastUsedIndex((j) => [S.nsfwFailure("\u0000", j)], poolStart(ctx, `${slot.id}:fail`), outcomeCorpus);
    const requires: Condition | undefined = andCond(gate_branch_id ? { branch: gate_branch_id } : req.path && req.path !== "neutral" ? { path: req.path } : undefined, req.requires);
    // Compared with the partner's name masked out, so two partners never share one title template.
    const mask = (title: string, name: string) => title.split(name).join("\u0000");
    const taken = new Set(ctx.canon.all("nsfw_beats").map((n) => mask(textOf(n.title, lang), n.participants.map((p) => nameOf(ctx, p)).join(S.and))));
    const titles = S.nsfwTitles(tags, who);
    const before = new Set(ctx.prior?.lines ?? []);
    const title = titles.find((t) => !taken.has(mask(t, who)) && !before.has(t)) ?? titles.find((t) => !taken.has(mask(t, who))) ?? titles[0]!;
    const record: NsfwBeat = {
      id: slot.id,
      beat_id: beat.id,
      scene_id,
      location_id: beat.location_ids[0]!,
      title,
      summary: S.nsfwSummary(S.flavour(tags[0]!), framing === "dark", who),
      participants,
      consent: true,
      framing,
      ...(req.path ? { path: req.path } : {}),
      ...(gate_branch_id ? { branch_id: gate_branch_id } : {}),
      ...(victims ? { victims_faction: victims.id } : {}),
      tags,
      intensity,
      mechanic: mech,
      ...(requires ? { requires } : {}),
      costs: [{ op: "stat", target: "pc", stat: "stamina", delta: -Math.max(1, Math.round(intensity / 2)) }],
      outcomes: {
        success: {
          text: successText,
          effects: [
            { op: "stat", target: "pc", stat: "charm", delta: intensity >= 3 ? 2 : 1 },
            { op: "modifier", id: `${slot.id}_afterglow`, target: "pc", key: "skill:persuasion", delta: 1, duration: "long_rest", label: S.afterglow },
            ...relEffect(ctx, lead, framing === "warm" ? 3 : 1),
            ...consequences,
          ],
        },
        failure: {
          text: S.nsfwFailure(who, failI),
          effects: [
            { op: "stat", target: "pc", stat: "stamina", delta: -1 },
            { op: "modifier", id: `${slot.id}_flustered`, target: "pc", key: "skill:insight", delta: -1, duration: "scene", label: S.flustered },
            ...(framing === "warm" ? [] : relEffect(ctx, lead, -2)),
          ],
        },
      },
      refusal,
      alternate,
      repeatable: mechanic === "resource" ? "per_long_rest" : "once",
      moral_die: moralDie(req.moral, nsfwMoralTable(ctx, framing, victims?.reputation_stat, slot.id)),
      art_slot_ids: [ids.art(slot.id, "cg")],
    };
    if (req.module) applyModule(ctx, record, checks, req.module, who, taken, mask, compose);
    return { record, extras: { checks } };
  },
};

const MODULE_SKILL: Record<IntimateModuleKind, Skill> = {
  exhibition: "performance", discreet: "stealth", quest_tease: "deception", mid_task: "deception", observed: "insight",
  fondle: "sleight_of_hand", oral: "stealth", mark: "persuasion", clothes: "sleight_of_hand",
};

/**
 * Turns an adult beat into an optional add-on (docs/intimate-modules.md): one check whose skill fits the
 * module, module wording, every route sets the carried plot flags, and consenting observers react.
 */
function applyModule(ctx: InjectedContext, nb: NsfwBeat, checks: Check[], mod: NonNullable<NsfwBeat["module"]>, who: string, taken: Set<string>, mask: (t: string, n: string) => string, compose: (core: string) => string): void {
  const S = strings(ctx.constraints.language);
  const rowOf = (id: string) => ctx.canon.get("npcs", id) ?? ctx.canon.get("companions", id);
  const observers = mod.observers.filter((o) => o !== nb.participants[0] && !isMale(rowOf(o), ctx.constraints.language));
  for (const o of observers) { const r = rowOf(o); if (r && genderOf(r, ctx.constraints.language) === "unknown") r.pronouns = "she/her"; }
  const obsNames = observers.map((o) => nameOf(ctx, o)).join(S.and);
  const salt = hashOf(nb.id);
  const titles = S.module.titles(mod.kinds, who);
  nb.title = titles.find((t) => !taken.has(mask(t, who))) ?? titles[0]!;
  nb.summary = S.module.summary(mod.kinds, who, obsNames);
  nb.module = { kinds: [...mod.kinds], observers, carries: [...mod.carries] };
  const main = checks.find((c) => c.id === nb.mechanic.check_id);
  if (main) {
    const skill = MODULE_SKILL[mod.kinds[0]!];
    Object.assign(main, { skill, ability: SKILL_ABILITY[skill], srd_rule: `skill_${skill}`, label: S.module.approach(mod.kinds, who) });
  }
  const carry: Effect[] = mod.carries.map((flag) => ({ op: "flag", flag, value: true }));
  const watched = (d: number): Effect[] => observers.flatMap((o) => relEffect(ctx, o, d));
  nb.outcomes.success = { text: compose(S.module.success(mod.kinds, who, obsNames, salt)), effects: [...nb.outcomes.success.effects, ...carry, ...watched(1)] };
  nb.outcomes.failure = { text: S.module.failure(mod.kinds, who, obsNames, salt), effects: [...nb.outcomes.failure.effects, ...carry] };
  nb.refusal = { label: S.module.refuse.label(mod.kinds, who), text: S.module.refuse.text(mod.kinds, who, salt), effects: [...nb.refusal.effects, ...carry] };
  nb.alternate = {
    ...nb.alternate,
    label: S.module.alt.label(mod.kinds, who),
    success: { text: S.module.alt.ok(mod.kinds, who, salt), effects: [...nb.alternate.success.effects, ...carry] },
    failure: { text: S.module.alt.fail(mod.kinds, salt), effects: [...nb.alternate.failure.effects, ...carry] },
  };
}

/** Branch commit effects: alignment shift, faction reputation, companion approval. */
export const stubBranch: SlotGenerator<"branch"> = {
  id: "stub.branch",
  version: STUB_VERSION,
  kind: "branch",
  generate(ctx, slot) {
    const { group_id, option } = slot.request;
    const rng = ctx.rng;
    const m = ctx.constraints.morality;
    const S = strings(ctx.constraints.language);
    const magnitude = rng.int(10, 20);
    const axisDelta = option.path === "heroic" ? magnitude : option.path === "evil" ? -magnitude : 0;
    const effects: Effect[] = [];
    if (axisDelta !== 0) effects.push({ op: "stat", target: "pc", stat: m.axis_stat, delta: axisDelta });
    const lawDelta = option.alignment.includes("lawful") ? 10 : option.alignment.includes("chaotic") ? -10 : 0;
    if (lawDelta !== 0 && m.law_stat) effects.push({ op: "stat", target: "pc", stat: m.law_stat, delta: lawDelta });
    for (const f of m.factions) {
      const fav = m.favours[f.id];
      const d = option.path === "neutral" ? (fav ? -5 : 5) : fav === option.path ? 10 : fav ? -10 : option.path === "heroic" ? 5 : -5;
      effects.push({ op: "stat", target: "pc", stat: f.reputation_stat, delta: d });
    }
    if (!effects.some((e) => e.op === "stat")) effects.push({ op: "stat", target: "pc", stat: m.axis_stat, delta: rng.pick([-5, 5]) });
    const reactions: NonNullable<Branch["companion_reactions"]> = [];
    // Reaction wordings rotate over the pack, earlier branches and earlier chapters, so a companion doesn't nod the same way twice.
    const reactCorpus = [...packCorpus(ctx), ...ctx.canon.all("branches").flatMap((b) => (b.companion_reactions ?? []).map((r) => textOf(r.line, ctx.constraints.language)))].filter(Boolean);
    const reactionLine = (name: string, pos: boolean, cid: string) => {
      const line = (j: number) => (pos ? S.reactPos(name, j) : S.reactNeg(name, j));
      const t = line(leastUsedIndex((j) => [line(j)], poolStart(ctx, `${slot.id}:react:${cid}`), reactCorpus, 6, line));
      reactCorpus.push(t);
      return t;
    };
    for (const c of ctx.sheet.companions) {
      const lean = c.leaning ?? "neutral";
      if (lean === "neutral" && option.path === "neutral") continue;
      const delta = lean === option.path ? 2 : lean === "neutral" ? (option.path === "evil" ? -1 : 1) : -3;
      reactions.push({
        companion: c.id,
        delta,
        line: reactionLine(c.name, delta > 0, c.id),
        ...(delta <= -3 ? { leaves_below: -5 } : {}),
      });
    }
    const record: Branch = {
      id: slot.id,
      group_id,
      path: option.path,
      ...(option.alignment.length ? { alignment: option.alignment } : {}),
      title: option.title,
      summary: S.branchSummary(option.title, option.path),
      on_commit: effects,
      ...(reactions.length ? { companion_reactions: reactions } : {}),
    };
    return { record };
  },
};
