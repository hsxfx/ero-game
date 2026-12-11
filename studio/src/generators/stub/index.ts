import type { GeneratorRegistry } from "../contracts";
import { stubCompanion, stubNpc } from "./characters";
import { stubBranch, stubCheck, stubEncounter, stubNsfwBeat } from "./mechanics";
import { stubScene } from "./scene";
import { stubArtSlot, stubCreature, stubLocation } from "./world";

/** Deterministic template generators. Every slot kind has one; they double as fallbacks. */
export function createStubRegistry(): GeneratorRegistry {
  return {
    location: stubLocation,
    npc: stubNpc,
    companion: stubCompanion,
    branch: stubBranch,
    creature: stubCreature,
    check: stubCheck,
    encounter: stubEncounter,
    nsfw_beat: stubNsfwBeat,
    scene: stubScene,
    art_slot: stubArtSlot,
  };
}
