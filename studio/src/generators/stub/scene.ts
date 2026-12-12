import { textOf } from "../../core/ids";
import type { Choice, Condition, Effect, MoralDie, Scene, SceneNode } from "../../ir/types";
import { ids } from "../../pipeline/plan";
import type { SlotGenerator } from "../contracts";
import { checkMoralTable, DEFAULT_MORAL_WEIGHTS } from "./moral";
import { countLines, leastUsed20, nameOf, STUB_VERSION } from "./util";
import { strings } from "../../i18n/strings";
import { hashString } from "../../core/rng";
import { shopLines } from "../../core/items";
import { irSceneShape, shapeKey, type MenuKind } from "../../chain/prior";
import { buildArcBoard } from "../../core/arcs";

const and = (...cs: (Condition | undefined)[]): Condition | undefined => {
  const list = cs.filter((c): c is Condition => !!c);
  return list.length === 0 ? undefined : list.length === 1 ? list[0] : { all: list };
};

/**
 * Builds one scene graph per beat:
 *   intro (switch on path variants) → greet → hub
 *   hub offers: exclusive branch decisions, checks, adult beats, recruitment, "move on"
 *   move on → encounters in order → optional moral roll → outro (sets done flag; returns to the
 *   chapter map, or ends the chapter for the final main beat)
 */
