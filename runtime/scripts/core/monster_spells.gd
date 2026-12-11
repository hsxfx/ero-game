class_name MonsterSpells
extends RefCounted
## Spell choices for hostile casters: heal the badly hurt, open with buffs, aim condition spells
## at the foe that is most dangerous and most likely to fail, and keep slots for targets worth them.

const SPELL_TYPES := ["spell_attack", "save_attack", "save_condition", "heal", "buff", "auto_damage"]


static func is_caster(c: Creature) -> bool:
	for f in c.features:
		if f.has("slot_level") or str(f.get("type", "")) in SPELL_TYPES:
			return true
	return false


## Usable feature of `type` that fits the remaining action economy (bonus-action versions first).
static func feature_of(cb: Combat, c: Creature, type: String) -> Dictionary:
	var best := {}
	for f in c.features:
		if str(f.get("type", "")) != type or not c.can_use_feature(f.id):
			continue
		if not cb.can_act(str(f.get("action", "action"))):
			continue
		if best.is_empty() or (str(f.get("action", "")) == "bonus" and str(best.get("action", "")) != "bonus"):
			best = f
	return best


## Chance `t` fails a save of `ability` against `dc`, counting cover on DEX saves.
static func fail_chance(cb: Combat, t: Creature, ability: String, dc: int) -> float:
	var sb: int = RulesChecks.save_bonus(t, ability).total
	if ability == "dex":
		sb += cb.cover_bonus(t)
	return clampf((dc - sb - 1) / 20.0, 0.05, 0.95)


## Best victim for a condition spell (threat × fail chance, concentrating casters favoured),
## or null when nobody is a sensible target.
static func control_target(cb: Combat, c: Creature, f: Dictionary, targets: Array) -> Creature:
	var cond := str(f.get("condition", ""))
	var dc := c.spell_save_dc(str(f.get("ability", "wis")))
	var best: Creature = null
	var best_score := 0.0
	for o in targets:
		if not o.is_conscious() or o.has_condition(cond) or cond in o.condition_immunities:
			continue
		if f.has("creature_type") and o.creature_type != str(f.creature_type):
			continue
		var score := (CompanionAI.threat_of(cb, o) + 1.0) * fail_chance(cb, o, str(f.get("save", "wis")), dc)
		if not o.concentration.is_empty():
			score *= 1.5
		if score > best_score:
			best_score = score
			best = o
	return best if best_score >= 0.5 else null


## Leveled slots are not spent on a target the weapon alone will probably finish.
static func worth_a_slot(cb: Combat, c: Creature, t: Creature) -> bool:
	var plain := CompanionAI.best_offense(cb, c, t, false)
	return float(t.hp) > float(plain.ev) * 1.5
