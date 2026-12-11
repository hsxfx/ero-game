class_name Effects
extends RefCounted
## Applies pack-declared effects and evaluates pack-declared requirements.
## The effect/requirement vocabulary is defined in packs/schema/content-pack.schema.json.

const STATS := ["charm", "stamina", "stamina_max", "hp", "max_hp", "temp_hp"]


static func targets(state: GameState, target: String) -> Array:
	match target:
		"", "pc":
			return [state.pc()]
		"party":
			return state.party()
		"companions":
			return state.companions()
	var c := state.creature(target)
	return [c] if c != null else []


static func get_stat(c: Creature, stat: String) -> int:
	match stat:
		"charm": return c.charm
		"stamina": return c.stamina
		"stamina_max": return c.stamina_max
		"hp": return c.hp
		"max_hp": return c.max_hp
		"temp_hp": return c.temp_hp
		"level": return c.level
		"charm_bonus": return c.charm_bonus()
	if stat in Srd.ABILITIES:
		return int(c.abilities[stat])
	return 0


static func _set_stat(c: Creature, stat: String, v: int) -> void:
	match stat:
		"charm": c.charm = maxi(v, 0)
		"stamina": c.stamina = clampi(v, 0, c.stamina_max)
		"stamina_max":
			c.stamina_max = maxi(v, 1)
			c.stamina = mini(c.stamina, c.stamina_max)
		"hp":
			if v > c.hp:
				c.heal(v - c.hp)
			else:
				c.hp = maxi(v, 0)
		"max_hp":
			c.max_hp = maxi(v, 1)
			c.hp = mini(c.hp, c.max_hp)
		"temp_hp": c.temp_hp = maxi(v, c.temp_hp)


## Applies a list of effects; returns human-readable lines for the UI log.
static func apply_all(state: GameState, effects: Array, dice: Dice) -> Array[String]:
	var out: Array[String] = []
	for e in effects:
		var line := apply(state, e, dice)
		if line != "":
			out.append(line)
	state.changed.emit()
	return out


