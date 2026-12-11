class_name Creature
extends RefCounted
## Runtime instance of a pack character (pc / companion / npc / monster).
##
## Stat block follows SRD 5.1 conventions. `charm` and `stamina` are ero-game house
## resources (not SRD) that adult scenes feed into; see docs/runtime/rules-house.md.

const CHARM_PER_BONUS := 20
const CHARM_BONUS_CAP := 3
## Conditions that stop a creature from taking actions or reactions (SRD "Incapacitated").
const INCAPACITATING := ["incapacitated", "paralyzed", "stunned", "unconscious", "petrified"]

var id: String
var name: String
var kind: String = "npc"
var level: int = 1
var abilities := {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}
var skill_profs: Array = []
var expertise: Array = []
var save_profs: Array = []
var base_ac: int = 10
var max_hp: int = 1
var hp: int = 1
var temp_hp: int = 0
var attacks: Array = []
var features: Array = []
var feature_uses := {}
var spell_slots := {}
var spell_slots_max := {}
var combat_role: String = ""
var faction: String = "neutral"
var xp_value: int = 0
var creature_type: String = "humanoid"
var resistances: Array = []
var vulnerabilities: Array = []
var immunities: Array = []
var condition_immunities: Array = []
var spells: Array = []
var spellcasting_ability: String = ""

## Class building (see ClassSystem): levels per class, the class that receives future level-ups,
## permanently learned class skills, and how the creature's tendency is decided.
var class_levels := {}
var current_class: String = ""
var learned_skills: Array = []
var track_mode: String = "auto"
## {flag: track}: a set story flag overrides the tendency (e.g. a fallen paladin turns evil).
var track_flags := {}
## Answered level-up choices: {"class:level": skill_id} and {"<char level>": {kind: asi|feat, ...}}.
var picks_done := {}
var asi_done := {}

var charm: int = 0
var stamina: int = 10
var stamina_max: int = 10

var modifiers: Array = []
var conditions: Array = []
## condition -> {source, repeat_save, dc, conc, expires, armed}; plain conditions have no entry.
var condition_meta := {}
## Active concentration spell: {spell, name, targets, rounds}; empty when not concentrating.
var concentration := {}
var death_successes: int = 0
var death_failures: int = 0
var dead: bool = false
var stable: bool = false

var data := {}


static func from_dict(d: Dictionary) -> Creature:
	var c := Creature.new()
	c.data = d.duplicate(true)
	c.id = str(d.get("id", ""))
	c.name = str(d.get("name", c.id))
	c.kind = str(d.get("kind", "npc"))
	c.level = int(d.get("level", 1))
	var ab: Dictionary = d.get("abilities", {})
	for a in Srd.ABILITIES:
		c.abilities[a] = int(ab.get(a, 10))
	var prof: Dictionary = d.get("proficiencies", {})
	c.skill_profs = prof.get("skills", []).duplicate()
	c.expertise = prof.get("expertise", []).duplicate()
	c.save_profs = prof.get("saves", []).duplicate()
	c.base_ac = int(d.get("ac", 10))
	c.max_hp = int(d.get("hp", d.get("max_hp", 1)))
	c.hp = c.max_hp
	c.attacks = d.get("attacks", []).duplicate(true)
	c.features = d.get("features", []).duplicate(true)
	c.spellcasting_ability = str(d.get("spellcasting_ability", "wis"))
	c.spells = d.get("spells", []).duplicate()
	for sid in c.spells:
		if c.feature(str(sid)).is_empty():
			var sf := SpellBook.feature_for(str(sid), c.spellcasting_ability)
			if not sf.is_empty():
				c.features.append(sf)
	for f in c.features:
		if f.has("uses"):
			c.feature_uses[f.id] = int(f.uses)
	var slots: Dictionary = d.get("spell_slots", {})
	for k in slots:
		c.spell_slots[str(k)] = int(slots[k])
		c.spell_slots_max[str(k)] = int(slots[k])
	c.combat_role = str(d.get("combat_role", ""))
	# Combat side only; the pack's social "faction" stays in data (see Morality).
	c.faction = "party" if c.kind == "pc" else "neutral"
	c.xp_value = int(d.get("xp", 0))
	c.creature_type = str(d.get("creature_type", "beast" if c.kind == "monster" and not d.has("ancestry") else "humanoid"))
	c.resistances = d.get("resistances", []).duplicate()
	c.vulnerabilities = d.get("vulnerabilities", []).duplicate()
	c.immunities = d.get("immunities", []).duplicate()
	c.condition_immunities = d.get("condition_immunities", []).duplicate()
	var res: Dictionary = d.get("resources", {})
	c.charm = int(res.get("charm", 0))
	c.stamina_max = int(res.get("stamina_max", 10))
	c.stamina = int(res.get("stamina", c.stamina_max))
	var cls := str(d.get("class", ""))
	var lv: Dictionary = d.get("class_levels", {})
	for k in lv:
		c.class_levels[str(k)] = int(lv[k])
	if c.class_levels.is_empty() and cls != "":
		c.class_levels[cls] = c.level
	c.current_class = str(d.get("current_class", cls if cls != "" else (c.class_levels.keys()[0] if not c.class_levels.is_empty() else "")))
	c.learned_skills = d.get("learned_skills", []).duplicate()
	c.track_mode = str(d.get("alignment_track", "auto"))
	c.track_flags = d.get("track_flags", {}).duplicate()
	c.picks_done = d.get("picks_done", {}).duplicate()
	return c


