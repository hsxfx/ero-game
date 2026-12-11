import { ITEM_DEF } from "../ir/schema";
import type { InjectedContext, SlotGenerator, SlotKind, SlotResult, SlotSpec } from "./contracts";
import { SLOT_TABLE } from "./contracts";

/** Minimal text-completion client. Wire any provider behind this; Studio never imports SDKs directly. */
export interface LlmClient {
  readonly id: string;
  complete(req: LlmRequest): Promise<string>;
}

export interface LlmRequest {
  system: string;
  user: string;
  /** JSON Schema `$id#/$defs/<def>` the reply must satisfy. */
  schema_ref: string;
  /** Deterministic seed derived from the slot RNG; clients that support seeding should pass it on. */
  seed: number;
  temperature: number;
}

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
    "Hard rules:",
    "- Every character is an adult (age >= 18 and adult: true). Never describe anyone as a child or childlike.",
    "- The protagonist is human or a human-looking tiefling bloodline and always looks fully human.",
    "- Use only ids that exist in CANON or PLANNED IDS. Do not rename or re-describe canon characters.",
    "- Adult beats must change numbers: stat (charm, stamina, good_evil, law_chaos, reputation) or modifier effects on both outcomes.",
    "- Every adult beat is between consenting adults (consent: true). Never write non-consensual, coerced, drugged, captive or unconscious scenarios.",
    "- Evil paths use non-sexual villainy, or framing \"dark\": consensual but morally dark play (manipulation, corruption, power play, sex-for-leverage) that lowers good_evil and the victims_faction reputation.",
    "- Heroic choices raise the morality stat; evil choices lower it.",
    "- No official D&D or Pathfinder setting names, characters or places.",
  ].join("\n");
  const planned = Object.fromEntries(
    (["locations", "npcs", "companions", "checks", "encounters", "nsfw_beats", "scenes", "branches", "relationships", "bestiary"] as const)
      .map((t) => [t, [...ctx.canon.planned(t)]]),
  );
  const user = [
    `SLOT: ${slot.kind} → table "${table}", id "${slot.id}"${slot.beat_id ? `, beat "${slot.beat_id}"` : ""}`,
    `SCHEMA: ${schema_ref}`,
    `LANGUAGE: ${c.language}; TONE: ${[...c.tone, ...(ctx.beat?.tone ?? [])].join(", ") || "unspecified"}`,
    `LEVEL: ${c.level}; PARTY SIZE: ${c.party_size}`,
    `STATS: ${c.stat_defs.map((s) => `${s.id}(${s.kind ?? "score"} ${s.min}..${s.max})`).join(", ")}`,
    `MORALITY AXIS: ${c.morality.axis_stat}; FACTIONS: ${c.morality.factions.map((f) => `${f.id}→${f.reputation_stat}${c.morality.favours[f.id] ? ` favours ${c.morality.favours[f.id]}` : ""}`).join(", ") || "none"}`,
    `STORY SO FAR: ${ctx.story_so_far || "(start of chapter)"}`,
    ctx.beat ? `THIS BEAT: [${ctx.beat.kind}${ctx.beat.path ? `/${ctx.beat.path}` : ""}] ${ctx.beat.title} — ${ctx.beat.summary}` : "",
    `CANON FACTS (do not contradict):\n${c.facts.map((f) => `- ${f}`).join("\n") || "- none yet"}`,
    `FORBIDDEN: ${c.forbid.join("; ")}`,
    c.nsfw.used_tags.length ? `ADULT TAGS ALREADY USED (prefer new ones): ${c.nsfw.used_tags.join(", ")}; MECHANICS USED: ${c.nsfw.used_mechanics.join(", ")}` : "",
    `PLANNED IDS: ${JSON.stringify(planned)}`,
    `REQUEST: ${JSON.stringify(slot.request)}`,
  ].filter(Boolean).join("\n");
  return { system, user, schema_ref };
}

function extractJson(text: string): unknown {
  const fenced = /```(?:json)?\s*([\s\S]*?)```/.exec(text);
  const body = fenced ? fenced[1]! : text;
  const start = body.indexOf("{");
  const end = body.lastIndexOf("}");
  if (start < 0 || end < start) throw new Error("no JSON object in reply");
  return JSON.parse(body.slice(start, end + 1));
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
      const reply = await client.complete({ ...prompt, seed: Math.floor(ctx.rng.next() * 2 ** 31), temperature: opts.temperature ?? 0.8 });
      let record = extractJson(reply);
      if (opts.postprocess) record = opts.postprocess(record, ctx, slot);
      return { record: record as SlotResult<K>["record"], notes: [`llm reply ${reply.length} chars`] };
    },
  };
}