static func apply(state: GameState, e: Dictionary, dice: Dice) -> String:
	var kind := str(e.get("kind", ""))
	var tgt := str(e.get("target", "pc"))
	match kind:
		"stat":
			var stat := str(e.stat)
			var lines: Array = []
			for c in targets(state, tgt):
				var before := get_stat(c, stat)
				if e.has("set"):
					_set_stat(c, stat, int(e.set))
				else:
					var delta := int(e.get("delta", 0))
					if e.has("dice"):
						delta += dice.roll(str(e.dice)).total * (-1 if e.get("negative", false) else 1)
					_set_stat(c, stat, before + delta)
				var after := get_stat(c, stat)
				lines.append("%s %s %s (%d → %d)" % [c.name, stat.replace("_", " "), Srd.fmt_mod(after - before), before, after])
			return "; ".join(lines)
		"ability":
			var lines2: Array = []
			for c in targets(state, tgt):
				var ab := str(e.ability)
				c.abilities[ab] = clampi(int(c.abilities[ab]) + int(e.get("delta", 0)), 1, 30)
				lines2.append("%s %s %s" % [c.name, ab.to_upper(), Srd.fmt_mod(int(e.get("delta", 0)))])
			return "; ".join(lines2)
		"modifier":
			var m: Dictionary = e.get("modifier", {}).duplicate(true)
			if m.is_empty():
				for k in ["id", "key", "value", "mode", "duration", "label", "uses", "source"]:
					if e.has(k):
						m[k] = e[k]
			if not m.has("duration"):
				m.duration = "long_rest"
			var names: Array = []
			for c in targets(state, tgt):
				c.add_modifier(m)
				names.append(c.name)
			var amount := str(m.get("mode", Srd.fmt_mod(int(m.get("value", 0)))))
			return "%s gains %s (%s %s, until %s)" % [", ".join(names), m.get("label", m.get("key", "")), amount, m.get("key", ""), str(m.duration).replace("_", " ")]
		"remove_modifier":
			for c in targets(state, tgt):
				c.remove_modifier(str(e.id))
			return ""
		"condition":
			for c in targets(state, tgt):
				if e.get("remove", false):
					c.remove_condition(str(e.condition))
				else:
					c.add_condition(str(e.condition))
			state.mark_rules(["conditions"])
			return "%s: %s %s" % [tgt, "removes" if e.get("remove", false) else "gains", e.condition]
		"heal":
			var lines3: Array = []
			for c in targets(state, tgt):
				var amt: int = c.heal(dice.roll(str(e.get("dice", "1d4"))).total)
				lines3.append("%s heals %d" % [c.name, amt])
			return "; ".join(lines3)
		"damage":
			var lines4: Array = []
			for c in targets(state, tgt):
				var amt: int = c.take_damage(dice.roll(str(e.get("dice", "1d4"))).total)
				lines4.append("%s takes %d damage" % [c.name, amt])
				# Story damage is never lethal: only death in combat ends the game.
				if c.dead or c.hp <= 0:
					c.dead = false
					c.remove_condition("unconscious")
					c.hp = 1
					c.death_failures = 0
					c.death_successes = 0
					lines4.append("%s collapses, then comes to (1 HP)" % c.name)
			return "; ".join(lines4)
		"injury":
			var label := str(e.get("label", "Injured"))
			var pen := -absi(int(e.get("value", 1)))
			var who: Array = []
			for c in targets(state, tgt):
				for key in ["check.all", "attack"]:
					c.add_modifier({"id": "injury_" + key, "key": key, "value": pen, "duration": str(e.get("duration", "long_rest")), "label": label, "source": "injury"})
				who.append(c.name)
			state.mark_rules(["house_defeat"])
			return "%s: %s (%s to checks and attacks until %s)" % [", ".join(who), label, Srd.fmt_mod(pen), str(e.get("duration", "long_rest")).replace("_", " ")]
		"flag":
			if e.has("add"):
				state.flags[str(e.flag)] = flag_number(state, str(e.flag)) + int(e.add)
			else:
				state.flags[str(e.flag)] = e.get("value", true)
			return ""
		"relationship":
			var npc := str(e.npc)
			state.relationships[npc] = int(state.relationships.get(npc, 0)) + int(e.get("delta", 0))
			var nm = state.pack.character(npc).get("name", npc)
			return "%s affinity %s (now %d)" % [nm, Srd.fmt_mod(int(e.get("delta", 0))), state.relationships[npc]]
		"item":
			var item := str(e.item)
			var n := int(e.get("count", 1))
			state.inventory[item] = maxi(int(state.inventory.get(item, 0)) + n, 0)
			var iname = state.pack.item(item).get("name", item)
			return ("Received %s ×%d" if n >= 0 else "Lost %s ×%d") % [iname, absi(n)]
		"gold":
			state.gold = maxi(state.gold + int(e.get("delta", 0)), 0)
			return "Gold %s" % Srd.fmt_mod(int(e.get("delta", 0)))
		"xp":
			state.gain_xp(int(e.get("amount", 0)))
			return "+%d XP" % int(e.get("amount", 0))
		"recruit":
			state.recruit(str(e.companion))
			return "%s joins the party." % state.pack.character(str(e.companion)).get("name", e.companion)
		"dismiss":
			state.dismiss(str(e.companion))
			return "%s leaves the party." % state.pack.character(str(e.companion)).get("name", e.companion)
		"rest":
			if str(e.get("type", "long")) == "short":
				state.short_rest()
				return "Short rest taken."
			state.long_rest()
			return "Long rest taken: HP and stamina restored."
		"alignment":
			var axis := str(e.get("axis", "good_evil"))
			var before_name := state.alignment_name()
			state.change_alignment(axis, int(e.get("delta", 0)))
			state.mark_rules(["house_morality"])
			var label := str({"good_evil": "Good/Evil", "law_chaos": "Law/Chaos"}.get(axis, axis))
			var after_name := state.alignment_name()
			return "%s %s (%s%s)" % [label, Srd.fmt_mod(int(e.get("delta", 0))), after_name, "" if before_name == after_name else ", was " + before_name]
		"reputation":
			var fac := str(e.faction)
			var tier_before := Morality.rep_tier(int(state.reputation.get(fac, 0)))
			state.change_reputation(fac, int(e.get("delta", 0)))
			state.mark_rules(["house_reputation"])
			var rep := int(state.reputation[fac])
			var fname = state.pack.faction(fac).get("name", fac)
			var tier := Morality.rep_tier(rep)
			return "%s reputation %s (%d, %s%s)" % [fname, Srd.fmt_mod(int(e.get("delta", 0))), rep, tier, "" if tier == tier_before else ", was " + tier_before]
		"exclusive":
			state.exclusive[str(e.group)] = str(e.get("choice", "locked"))
			return ""
		"journal":
			state.add_journal(str(e.text))
			return ""
		"if":
			var branch: Array = e.get("then", []) if check_all(state, e.get("requires", [])) else e.get("else", [])
			var sub: Array = []
			for x in branch:
				var l := apply(state, x, dice)
				if l != "":
					sub.append(l)
			return "; ".join(sub)
	push_warning("Unknown effect kind: %s" % kind)
	return ""