func ability_mod(a: String) -> int:
	return Srd.ability_mod(int(abilities.get(a, 10)))


func prof_bonus() -> int:
	if data.has("proficiency_bonus"):
		return int(data.proficiency_bonus)
	return Srd.proficiency_bonus(level)


func is_conscious() -> bool:
	return hp > 0 and not dead


func is_party() -> bool:
	return faction == "party"


func charm_bonus() -> int:
	return clampi(charm / CHARM_PER_BONUS, 0, CHARM_BONUS_CAP)


func is_spent() -> bool:
	return stamina <= 0


func ac() -> int:
	return base_ac + modifier_total(["ac"])


# --- modifiers -------------------------------------------------------------

func add_modifier(m: Dictionary) -> void:
	var mod := m.duplicate(true)
	if not mod.has("id"):
		mod.id = "%s_%d" % [mod.get("key", "mod"), modifiers.size()]
	for i in modifiers.size():
		if modifiers[i].id == mod.id:
			modifiers[i] = mod
			return
	modifiers.append(mod)


func remove_modifier(mod_id: String) -> void:
	modifiers = modifiers.filter(func(m): return m.id != mod_id)


func _matching(keys: Array) -> Array:
	return modifiers.filter(func(m): return str(m.get("key", "")) in keys)


## Sum of numeric modifiers for the given keys. Consumes "uses"-limited modifiers when consume=true.
func modifier_total(keys: Array, consume: bool = false) -> int:
	var total := 0
	for m in _matching(keys):
		if m.has("mode"):
			continue
		total += int(m.get("value", 0))
	if consume:
		_consume(keys)
	return total


## Dice-valued modifiers (e.g. Bless: {"key": "attack", "die": "1d4"}) for the given keys.
func modifier_dice(keys: Array) -> Array:
	var out: Array = []
	for m in _matching(keys):
		if m.has("die"):
			out.append({"label": str(m.get("label", m.id)), "die": str(m.die)})
	return out


func remove_modifiers_from(source: String) -> void:
	modifiers = modifiers.filter(func(m): return str(m.get("source", "")) != source)


func modifier_breakdown(keys: Array) -> Array:
	var out: Array = []
	for m in _matching(keys):
		if m.has("mode"):
			out.append({"label": m.get("label", m.id), "mode": m.mode})
		elif int(m.get("value", 0)) != 0:
			out.append({"label": m.get("label", m.id), "value": int(m.value)})
	return out


