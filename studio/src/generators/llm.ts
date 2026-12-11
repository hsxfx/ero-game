import { ITEM_DEF } from "../ir/schema";
import type { InjectedContext, SlotGenerator, SlotKind, SlotResult, SlotSpec } from "./contracts";
import { SLOT_TABLE } from "./contracts";
import { extractJson } from "../llm/json";
import { contextBlock, languageGuide, rulesBlock, styleBlock } from "../llm/rules";
import type { LlmClient } from "../llm/types";

export type { LlmClient, LlmRequest } from "../llm/types";

export interface Prompt {
  system: string;
  user: string;
  schema_ref: string;
}

/**
 * Build the injected prompt for one slot. Everything the model may rely on is in here:
 * story so far, fixed canon facts, forbidden claims, tone, numeric-effect rules, and the
 * exact record id + schema definition to emit. Exported so it can be snapshot-tested.
 */
export function buildPrompt(ctx: InjectedContext, slot: SlotSpec): Prompt {
  const table = SLOT_TABLE[slot.kind];
  const schema_ref = table === "art_slots" ? `packs/schema/art-slots.schema.json#/$defs/${ITEM_DEF[table]}` : `https://ero-game.local/studio-ir/${table}.schema.json#/$defs/${ITEM_DEF[table]}`;
  const c = ctx.constraints;
  const system = [
    "You write one record for an adult (18+) fantasy CRPG content pack built on 5e SRD rules.",
    "Reply with a single JSON object and nothing else. It must validate against the referenced JSON Schema.",
    languageGuide(c.language),
    rulesBlock(),
    styleBlock(c.language),
    "- Use only ids that exist in CANON or PLANNED IDS.",
    "- Adult beats must change numbers: stat or modifier effects on both outcomes.",
    "- Heroic choices raise the morality stat; evil choices lower it.",
  ].join("\n");
  const planned = Object.fromEntries(
    (["locations", "npcs", "companions", "checks", "encounters", "nsfw_beats", "scenes", "branches", "relationships", "bestiary"] as const)
      .map((t) => [t, [...ctx.canon.planned(t)]]),
  );
  const user = [
    contextBlock(ctx, slot),
    `SCHEMA: ${schema_ref}`,
    `STATS: ${c.stat_defs.map((s) => `${s.id}(${s.kind ?? "score"} ${s.min}..${s.max})`).join(", ")}`,
    c.nsfw.used_tags.length ? `ADULT TAGS ALREADY USED (prefer new ones): ${c.nsfw.used_tags.join(", ")}; MECHANICS USED: ${c.nsfw.used_mechanics.join(", ")}` : "",
    `PLANNED IDS: ${JSON.stringify(planned)}`,
    `REQUEST: ${JSON.stringify(slot.request)}`,
  ].filter(Boolean).join("\n");
  return { system, user, schema_ref };
}

export interface LlmGeneratorOptions {
  temperature?: number;
  /** Post-process the parsed object (e.g. fill derived fields) before validation. */
  postprocess?: (record: unknown, ctx: InjectedContext, slot: SlotSpec) => unknown;
}

/**
 * Wrap an LLM client as a SlotGenerator. The pipeline validates and scores whatever it
 * returns; invalid replies are recorded in the trace and the stub generator is used as fallback.
 */
export function createLlmGenerator<K extends SlotKind>(kind: K, client: LlmClient, opts: LlmGeneratorOptions = {}): SlotGenerator<K> {
  return {
    id: `llm.${client.id}.${kind}`,
    version: "0.1.0",
    kind,
    async generate(ctx, slot): Promise<SlotResult<K>> {
      const prompt = buildPrompt(ctx, slot);
      const reply = await client.complete({
        ...prompt, key: `record:${slot.key}#${ctx.candidate}`, seed: Math.floor(ctx.rng.next() * 2 ** 31), temperature: opts.temperature ?? 0.8,
      });
      let record = extractJson(reply);
      if (opts.postprocess) record = opts.postprocess(record, ctx, slot);
      return { record: record as SlotResult<K>["record"], notes: [`llm reply ${reply.length} chars`] };
    },
  };
}
