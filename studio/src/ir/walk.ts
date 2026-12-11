import type { Condition, Effect, Goto, MoralDie, Pack } from "./types";

export interface EffectSite {
  path: string;
  effect: Effect;
}
export interface ConditionSite {
  path: string;
  condition: Condition;
}
export interface GotoSite {
  path: string;
  goto: Goto;
  /** Scene the goto is written in, for resolving node-only targets. */
  from_scene?: string;
}

export function flattenCondition(c: Condition, path: string, out: ConditionSite[]): void {
  if ("all" in c) c.all.forEach((x, i) => flattenCondition(x, `${path}.all[${i}]`, out));
  else if ("any" in c) c.any.forEach((x, i) => flattenCondition(x, `${path}.any[${i}]`, out));
  else if ("not" in c) flattenCondition(c.not, `${path}.not`, out);
  else out.push({ path, condition: c });
}

/** Collect every effect, condition and goto in a pack with a readable path. */
export function collectSites(pack: Pack): { effects: EffectSite[]; conditions: ConditionSite[]; gotos: GotoSite[] } {
  const effects: EffectSite[] = [];
  const conditions: ConditionSite[] = [];
  const gotos: GotoSite[] = [];
  const fx = (list: Effect[] | undefined, path: string) => list?.forEach((effect, i) => effects.push({ path: `${path}[${i}]`, effect }));
  const cond = (c: Condition | undefined, path: string) => { if (c) flattenCondition(c, path, conditions); };
  const go = (g: Goto | undefined, path: string, from_scene?: string) => { if (g) gotos.push({ path, goto: g, from_scene }); };
  const t = pack.tables;
  const moral = (md: MoralDie | undefined, path: string, from_scene?: string) => {
    if (!md) return;
    md.shifts?.forEach((sh, i) => cond(sh.when, `${path}.shifts[${i}].when`));
    md.table.forEach((row, i) => {
      fx(row.effects, `${path}.table[${i}].effects`);
      go(row.goto, `${path}.table[${i}].goto`, from_scene);
    });
  };

  t.beats.forEach((b) => {
    cond(b.requires, `beats[${b.id}].requires`);
    moral(b.moral_die, `beats[${b.id}].moral_die`);
  });
  t.branches.forEach((b) => {
    cond(b.requires, `branches[${b.id}].requires`);
    fx(b.on_commit, `branches[${b.id}].on_commit`);
  });
  t.locations.forEach((l) => l.exits?.forEach((e, i) => cond(e.requires, `locations[${l.id}].exits[${i}].requires`)));
  t.companions.forEach((c) => cond(c.recruit.requires, `companions[${c.id}].recruit.requires`));
  t.checks.forEach((c) => {
    const p = `checks[${c.id}]`;
    cond(c.advantage_if, `${p}.advantage_if`);
    cond(c.disadvantage_if, `${p}.disadvantage_if`);
    cond(c.requires, `${p}.requires`);
    for (const k of ["success", "failure", "crit_success", "crit_failure"] as const) fx(c[k]?.effects, `${p}.${k}.effects`);
    moral(c.moral_die, `${p}.moral_die`);
  });
  t.encounters.forEach((e) => {
    const p = `encounters[${e.id}]`;
    cond(e.requires, `${p}.requires`);
    for (const k of ["on_victory", "on_defeat", "on_flee"] as const) {
      fx(e[k]?.effects, `${p}.${k}.effects`);
      go(e[k]?.goto, `${p}.${k}.goto`);
    }
  });
  t.nsfw_beats.forEach((n) => {
    const p = `nsfw_beats[${n.id}]`;
    cond(n.requires, `${p}.requires`);
    fx(n.costs, `${p}.costs`);
    fx(n.outcomes.success.effects, `${p}.outcomes.success.effects`);
    fx(n.outcomes.failure.effects, `${p}.outcomes.failure.effects`);
    moral(n.moral_die, `${p}.moral_die`, n.scene_id);
    n.mechanic.approaches?.forEach((a) => {
      cond(a.requires, `${p}.mechanic.approaches[${a.id}].requires`);
      fx(a.effects, `${p}.mechanic.approaches[${a.id}].effects`);
    });
  });
  t.scenes.forEach((s) => {
    const p = `scenes[${s.id}]`;
    cond(s.trigger?.requires, `${p}.trigger.requires`);
    s.nodes.forEach((n) => {
      const np = `${p}.nodes[${n.id}]`;
      fx(n.effects, `${np}.effects`);
      go(n.next, `${np}.next`, s.id);
      go(n.on_success, `${np}.on_success`, s.id);
      go(n.on_failure, `${np}.on_failure`, s.id);
      moral(n.moral_die, `${np}.moral_die`, s.id);
      n.cases?.forEach((c, i) => {
        cond(c.when, `${np}.cases[${i}].when`);
        go(c.goto, `${np}.cases[${i}].goto`, s.id);
      });
      n.choices?.forEach((c) => {
        const cp = `${np}.choices[${c.id}]`;
        cond(c.requires, `${cp}.requires`);
        fx(c.effects, `${cp}.effects`);
        go(c.goto, `${cp}.goto`, s.id);
        go(c.on_success, `${cp}.on_success`, s.id);
        go(c.on_failure, `${cp}.on_failure`, s.id);
      });
    });
  });
  return { effects, conditions, gotos };
}
