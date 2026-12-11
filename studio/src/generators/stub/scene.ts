import { textOf } from "../../core/ids";
import type { Choice, Condition, Effect, MoralDie, Scene, SceneNode } from "../../ir/types";
import { ids } from "../../pipeline/plan";
import type { SlotGenerator } from "../contracts";
import { checkMoralTable, DEFAULT_MORAL_WEIGHTS } from "./moral";
import { nameOf, STUB_VERSION } from "./util";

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
    const nodes: SceneNode[] = [];
    const loc = beat.location_ids[0]!;
    const npc = beat.npc_ids[0];
    const hub = "hub";

    // Intro, with per-path tellings of the same beat.
    const introText = `${beat.summary}`;
    const greetOrHub = npc ? "greet" : hub;
    if (beat.variants.length) {
      nodes.push({
        id: "intro", kind: "switch",
        cases: beat.variants.filter((v) => v.path !== "neutral").map((v) => ({ when: { path: v.path as "heroic" | "evil" }, goto: { node: `intro_${v.path}` } })),
        next: { node: "intro_default" },
      });
      for (const v of beat.variants.filter((x) => x.path !== "neutral")) {
        nodes.push({ id: `intro_${v.path}`, kind: "line", speaker: "narrator", text: v.summary, next: { node: greetOrHub } });
      }
      nodes.push({ id: "intro_default", kind: "line", speaker: "narrator", text: beat.variants.find((v) => v.path === "neutral")?.summary ?? introText, next: { node: greetOrHub } });
    } else {
      nodes.push({ id: "intro", kind: "line", speaker: "narrator", text: introText, next: { node: greetOrHub } });
    }
    if (npc) {
      const n = ctx.canon.get("npcs", npc) ?? ctx.canon.get("companions", npc);
      const line = n?.voice.sample_lines?.[0];
      nodes.push({
        id: "greet", kind: "line", speaker: npc, portrait_slot: ids.art(npc, "portrait"),
        text: line ? textOf(line, lang) : `${nameOf(ctx, npc)} looks you over.`,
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
      const gate = c.path && c.path !== "neutral" ? (r.path_branches[c.path] ? { branch: r.path_branches[c.path]! } : { path: c.path as "heroic" | "evil" }) : undefined;
      choices.push({
        id: `c_${cid}`,
        text: `[${c.skill ?? c.ability} DC ${c.dc}${c.moral_die ? " + moral die" : ""}] ${textOf(c.success.text, lang).replace(/ check succeeds\.$/, "")}`,
        once: true,
        ...(c.path ? { path: c.path } : {}),
        ...(gate ? { requires: gate, show_locked: true } : {}),
        check_id: cid,
        on_success: { node: `${cid}_ok` },
        on_failure: { node: `${cid}_fail` },
      });
      tail.push({ id: `${cid}_ok`, kind: "line", speaker: npc ?? "narrator", text: c.success.text ?? "It works.", next: { node: hub } });
      tail.push({ id: `${cid}_fail`, kind: "line", speaker: npc ?? "narrator", text: c.failure.text ?? "It doesn't work.", next: { node: hub } });
    }

    for (const nid of r.nsfw_beat_ids) {
      const n = ctx.canon.get("nsfw_beats", nid);
      if (!n) continue;
      choices.push({
        id: `c_${nid}`,
        text: textOf(n.title, lang),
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
        text: `Ask ${nameOf(ctx, comp)} to join you.`,
        requires: { flag, eq: false },
        goto: { node: `recruit_${comp}` },
      });
      const effects: Effect[] = [
        { op: "companion", companion: comp, action: "join" },
        { op: "flag", flag, value: true },
        { op: "relationship", relationship: ids.relPc(comp), delta: 2 },
      ];
      tail.push({ id: `recruit_${comp}`, kind: "line", speaker: comp, portrait_slot: ids.art(comp, "portrait"), text: rng.pick(["Fine. Someone has to keep you alive.", "I was hoping you'd ask.", "Lead on — I'll watch your back."]), effects, next: { node: hub } });
    }

    const afterFights = beat.moral ? "moral_roll" : "outro";
    const firstFight = r.encounter_ids[0];
    choices.push({
      id: "c_move_on",
      text: firstFight ? "Face what's coming." : "Move on.",
      ...(r.branch_group_ids.length ? { requires: and(...r.branch_group_ids.map((g) => ({ branch_group: g, decided: true }))), show_locked: true } : {}),
      goto: { node: firstFight ? `fight_${firstFight}` : afterFights },
    });
    nodes.push({ id: hub, kind: "choice", speaker: "narrator", text: `What do you do at ${nameOf(ctx, loc)}?`, choices });
    nodes.push(...tail);

    r.encounter_ids.forEach((eid, i) => {
      const after = r.encounter_ids[i + 1] ? `fight_${r.encounter_ids[i + 1]}` : afterFights;
      const enc = ctx.canon.get("encounters", eid);
      const p = enc?.path;
      if (p && p !== "neutral") {
        // Path-locked fight: players on other paths skip straight past it.
        const when: Condition = r.path_branches[p] ? { branch: r.path_branches[p]! } : { path: p };
        nodes.push({ id: `fight_${eid}`, kind: "switch", cases: [{ when, goto: { node: `start_${eid}` } }], next: { node: after } });
        nodes.push({ id: `start_${eid}`, kind: "encounter", encounter_id: eid });
      } else {
        nodes.push({ id: `fight_${eid}`, kind: "encounter", encounter_id: eid });
      }
      nodes.push({ id: `${eid}_won`, kind: "line", speaker: "narrator", text: "The last of them falls. The room breathes again.", next: { node: after } });
      nodes.push({ id: `${eid}_lost`, kind: "line", speaker: "narrator", text: enc?.tutorial ? "You wake to a healer's hands — the fight was lost, but not your life." : "You come to, bruised and robbed of your pride.", effects: [{ op: "hp", target: "party", amount: "1d8", kind: "heal" }], next: { node: after } });
    });

    if (beat.moral) {
      const md: MoralDie = {
        ...(beat.moral.die ? { die: beat.moral.die } : {}),
        weights: beat.moral.weights ?? DEFAULT_MORAL_WEIGHTS,
        table: checkMoralTable(ctx)
          .filter((row) => row.check === "success")
          .map((row) => ({ moral: row.moral, text: row.text, effects: row.effects, goto: { scene: slot.id, node: `moral_${row.moral}` } })),
      };
      nodes.push({ id: "moral_roll", kind: "moral", moral_die: md, next: { node: "outro" } });
      for (const res of ["good", "grey", "evil"] as const) {
        nodes.push({ id: `moral_${res}`, kind: "line", speaker: "narrator", text: md.table.find((x) => x.moral === res)?.text ?? "…", next: { node: "outro" } });
      }
    }

    const outroEffects: Effect[] = [{ op: "flag", flag: r.done_flag, value: true }, ...beat.flags.map((f): Effect => ({ op: "flag", flag: f, value: true }))];
    nodes.push(r.final
      ? { id: "outro", kind: "end", text: "For now, this part of the story rests.", effects: outroEffects }
      : {
        id: "outro", kind: "line", speaker: "narrator",
        text: r.next_scene_id ? "You gather yourself; there is more to do tonight." : "That thread is tied off, for now.",
        effects: outroEffects,
        next: { end: true },
      });

    const pathGate: Condition | undefined = r.path && r.path !== "neutral"
      ? (r.path_branches[r.path] ? { branch: r.path_branches[r.path]! } : { path: r.path as "heroic" | "evil" })
      : undefined;
    const trigger: Scene["trigger"] = r.unlock_flag || pathGate
      ? { type: "enter", requires: and(r.unlock_flag ? { flag: r.unlock_flag, eq: true } : undefined, pathGate, { flag: r.done_flag, eq: false }), once: true }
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
