class_name SpellBook
extends RefCounted
## SRD 5.1 spells from res://data/srd/spells.json, exposed as creature features.
##
## A pack character lists `spells: ["cure_wounds", ...]` plus `spellcasting_ability`;
## Creature.from_dict turns each into a feature whose `type` the combat engine and
## CompanionAI already understand (heal / save_attack) or the spell-only types
## spell_attack / auto_damage / buff / save_condition.

const PATH := "res://data/srd/spells.json"
const TYPE_FOR_EFFECT := {
	"heal": "heal", "save_damage": "save_attack", "attack": "spell_attack",
	"auto_damage": "auto_damage", "buff": "buff", "save_condition": "save_condition",
}

static var _cache := {}


static func all() -> Dictionary:
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				for s in d.get("spells", []):
					_cache[str(s.id)] = s
	return _cache


static func get_spell(id: String) -> Dictionary:
	return all().get(id, {})


static func feature_for(id: String, ability: String) -> Dictionary:
	var s := get_spell(id)
	if s.is_empty():
		return {}
	var f: Dictionary = s.duplicate(true)
	f.erase("summary")
	f.erase("level")
	f["spell"] = id
	f["spell_level"] = int(s.level)
	f["type"] = TYPE_FOR_EFFECT.get(str(s.effect), "spell")
	f["ability"] = ability
	if int(s.level) > 0:
		f["slot_level"] = int(s.level)
	return f


## Cantrip damage dice grow at character levels 5, 11 and 17.
static func cantrip_dice(expr: String, caster_level: int) -> String:
	var p := Dice.parse(expr)
	var mult := 1 + int(caster_level >= 5) + int(caster_level >= 11) + int(caster_level >= 17)
	var out := "%dd%d" % [p.count * mult, p.sides]
	if p.bonus != 0:
		out += "%+d" % p.bonus
	return out


## Adds `extra` dice once per slot level above the spell's level ("4d6" + "1d6" x2 -> "4d6+2d6").
static func upcast_dice(base: String, extra: String, levels: int) -> String:
	if levels <= 0 or extra == "":
		return base
	var p := Dice.parse(extra)
	return "%s+%dd%d" % [base, p.count * levels, p.sides]


## The feature's effective dice for a cast at slot_level.
static func dice_for(f: Dictionary, key: String, caster_level: int, slot_level: int) -> String:
	var expr := str(f.get(key, "0"))
	if not f.has("spell"):
		return expr
	if int(f.get("spell_level", 0)) == 0 and f.get("cantrip_scaling", false):
		return cantrip_dice(expr, caster_level)
	return upcast_dice(expr, str(f.get("upcast_dice", "")), slot_level - int(f.get("spell_level", 0)))


static func target_count(f: Dictionary, slot_level: int) -> int:
	var n := int(f.get("targets", 1))
	if f.has("upcast_targets"):
		n += int(f.upcast_targets) * maxi(slot_level - int(f.get("spell_level", 0)), 0)
	return n
