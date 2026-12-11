class_name Creature
extends RefCounted
## Runtime instance of a pack character (pc / companion / npc / monster).
##
## Stat block follows SRD 5.1 conventions. `charm` and `stamina` are ero-game house
## resources (not SRD) that adult scenes feed into; see docs/runtime/rules-house.md.

const CHARM_PER_BONUS := 20
const CHARM_BONUS_CAP := 3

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

var charm: int = 0
var stamina: int = 10
var stamina_max: int = 10

var modifiers: Array = []
var conditions: Array = []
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
	var res: Dictionary = d.get("resources", {})
	c.charm = int(res.get("charm", 0))
	c.stamina_max = int(res.get("stamina_max", 10))
	c.stamina = int(res.get("stamina", c.stamina_max))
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


func add_condition(c: String) -> void:
	if not has_condition(c):
		conditions.append(c)


func remove_condition(c: String) -> void:
	conditions.erase(c)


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
		return int(spell_slots.get(str(f.slot_level), 0)) > 0
	if f.has("uses"):
		return int(feature_uses.get(fid, 0)) > 0
	return true


func spend_feature(fid: String) -> void:
	var f := feature(fid)
	if f.has("slot_level"):
		var k := str(f.slot_level)
		spell_slots[k] = maxi(int(spell_slots.get(k, 0)) - 1, 0)
	elif f.has("uses"):
		feature_uses[fid] = maxi(int(feature_uses.get(fid, 0)) - 1, 0)


func spell_save_dc(ability: String) -> int:
	return 8 + prof_bonus() + ability_mod(ability)


# --- persistence -----------------------------------------------------------

func to_save() -> Dictionary:
	return {
		"id": id, "hp": hp, "temp_hp": temp_hp, "level": level,
		"charm": charm, "stamina": stamina, "stamina_max": stamina_max,
		"modifiers": modifiers.duplicate(true), "conditions": conditions.duplicate(),
		"feature_uses": feature_uses.duplicate(), "spell_slots": spell_slots.duplicate(),
		"dead": dead, "abilities": abilities.duplicate(), "max_hp": max_hp,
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