func has_mode(keys: Array, mode: String) -> bool:
	for m in _matching(keys):
		if m.get("mode", "") == mode:
			return true
	return false


func _consume(keys: Array) -> void:
	var keep: Array = []
	for m in modifiers:
		if str(m.get("key", "")) in keys and m.has("uses"):
			m.uses = int(m.uses) - 1
			if m.uses <= 0:
				continue
		keep.append(m)
	modifiers = keep


## Drops modifiers whose duration ends at the given boundary.
## Boundaries: "encounter", "scene", "short_rest", "long_rest".
func expire(boundary: String) -> void:
	var ends := {
		"encounter": ["encounter"],
		"scene": ["scene"],
		"short_rest": ["short_rest", "encounter", "scene"],
		"long_rest": ["long_rest", "short_rest", "encounter", "scene"],
	}
	var drop: Array = ends.get(boundary, [boundary])
	modifiers = modifiers.filter(func(m): return not (str(m.get("duration", "permanent")) in drop))


# --- conditions ------------------------------------------------------------

func has_condition(c: String) -> bool:
	return c in conditions


## Returns false when the creature is immune to the condition.
func add_condition(c: String, meta: Dictionary = {}) -> bool:
	if c in condition_immunities:
		return false
	if not has_condition(c):
		conditions.append(c)
	if not meta.is_empty():
		condition_meta[c] = meta.duplicate(true)
	return true


func remove_condition(c: String) -> void:
	conditions.erase(c)
	condition_meta.erase(c)


func can_take_actions() -> bool:
	if not is_conscious():
		return false
	for c in INCAPACITATING:
		if has_condition(c):
			return false
	return true


## SRD damage resistance (half, rounded down), vulnerability (double) and immunity (none).
func adjust_damage(amount: int, damage_type: String) -> int:
	var t := damage_type.to_lower()
	if t == "":
		return amount
	if t in immunities:
		return 0
	var out := amount
	if t in resistances:
		out = floori(out / 2.0)
	if t in vulnerabilities:
		out *= 2
	return out


# --- hp --------------------------------------------------------------------

## Returns the actual damage taken after temp hp.
func take_damage(amount: int, crit: bool = false) -> int:
	if dead:
		return 0
	var dmg := maxi(amount, 0)
	var absorbed := mini(temp_hp, dmg)
	temp_hp -= absorbed
	dmg -= absorbed
	if hp <= 0 and dmg > 0 and is_party():
		death_failures += 2 if crit else 1
		stable = false
		if death_failures >= 3 or dmg >= max_hp:
			dead = true
		return dmg
	var overflow := dmg - hp
	hp = maxi(hp - dmg, 0)
	if hp == 0:
		if is_party():
			if overflow >= max_hp:
				dead = true
			else:
				add_condition("unconscious")
				death_successes = 0
				death_failures = 0
				stable = false
		else:
			dead = true
	return dmg


func heal(amount: int) -> int:
	if dead:
		return 0
	var before := hp
	hp = mini(hp + maxi(amount, 0), max_hp)
	if hp > 0:
		remove_condition("unconscious")
		death_successes = 0
		death_failures = 0
		stable = false
	return hp - before


func change_stamina(delta: int) -> void:
	stamina = clampi(stamina + delta, 0, stamina_max)


func change_charm(delta: int) -> void:
	charm = maxi(charm + delta, 0)


func short_rest() -> void:
	for f in features:
		if f.get("recharge", "") == "short_rest" and f.has("uses"):
			feature_uses[f.id] = int(f.uses)
	expire("short_rest")


func long_rest() -> void:
	hp = max_hp
	temp_hp = 0
	stamina = stamina_max
	remove_condition("unconscious")
	death_successes = 0
	death_failures = 0
	for f in features:
		if f.has("uses"):
			feature_uses[f.id] = int(f.uses)
	for k in spell_slots_max:
		spell_slots[k] = spell_slots_max[k]
	expire("long_rest")