export const stubScene: SlotGenerator<"scene"> = {
  id: "stub.scene",
  version: STUB_VERSION,
  kind: "scene",
  generate(ctx, slot) {
    const beat = ctx.beat!;
    const r = slot.request;
    const rng = ctx.rng;
    const lang = ctx.constraints.language;
    const S = strings(lang);
    const nodes: SceneNode[] = [];
    const loc = beat.location_ids[0]!;
    const npc = beat.npc_ids[0];
    const hub = "hub";
    // Lines earlier scenes (and earlier chapters) already use; rotating pools skip them so no two beats share an exit or outro.
    const taken = countLines([...(ctx.prior?.lines ?? []), ...ctx.canon.all("scenes").flatMap((s) => s.nodes.flatMap((n) => [
      textOf(n.text, lang), textOf(n.default_label, lang), ...(n.cases ?? []).map((c) => textOf(c.label, lang)), ...(n.choices ?? []).map((c) => textOf(c.text, lang)),
    ]))]);
    // Pools start at a per-pack offset, so two chapters built without a chain still open differently.
    const base = hashString(`${ctx.sheet.meta.pack_id}:scene`) % 997;
    const fresh = (line: (i: number) => string, start: number): string => {
      const t = leastUsed20(line, base + start, taken);
      taken.set(t, (taken.get(t) ?? 0) + 1);
      return t;
    };

    // Intro, with per-path tellings of the same beat.
    const introText = `${beat.summary}`;
    const greetOrHub = npc && !beat.wrap ? "greet" : hub;
    const routed = [
      ...beat.variants.filter((v) => v.requires).map((v, k) => ({ v, id: `intro_if${k}` })),
      ...beat.variants.filter((v) => !v.requires && v.path !== "neutral").map((v) => ({ v, id: `intro_${v.path}` })),
    ];
    if (routed.length) {
      nodes.push({
        id: "intro", kind: "switch",
        text: fresh((i) => S.hubPrompt(nameOf(ctx, loc), i), beat.order + 1),
        // Flag variants first (most specific), then path variants; the plain telling is the fall-through.
        cases: routed.map(({ v, id }, k) => ({
          when: and(v.requires, v.path !== "neutral" ? { path: v.path as "heroic" | "evil" } : undefined)!,
          goto: { node: id },
          label: v.requires ? fresh(S.recallPast, beat.order + k) : fresh((i) => S.recallPath(v.path, i), beat.order + k),
        })),
        next: { node: "intro_default" },
        default_label: fresh((i) => S.recallPath("neutral", i), beat.order),
      });
      for (const { v, id } of routed) nodes.push({ id, kind: "line", speaker: "narrator", text: v.summary, next: { node: greetOrHub } });
      nodes.push({ id: "intro_default", kind: "line", speaker: "narrator", text: beat.variants.find((v) => v.path === "neutral" && !v.requires)?.summary ?? introText, next: { node: greetOrHub } });
    } else {
      nodes.push({ id: "intro", kind: "line", speaker: "narrator", text: introText, next: { node: greetOrHub } });
    }
    if (npc && !beat.wrap) {
      const n = ctx.canon.get("npcs", npc) ?? ctx.canon.get("companions", npc);
      const lines = (n?.voice.sample_lines ?? []).map((l) => textOf(l, lang)).filter(Boolean);
      nodes.push({
        id: "greet", kind: "line", speaker: npc, portrait_slot: ids.art(npc, "portrait"),
        text: lines.find((l) => !taken.has(l)) ?? fresh((i) => S.greetFallback(nameOf(ctx, npc), i), beat.order),
        effects: [{ op: "flag", flag: ids.metFlag(npc), value: true }],
        next: { node: hub },
      });
    }

    const choices: Choice[] = [];
    const tail: SceneNode[] = [];

    // Exclusive decisions: offered while undecided; committing removes the rest of the group.
    for (const gid of r.branch_group_ids) {
      const members = ctx.canon.all("branches").filter((b) => b.group_id === gid);
      for (const b of members) {
        choices.push({
          id: `c_${b.id}`,
          text: b.title,
          path: b.path,
          ...(b.alignment ? { alignment: b.alignment } : {}),
          requires: and({ branch_group: gid, decided: false }, b.requires),
          effects: [{ op: "branch", branch: b.id }],
          goto: { node: `${b.id}_commit` },
        });
        const reaction = b.companion_reactions?.[0];
        tail.push({
          id: `${b.id}_commit`, kind: "line", speaker: reaction ? reaction.companion : "narrator",
          text: reaction?.line ?? b.summary,
          next: { node: hub },
        });
      }
    }

    for (const cid of r.check_ids) {
      const c = ctx.canon.get("checks", cid);
      if (!c) continue;
      const pathGate = c.path && c.path !== "neutral" ? (r.path_branches[c.path] ? { branch: r.path_branches[c.path]! } : { path: c.path as "heroic" | "evil" }) : undefined;
      const gate = and(pathGate, c.requires);
      choices.push({
        id: `c_${cid}`,
        text: `${S.checkTag(c.skill ?? c.ability, c.dc, !!c.moral_die)} ${textOf(c.label, lang) || S.skillAction(c.skill ?? c.ability)}`,
        once: true,
        ...(c.path ? { path: c.path } : {}),
        // Path locks stay visible (the player sees what the other path offers); flag gates stay hidden.
        ...(gate ? { requires: gate, show_locked: !c.requires } : {}),
        check_id: cid,
        on_success: { node: `${cid}_ok` },
        on_failure: { node: `${cid}_fail` },
      });
      tail.push({ id: `${cid}_ok`, kind: "line", speaker: npc ?? "narrator", text: c.success.text ?? S.itWorks, next: { node: hub } });
      tail.push({ id: `${cid}_fail`, kind: "line", speaker: npc ?? "narrator", text: c.failure.text ?? S.itFails, next: { node: hub } });
    }

    for (const nid of r.nsfw_beat_ids) {
      const n = ctx.canon.get("nsfw_beats", nid);
      if (!n) continue;
      choices.push({
        id: `c_${nid}`,
        text: n.module ? S.module.entry(n.module.kinds, nameOf(ctx, n.participants[0] ?? "")) : textOf(n.title, lang),
        once: n.repeatable !== "always",
        ...(n.path ? { path: n.path } : {}),
        ...(n.requires ? { requires: n.requires, show_locked: true } : {}),
        goto: { node: `${nid}_play` },
      });
      tail.push({ id: `${nid}_play`, kind: "nsfw", nsfw_beat_id: nid, on_success: { node: `${nid}_ok` }, on_failure: { node: `${nid}_fail` }, next: { node: hub } });
      tail.push({ id: `${nid}_ok`, kind: "line", speaker: n.participants[0], text: n.outcomes.success.text ?? "…", next: { node: hub } });
      tail.push({ id: `${nid}_fail`, kind: "line", speaker: n.participants[0], text: n.outcomes.failure.text ?? "…", next: { node: hub } });
    }

    for (const comp of r.recruit_ids) {
      const flag = ids.recruitedFlag(comp);
      choices.push({
        id: `c_recruit_${comp}`,
        text: fresh((i) => S.recruitAsk(nameOf(ctx, comp), i), beat.order),
        requires: { flag, eq: false },
        goto: { node: `recruit_${comp}` },
      });
      const effects: Effect[] = [
        { op: "companion", companion: comp, action: "join" },
        { op: "flag", flag, value: true },
        { op: "relationship", relationship: ids.relPc(comp), delta: 2 },
      ];
      tail.push({ id: `recruit_${comp}`, kind: "line", speaker: comp, portrait_slot: ids.art(comp, "portrait"), text: fresh(S.recruitLine, beat.order + rng.int(0, 9)), effects, next: { node: hub } });
    }

    if (beat.shop) {
      const keeper = beat.shop.keeper ? nameOf(ctx, beat.shop.keeper) : undefined;
      const line = shopLines(lang, beat.shop.name, keeper, ctx.sheet.meta.chapter - 1);
      choices.push({ id: "c_shop", text: line.choice, once: true, goto: { node: "shop" } });
      tail.push({
        id: "shop", kind: "shop", speaker: beat.shop.keeper ?? "narrator", text: line.open,
        shop: { id: beat.shop.id, name: beat.shop.name, ...(beat.shop.keeper ? { keeper: beat.shop.keeper } : {}), stock: beat.shop.stock },
        next: { node: hub },
      });
    }

    // Beat shape: checks, adult beats and recruiting come in the order whose shape no earlier beat of this
    // pack or of an earlier chapter used (decisions stay first, leaving stays last).
    const menuKind = (c: Choice): MenuKind => (c.effects?.some((e) => e.op === "branch") ? "B" : c.check_id ? "C" : c.goto?.node?.endsWith("_play") ? "N" : c.id.startsWith("c_recruit_") ? "R" : "M");
    const groups = (["C", "N", "R"] as const).filter((k) => choices.some((c) => menuKind(c) === k));
    if (groups.length > 1) {
      const perms = (xs: readonly MenuKind[]): MenuKind[][] => (xs.length <= 1 ? [[...xs]] : xs.flatMap((x, k) => perms([...xs.slice(0, k), ...xs.slice(k + 1)]).map((rest) => [x, ...rest])));
      const used = [...(ctx.prior?.shapes ?? []), ...ctx.canon.all("scenes").map(irSceneShape)];
      const heads = choices.filter((c) => menuKind(c) === "B").map(() => "B" as MenuKind);
      const shapeOf = (order: MenuKind[]) => shapeKey([...heads, ...order, "M"], r.encounter_ids.length, !!beat.moral);
      const all = perms(groups);
      const at = hashString(`${ctx.sheet.meta.pack_id}:${slot.id}:shape`) % all.length;
      const rotated = all.map((_, k) => all[(at + k) % all.length]!);
      const order = rotated.reduce((best, o) => (used.filter((u) => u === shapeOf(o)).length < used.filter((u) => u === shapeOf(best)).length ? o : best), rotated[0]!);
      const rank = (c: Choice) => { const k = menuKind(c); return k === "B" ? -1 : order.indexOf(k); };
      const sorted = choices.map((c, k) => ({ c, k })).sort((a, b) => rank(a.c) - rank(b.c) || a.k - b.k).map((x) => x.c);
      choices.splice(0, choices.length, ...sorted);
    }

    const afterFights = beat.moral ? "moral_roll" : "outro";
    const firstFight = r.encounter_ids[0];
    choices.push({
      id: "c_move_on",
      text: firstFight ? fresh(S.faceFight, beat.order) : npc ? fresh((i) => S.moveOnNpc(nameOf(ctx, npc), nameOf(ctx, loc), i), beat.order) : fresh((i) => S.moveOn(nameOf(ctx, loc), i), beat.order),
      ...(r.branch_group_ids.length ? { requires: and(...r.branch_group_ids.map((g) => ({ branch_group: g, decided: true }))), show_locked: true } : {}),
      goto: { node: firstFight ? `fight_${firstFight}` : afterFights },
    });
    nodes.push({ id: hub, kind: "choice", speaker: "narrator", text: fresh((i) => S.hubPrompt(nameOf(ctx, loc), i, npc ? nameOf(ctx, npc) : undefined), beat.order), choices });
    nodes.push(...tail);

    r.encounter_ids.forEach((eid, i) => {
      const after = r.encounter_ids[i + 1] ? `fight_${r.encounter_ids[i + 1]}` : afterFights;
      const enc = ctx.canon.get("encounters", eid);
      const p = enc?.path;
      const pathWhen: Condition | undefined = p && p !== "neutral" ? (r.path_branches[p] ? { branch: r.path_branches[p]! } : { path: p }) : undefined;
      const when = and(pathWhen, enc?.requires);
      if (when) {
        // Path-locked or flag-gated fight: everyone else skips straight past it.
        nodes.push({ id: `fight_${eid}`, kind: "switch", text: fresh(S.fightLooms, beat.order + i), cases: [{ when, goto: { node: `start_${eid}` }, label: fresh(S.faceFight, beat.order + i + 1) }], next: { node: after }, default_label: fresh(S.skipFight, beat.order + i) });
        nodes.push({ id: `start_${eid}`, kind: "encounter", encounter_id: eid });
      } else {
        nodes.push({ id: `fight_${eid}`, kind: "encounter", encounter_id: eid });
      }
      nodes.push({ id: `${eid}_won`, kind: "line", speaker: "narrator", text: fresh(S.fightWon, beat.order + i), next: { node: after } });
      nodes.push({ id: `${eid}_lost`, kind: "line", speaker: "narrator", text: fresh(enc?.tutorial ? S.fightLostTutorial : S.fightLost, beat.order + i), effects: [{ op: "hp", target: "party", amount: "1d8", kind: "heal" }], next: { node: after } });
    });

    if (beat.moral) {
      const md: MoralDie = {
        ...(beat.moral.die ? { die: beat.moral.die } : {}),
        weights: beat.moral.weights ?? DEFAULT_MORAL_WEIGHTS,
        table: checkMoralTable(ctx, `${slot.id}:moral_roll`)
          .filter((row) => row.check === "success")
          .map((row) => ({ moral: row.moral, text: row.text, effects: row.effects, goto: { scene: slot.id, node: `moral_${row.moral}` } })),
      };
      // Situation-specific prompts come first in the list; templates are compared with names masked,
      // so "<place>的风吹过来…" counts as used whichever place it named.
      const scene = (l: string, n: string, d: string) => S.moralAsk({
        loc: l,
        ...(npc ? { npc: n } : {}),
        ...(beat.branches[0]?.title ? { decision: d } : {}),
        ...(beat.path ? { path: beat.path } : {}),
      });
      const asks = scene(nameOf(ctx, loc), npc ? nameOf(ctx, npc) : "", beat.branches[0]?.title ?? "");
      const raw = scene("\u0001", "\u0000", "\u0000");
      const templates = raw.map((t) => t.split(/[\u0000\u0001]/));
      const prior = [...(ctx.prior?.lines ?? []), ...ctx.canon.all("scenes").flatMap((s) => s.nodes.filter((n) => n.kind === "moral").map((n) => textOf(n.text, lang)))];
      const cost = (k: number) => prior.filter((p) => templates[k]!.every((frag) => p.includes(frag))).length * 2 + (raw[k]!.includes("\u0000") ? 0 : 1);
      const start = hashString(`${ctx.sheet.meta.pack_id}:${slot.id}`) % asks.length;
      const order = asks.map((_, k) => (start + k) % asks.length);
      const askAt = order.reduce((best, k) => (cost(k) < cost(best) ? k : best), order[0]!);
      const ask = asks[askAt]!;
      taken.set(ask, (taken.get(ask) ?? 0) + 1);
      nodes.push({ id: "moral_roll", kind: "moral", text: ask, moral_die: md, next: { node: "outro" } });
      for (const res of ["good", "grey", "evil"] as const) {
        nodes.push({ id: `moral_${res}`, kind: "line", speaker: "narrator", text: md.table.find((x) => x.moral === res)?.text ?? "…", next: { node: "outro" } });
      }
    }

    const outroEffects: Effect[] = [
      { op: "flag", flag: r.done_flag, value: true },
      ...beat.flags.map((f): Effect => ({ op: "flag", flag: f, value: true })),
      ...(beat.rewards ?? []).map((w): Effect => (w.item ? { op: "item", item: w.item, count: w.count ?? 1 } : { op: "gold", delta: w.gold ?? 0 })),
    ];
    const wrapCast = beat.wrap || r.final
      ? buildArcBoard(ctx.sheet).arcs.map((a) => a.name).filter(Boolean)
      : [];
    nodes.push(r.final || beat.wrap
      ? { id: "outro", kind: "end", text: wrapCast.length ? S.wrapRecap(wrapCast, beat.order) : fresh(S.chapterRests, beat.order), effects: outroEffects }
      : {
        id: "outro", kind: "line", speaker: "narrator",
        text: r.next_scene_id ? fresh((i) => S.outroMore(nameOf(ctx, loc), i), beat.order) : fresh((i) => S.outroDone(nameOf(ctx, loc), i), beat.order),
        effects: outroEffects,
        next: { end: true },
      });

    const pathGate: Condition | undefined = r.path && r.path !== "neutral"
      ? (r.path_branches[r.path] ? { branch: r.path_branches[r.path]! } : { path: r.path as "heroic" | "evil" })
      : undefined;
    const trigger: Scene["trigger"] = r.unlock_flag || pathGate || r.requires
      ? { type: "enter", requires: and(r.unlock_flag ? { flag: r.unlock_flag, eq: true } : undefined, pathGate, r.requires, { flag: r.done_flag, eq: false }), once: true }
      : { type: "manual" };
    const record: Scene = {
      id: slot.id,
      title: beat.title,
      beat_id: beat.id,
      location_id: loc,
      trigger,
      ...(r.path ? { path: r.path } : {}),
      bg_art_slot: ids.art(loc, "scene_bg"),
      entry: "intro",
      nodes,
    };
    return { record };
  },
};
