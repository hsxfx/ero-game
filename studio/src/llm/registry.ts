import { createCharacterGenerator } from "../generators/character";
import type { GeneratorRegistry, SlotGenerator, SlotKind } from "../generators/contracts";
import { createStubRegistry } from "../generators/stub";
import { createWriterGenerator } from "../generators/writer";
import type { LlmClient } from "./types";

/** Slot kinds the model writes by default. Encounters, creatures and art slots stay rules-only. */
export const LLM_KINDS: readonly SlotKind[] = ["location", "npc", "companion", "branch", "check", "nsfw_beat", "scene"];

/** Generator overrides for runPipeline: character generators for cast, the writer for prose slots. */
export function createLlmGenerators(client: LlmClient, kinds: readonly SlotKind[] = LLM_KINDS): Partial<GeneratorRegistry> {
  const stubs = createStubRegistry();
  const out: Partial<Record<SlotKind, SlotGenerator>> = {};
  for (const k of kinds) {
    if (k === "npc" || k === "companion") out[k] = createCharacterGenerator(stubs[k] as SlotGenerator<typeof k>, client) as SlotGenerator;
    else if (k !== "art_slot" && k !== "encounter" && k !== "creature") out[k] = createWriterGenerator(stubs[k] as SlotGenerator, client) as SlotGenerator;
  }
  return out as Partial<GeneratorRegistry>;
}