func feature(fid: String) -> Dictionary:
	for f in features:
		if f.id == fid:
			return f
	return {}


func can_use_feature(fid: String) -> bool:
	var f := feature(fid)
	if f.is_empty():
		return false
	if f.has("slot_level"):
		return lowest_slot(int(f.slot_level)) > 0
	if f.has("uses"):
		return int(feature_uses.get(fid, 0)) > 0
	return true


## Lowest available spell slot of at least `min_level` (0 when none).
func lowest_slot(min_level: int) -> int:
	for lvl in range(maxi(min_level, 1), 10):
		if int(spell_slots.get(str(lvl), 0)) > 0:
			return lvl
	return 0


func slots_at_or_above(min_level: int) -> Array:
	var out: Array = []
	for lvl in range(maxi(min_level, 1), 10):
		if int(spell_slots.get(str(lvl), 0)) > 0:
			out.append(lvl)
	return out


## Spends the feature's resource; for slotted spells returns the slot level used.
func spend_feature(fid: String, slot_level: int = 0) -> int:
	var f := feature(fid)
	if f.has("slot_level"):
		var lvl := slot_level if slot_level >= int(f.slot_level) and int(spell_slots.get(str(slot_level), 0)) > 0 else lowest_slot(int(f.slot_level))
		if lvl > 0:
			spell_slots[str(lvl)] = int(spell_slots[str(lvl)]) - 1
		return lvl
	elif f.has("uses"):
		feature_uses[fid] = maxi(int(feature_uses.get(fid, 0)) - 1, 0)
	return 0


func spell_save_dc(ability: String) -> int:
	return 8 + prof_bonus() + ability_mod(ability) + modifier_total(["spell_dc"])


# --- persistence -----------------------------------------------------------

func to_save() -> Dictionary:
	return {
		"id": id, "hp": hp, "temp_hp": temp_hp, "level": level,
		"charm": charm, "stamina": stamina, "stamina_max": stamina_max,
		"modifiers": modifiers.duplicate(true), "conditions": conditions.duplicate(),
		"feature_uses": feature_uses.duplicate(), "spell_slots": spell_slots.duplicate(),
		"dead": dead, "abilities": abilities.duplicate(), "max_hp": max_hp,
		"class_levels": class_levels.duplicate(), "current_class": current_class, "learned_skills": learned_skills.duplicate(),
		"picks_done": picks_done.duplicate(), "asi_done": asi_done.duplicate(true),
	}


func load_save(s: Dictionary) -> void:
	hp = int(s.get("hp", hp))
	temp_hp = int(s.get("temp_hp", 0))
	level = int(s.get("level", level))
	max_hp = int(s.get("max_hp", max_hp))
	charm = int(s.get("charm", charm))
	stamina = int(s.get("stamina", stamina))
	stamina_max = int(s.get("stamina_max", stamina_max))
	modifiers = s.get("modifiers", []).duplicate(true)
	conditions = s.get("conditions", []).duplicate()
	for k in s.get("feature_uses", {}):
		feature_uses[k] = int(s.feature_uses[k])
	for k in s.get("spell_slots", {}):
		spell_slots[k] = int(s.spell_slots[k])
	dead = bool(s.get("dead", false))
	var ab: Dictionary = s.get("abilities", {})
	for a in ab:
		abilities[a] = int(ab[a])
	if s.has("class_levels"):
		class_levels = {}
		for k in s.class_levels:
			class_levels[str(k)] = int(s.class_levels[k])
		current_class = str(s.get("current_class", current_class))
	if s.has("learned_skills"):
		var saved: Array = s.learned_skills.map(func(x): return str(x))
		for sid in learned_skills:
			if not (sid in saved):
				saved.append(sid)
		learned_skills = saved
	for k in s.get("picks_done", {}):
		picks_done[str(k)] = str(s.picks_done[k])
	for k in s.get("asi_done", {}):
		asi_done[str(k)] = s.asi_done[k].duplicate(true)