## Flags double as counters: unset / false read as 0, true as 1.
static func flag_number(state: GameState, flag: String) -> int:
	var v = state.flags.get(flag, 0)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
		return int(v)
	return 0


static func _cmp(op: String, a, b) -> bool:
	match op:
		">": return a > b
		"<=": return a <= b
		"<": return a < b
		"==": return a == b
		"!=": return a != b
	return a >= b


static func check_all(state: GameState, reqs: Array) -> bool:
	for r in reqs:
		if not check(state, r):
			return false
	return true


static func check(state: GameState, r: Dictionary) -> bool:
	match str(r.get("kind", "")):
		"flag":
			if r.has("op"):
				var v = state.flags.get(str(r.flag), 0)
				if not typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
					return false
				return _cmp(str(r.op), int(v), int(r.get("value", 0)))
			return state.flags.get(str(r.flag), false) == r.get("value", true)
		"not_flag":
			return not state.flags.get(str(r.flag), false)
		"stat":
			var cs := targets(state, str(r.get("target", "pc")))
			if cs.is_empty():
				return false
			return _cmp(str(r.get("op", ">=")), get_stat(cs[0], str(r.stat)), int(r.value))
		"relationship":
			return _cmp(str(r.get("op", ">=")), int(state.relationships.get(str(r.npc), 0)), int(r.value))
		"item":
			return int(state.inventory.get(str(r.item), 0)) >= int(r.get("count", 1))
		"gold":
			return state.gold >= int(r.get("value", 0))
		"in_party":
			return str(r.companion) in state.party_ids
		"not_in_party":
			return not (str(r.companion) in state.party_ids)
		"seen":
			return state.seen_nodes.has(str(r.node))
		"alignment":
			return _cmp(str(r.get("op", ">=")), int(state.alignment.get(str(r.get("axis", "good_evil")), 0)), int(r.value))
		"reputation":
			return _cmp(str(r.get("op", ">=")), int(state.reputation.get(str(r.faction), 0)), int(r.value))
		"exclusive_open":
			return not state.exclusive.has(str(r.group))
		"exclusive_is":
			return str(state.exclusive.get(str(r.group), "")) == str(r.choice)
		"any":
			for sub in r.get("of", []):
				if check(state, sub):
					return true
			return false
		"not":
			return not check(state, r.get("of", {}))
	push_warning("Unknown requirement kind: %s" % r.get("kind", ""))
	return false
