class_name Srd
extends RefCounted
## 5e SRD 5.1 (CC-BY-4.0) core constants and formulas. See ATTRIBUTION.md.

const ABILITIES: Array[String] = ["str", "dex", "con", "int", "wis", "cha"]

const ABILITY_NAMES := {
	"str": "Strength", "dex": "Dexterity", "con": "Constitution",
	"int": "Intelligence", "wis": "Wisdom", "cha": "Charisma",
}

const SKILLS := {
	"acrobatics": "dex", "animal_handling": "wis", "arcana": "int",
	"athletics": "str", "deception": "cha", "history": "int",
	"insight": "wis", "intimidation": "cha", "investigation": "int",
	"medicine": "wis", "nature": "int", "perception": "wis",
	"performance": "cha", "persuasion": "cha", "religion": "int",
	"sleight_of_hand": "dex", "stealth": "dex", "survival": "wis",
}

## SRD "Typical Difficulty Classes".
const DC_TABLE := {
	"very_easy": 5, "easy": 10, "medium": 15, "hard": 20,
	"very_hard": 25, "nearly_impossible": 30,
}

const CONDITIONS: Array[String] = [
	"blinded", "charmed", "deafened", "frightened", "grappled",
	"incapacitated", "invisible", "paralyzed", "petrified", "poisoned",
	"prone", "restrained", "stunned", "unconscious",
]

## XP thresholds by character level (SRD "Character Advancement").
const XP_BY_LEVEL: Array[int] = [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000,
	85000, 100000, 120000, 140000, 165000, 195000, 225000, 265000, 305000, 355000]


static func ability_mod(score: int) -> int:
	return floori((score - 10) / 2.0)


static func proficiency_bonus(level: int) -> int:
	return 2 + floori((clampi(level, 1, 20) - 1) / 4.0)


static func skill_ability(skill: String) -> String:
	return SKILLS.get(skill, "")


static func level_for_xp(xp: int) -> int:
	var lvl := 1
	for i in XP_BY_LEVEL.size():
		if xp >= XP_BY_LEVEL[i]:
			lvl = i + 1
	return lvl


static func resolve_dc(value) -> int:
	if typeof(value) == TYPE_STRING:
		return int(DC_TABLE.get(value, 10))
	return int(value)


static func fmt_mod(v: int) -> String:
	return ("+%d" % v) if v >= 0 else str(v)
