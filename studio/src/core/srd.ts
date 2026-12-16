// Numeric rules tables from the 5e System Reference Document 5.1 (CC-BY-4.0).
// See ATTRIBUTION-SRD.md at the repo root.
import type { Ability, CR, Difficulty, Skill, SrdClass } from "../ir/types";

export const SRD_CLASSES: readonly SrdClass[] = ["barbarian", "bard", "cleric", "druid", "fighter", "monk", "paladin", "ranger", "rogue", "sorcerer", "warlock", "wizard"];

export const ABILITIES: readonly Ability[] = ["str", "dex", "con", "int", "wis", "cha"];

export const SKILL_ABILITY: Record<Skill, Ability> = {
  acrobatics: "dex", animal_handling: "wis", arcana: "int", athletics: "str",
  deception: "cha", history: "int", insight: "wis", intimidation: "cha",
  investigation: "int", medicine: "wis", nature: "int", perception: "wis",
  performance: "cha", persuasion: "cha", religion: "int", sleight_of_hand: "dex",
  stealth: "dex", survival: "wis",
};

export const SKILLS = Object.keys(SKILL_ABILITY) as Skill[];

export function abilityMod(score: number): number {
  return Math.floor((score - 10) / 2);
}

export function proficiencyBonus(level: number): number {
  return 2 + Math.floor((Math.max(1, level) - 1) / 4);
}

/** Typical DCs (SRD "Typical Difficulty Classes"). Scene checks add a +10 story floor at runtime. */
export const DC = { very_easy: 5, easy: 10, medium: 15, hard: 20, very_hard: 25, nearly_impossible: 30 } as const;

/** XP thresholds per character, by level (SRD encounter building). */
export const XP_THRESHOLDS: Record<number, Record<Difficulty, number>> = {
  1: { easy: 25, medium: 50, hard: 75, deadly: 100 },
  2: { easy: 50, medium: 100, hard: 150, deadly: 200 },
  3: { easy: 75, medium: 150, hard: 225, deadly: 400 },
  4: { easy: 125, medium: 250, hard: 375, deadly: 500 },
  5: { easy: 250, medium: 500, hard: 750, deadly: 1100 },
  6: { easy: 300, medium: 600, hard: 900, deadly: 1400 },
  7: { easy: 350, medium: 750, hard: 1100, deadly: 1700 },
  8: { easy: 450, medium: 900, hard: 1400, deadly: 2100 },
  9: { easy: 550, medium: 1100, hard: 1600, deadly: 2400 },
  10: { easy: 600, medium: 1200, hard: 1900, deadly: 2800 },
};

export const CR_XP: Record<CR, number> = {
  "0": 10, "1/8": 25, "1/4": 50, "1/2": 100, "1": 200, "2": 450, "3": 700,
  "4": 1100, "5": 1800, "6": 2300, "7": 2900, "8": 3900, "9": 5000, "10": 5900,
};

/** Encounter multiplier by number of monsters (SRD). */
export function groupMultiplier(monsters: number, partySize: number): number {
  const steps = [0.5, 1, 1.5, 2, 2.5, 3, 4, 5];
  let idx: number;
  if (monsters <= 1) idx = 1;
  else if (monsters === 2) idx = 2;
  else if (monsters <= 6) idx = 3;
  else if (monsters <= 10) idx = 4;
  else if (monsters <= 14) idx = 5;
  else idx = 6;
  // Parties of 1–2 use the next multiplier up; 6+ the next one down.
  if (partySize < 3) idx += 1;
  else if (partySize >= 6) idx -= 1;
  return steps[idx] as number;
}

export function partyThreshold(size: number, level: number, difficulty: Difficulty): number {
  const row = XP_THRESHOLDS[Math.min(10, Math.max(1, level))] as Record<Difficulty, number>;
  return row[difficulty] * size;
}

export function adjustedXp(enemies: { xp: number; count: number }[], partySize: number): { raw: number; multiplier: number; adjusted: number } {
  const raw = enemies.reduce((s, e) => s + e.xp * e.count, 0);
  const n = enemies.reduce((s, e) => s + e.count, 0);
  const multiplier = groupMultiplier(n, partySize);
  return { raw, multiplier, adjusted: Math.round(raw * multiplier) };
}

/** Which difficulty band an adjusted XP falls into for a party. */
export function difficultyOf(adjusted: number, size: number, level: number): Difficulty | "trivial" {
  const bands: Difficulty[] = ["deadly", "hard", "medium", "easy"];
  for (const b of bands) if (adjusted >= partyThreshold(size, level, b)) return b;
  return "trivial";
}
