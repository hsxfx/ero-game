class_name Combat
extends RefCounted
## Turn-based SRD 5.1 combat (theatre of the mind; no grid yet).
##
## Each turn a creature has one action and one bonus action. The player drives
## only the PC; companions act through CompanionAI according to their follow mode;
## monsters use a simple threat heuristic.

signal changed
signal finished(outcome: String)

const MODES := ["follow", "attack", "defend"]

var dice: Dice
var combatants: Array = []
var order: Array = []
var initiative := {}
var turn_index := -1
var round_num := 0
var action_used := false
var bonus_used := false
var reaction_ready := {}
var guardian_of := {}
var last_target_of := {}
var last_attacker_of := {}
var companion_modes := {}
var inventory := {}
var item_defs := {}
var outcome := ""
var combat_log: Array[String] = []
var events: Array = []
var rule_refs := {}
var encounter := {}


func _init(p_dice: Dice) -> void:
	dice = p_dice


func setup(party: Array, enemies: Array, p_encounter: Dictionary = {}) -> void:
	encounter = p_encounter
	combatants = []
	for c in party:
		c.faction = "party"
		combatants.append(c)
	for e in enemies:
		e.faction = "hostile"
		combatants.append(e)
	for c in combatants:
		c.remove_condition("dodging")


func by_id(cid: String) -> Creature:
	for c in combatants:
		if c.id == cid:
			return c
	return null


func pc() -> Creature:
	for c in combatants:
		if c.kind == "pc":
			return c
	return null


func party() -> Array:
	return combatants.filter(func(c): return c.is_party())


func enemies() -> Array:
	return combatants.filter(func(c): return not c.is_party())


func living(list: Array) -> Array:
	return list.filter(func(c): return c.is_conscious())


func opponents_of(c: Creature) -> Array:
	return living(enemies() if c.is_party() else party())


func allies_of(c: Creature) -> Array:
	return (party() if c.is_party() else enemies()).filter(func(x): return not x.dead)


func current() -> Creature:
	if turn_index < 0 or turn_index >= order.size():
		return null
	return by_id(order[turn_index])


func is_player_turn() -> bool:
	var c := current()
	return outcome == "" and c != null and c.kind == "pc" and c.is_conscious()


func _say(msg: String, ev: Dictionary = {}) -> void:
	combat_log.append(msg)
	if not ev.is_empty():
		events.append(ev)


func _ref(ids: Array) -> void:
	for r in ids:
		rule_refs[r] = true


# --- flow ------------------------------------------------------------------

func start() -> void:
	_ref(["initiative", "combat_turns", "actions_in_combat"])
	initiative.clear()
	for c in combatants:
		var bonus: int = c.ability_mod("dex") + c.modifier_total(["initiative"])
		var adv := Dice.Adv.ADVANTAGE if c.has_mode(["initiative"], "adv") else Dice.Adv.NORMAL
		var r := dice.d20(adv)
		initiative[c.id] = r.natural + bonus
		_say("%s rolls initiative: %d (%s)" % [c.name, initiative[c.id], Srd.fmt_mod(bonus)])
	order = combatants.map(func(c): return c.id)
	order.sort_custom(func(a, b):
		var ia: int = initiative[a]
		var ib: int = initiative[b]
		if ia != ib:
			return ia > ib
		var da: int = by_id(a).abilities.dex
		var db: int = by_id(b).abilities.dex
		if da != db:
			return da > db
		return by_id(a).is_party() and not by_id(b).is_party())
	round_num = 1
	turn_index = -1
	_say("-- Round 1 --")
	_next_turn()


func _check_outcome() -> bool:
	if outcome != "":
		return true
	if living(enemies()).is_empty():
		outcome = "victory"
	elif living(party()).is_empty():
		outcome = "defeat"
	if outcome != "":
		_say("Combat ends: %s." % outcome.to_upper(), {"type": "end", "outcome": outcome})
		_finish()
		return true
	return false


func _finish() -> void:
	for c in party():
		c.remove_condition("dodging")
		c.expire("encounter")
		if outcome == "victory" and not c.dead and c.hp <= 0:
			# House rule: after a won fight, downed allies are stabilized and regain 1 HP.
			c.heal(1)
			_say("%s is patched up (1 HP)." % c.name)
	finished.emit(outcome)
	changed.emit()


func _next_turn() -> void:
	if _check_outcome():
		return
	for _i in order.size() + 1:
		turn_index += 1
		if turn_index >= order.size():
			turn_index = 0
			round_num += 1
			_say("-- Round %d --" % round_num)
		var c := current()
		if c == null or c.dead:
			continue
		action_used = false
		bonus_used = false
		reaction_ready[c.id] = true
		c.remove_condition("dodging")
		if guardian_of.values().has(c.id):
			for k in guardian_of.keys():
				if guardian_of[k] == c.id:
					guardian_of.erase(k)
		if c.hp <= 0:
			if c.is_party() and not c.stable:
				_death_save(c)
				if _check_outcome():
					return
			continue
		changed.emit()
		return
	_check_outcome()


func end_turn() -> void:
	if outcome != "":
		return
	_next_turn()


## Runs AI-controlled turns until it is the player's turn or the fight ends.
func run_until_player(max_steps: int = 200) -> void:
	var steps := 0
	while outcome == "" and steps < max_steps:
		steps += 1
		var c := current()
		if c == null:
			_next_turn()
			continue
		if c.kind == "pc" and c.is_conscious():
			return
		_ai_turn(c)
		if outcome == "":
			_next_turn()
	changed.emit()


func _death_save(c: Creature) -> void:
	_ref(["death_saving_throws"])
	var r := dice.d20()
	var n: int = r.natural
	if n == 20:
		c.heal(1)
		_say("%s rolls a natural 20 on a death save and regains 1 HP!" % c.name)
		return
	if n == 1:
		c.death_failures += 2
	elif n >= 10:
		c.death_successes += 1
	else:
		c.death_failures += 1
	_say("%s death save: %d (successes %d, failures %d)" % [c.name, n, c.death_successes, c.death_failures])
	if c.death_failures >= 3:
		c.dead = true
		_say("%s has died." % c.name, {"type": "death", "id": c.id})
	elif c.death_successes >= 3:
		c.stable = true
		_say("%s is stable." % c.name)


# --- attacks ---------------------------------------------------------------

func attack_to_hit(a: Creature, atk: Dictionary) -> int:
	var ability := str(atk.get("ability", "str"))
	var base: int
	if atk.has("to_hit"):
		base = int(atk.to_hit)
	else:
		base = a.ability_mod(ability) + (a.prof_bonus() if atk.get("proficient", true) else 0)
	return base + a.modifier_total(["attack", "attack." + ability])


func attack_damage_bonus(a: Creature, atk: Dictionary) -> int:
	var bonus := 0
	if atk.has("damage_bonus"):
		bonus = int(atk.damage_bonus)
	elif not atk.has("to_hit"):
		bonus = a.ability_mod(str(atk.get("ability", "str")))
	return bonus + a.modifier_total(["damage"])


func _attack_adv(a: Creature, t: Creature, atk: Dictionary) -> Dictionary:
	var adv: Array = []
	var dis: Array = []
	if t.has_condition("dodging"):
		dis.append("Dodge")
	if t.has_condition("unconscious") or t.has_condition("paralyzed") or t.has_condition("stunned") or t.has_condition("restrained"):
		adv.append("Target helpless")
	if t.has_condition("prone"):
		if atk.get("range", 5) <= 5:
			adv.append("Target prone")
		else:
			dis.append("Target prone")
	if a.has_condition("poisoned"):
		dis.append("Poisoned")
	if a.has_condition("prone"):
		dis.append("Prone")
	if a.has_mode(["attack"], "adv"):
		adv.append("Effect")
	if a.has_mode(["attack"], "dis"):
		dis.append("Effect")
	if not a.feature("pack_tactics").is_empty():
		var buddies := living(allies_of(a)).filter(func(x): return x != a)
		if not buddies.is_empty():
			adv.append("Pack Tactics")
	var guard: String = guardian_of.get(t.id, "")
	if guard != "" and guard != a.id:
		var g := by_id(guard)
		if g != null and g.is_conscious() and reaction_ready.get(guard, true):
			dis.append("Protection (%s)" % g.name)
			reaction_ready[guard] = false
			_ref(["reactions"])
	return {"adv": adv, "dis": dis, "mode": Dice.combine_adv(not adv.is_empty(), not dis.is_empty())}


func resolve_attack(a: Creature, t: Creature, atk: Dictionary) -> Dictionary:
	_ref(["attack_rolls", "armor_class", "damage_rolls"])
	var advinfo := _attack_adv(a, t, atk)
	if advinfo.mode != Dice.Adv.NORMAL:
		_ref(["advantage_disadvantage"])
	var r := dice.d20(advinfo.mode)
	var nat: int = r.natural
	var to_hit := attack_to_hit(a, atk)
	a.modifier_total(["attack", "attack." + str(atk.get("ability", "str"))], true)
	var total := nat + to_hit
	var hit := nat != 1 and (nat == 20 or total >= t.ac())
	var crit := nat == 20
	if hit and t.has_condition("unconscious") and atk.get("range", 5) <= 5:
		crit = true
	var res := {"type": "attack", "attacker": a.id, "target": t.id, "attack": atk.get("id", ""),
		"natural": nat, "rolls": r.rolls, "to_hit": to_hit, "total": total, "ac": t.ac(),
		"hit": hit, "crit": crit, "damage": 0, "adv": advinfo}
	var advtxt := ""
	if advinfo.mode == Dice.Adv.ADVANTAGE:
		advtxt = " (adv: %s)" % ", ".join(advinfo.adv)
	elif advinfo.mode == Dice.Adv.DISADVANTAGE:
		advtxt = " (dis: %s)" % ", ".join(advinfo.dis)
	if hit:
		if crit:
			_ref(["critical_hits"])
		var dr := dice.roll(str(atk.get("damage", "1d4")), {}, crit)
		var dmg: int = maxi(dr.total + attack_damage_bonus(a, atk), 0)
		a.modifier_total(["damage"], true)
		var was_up := t.is_conscious()
		var dealt := t.take_damage(dmg, crit)
		res.damage = dealt
		_say("%s %s %s with %s: %d%s vs AC %d — %s %d %s damage." % [
			a.name, "CRITS" if crit else "hits", t.name, atk.get("name", "an attack"), total, advtxt, t.ac(),
			"dealing", dealt, atk.get("damage_type", "")], res)
		if was_up and not t.is_conscious():
			_say("%s %s!" % [t.name, "dies" if t.dead else "falls unconscious"], {"type": "down", "id": t.id})
			if t.is_party():
				_ref(["dropping_to_0_hp"])
	else:
		_say("%s misses %s with %s: %d%s vs AC %d." % [a.name, t.name, atk.get("name", "an attack"), total, advtxt, t.ac()], res)
	last_target_of[a.id] = t.id
	last_attacker_of[t.id] = a.id
	return res


func resolve_save_feature(a: Creature, t: Creature, f: Dictionary) -> Dictionary:
	_ref(["saving_throws", "spellcasting"])
	var ab := str(f.get("ability", "wis"))
	var dc := a.spell_save_dc(ab)
	var sv := RulesChecks.saving_throw(t, str(f.save), dc, dice)
	var dmg := 0
	if not sv.success:
		dmg = dice.roll(str(f.damage)).total
	elif f.get("half_on_save", false):
		dmg = floori(dice.roll(str(f.damage)).total / 2.0)
	var was_up := t.is_conscious()
	var dealt := t.take_damage(dmg)
	_say("%s casts %s on %s: %s save %d vs DC %d — %s, %d %s damage." % [
		a.name, f.get("name", f.id), t.name, str(f.save).to_upper(), sv.total, dc,
		"saved" if sv.success else "failed", dealt, f.get("damage_type", "")],
		{"type": "save_attack", "attacker": a.id, "target": t.id, "save": sv, "damage": dealt})
	if was_up and not t.is_conscious():
		_say("%s %s!" % [t.name, "dies" if t.dead else "falls unconscious"], {"type": "down", "id": t.id})
	last_target_of[a.id] = t.id
	last_attacker_of[t.id] = a.id
	return {"save": sv, "damage": dealt}


func resolve_heal_feature(a: Creature, t: Creature, f: Dictionary) -> int:
	var vars := {"level": a.level, "mod": a.ability_mod(str(f.get("ability", "wis")))}
	var amt: int = dice.roll(str(f.heal), vars).total
	var healed := t.heal(amt)
	_say("%s uses %s on %s, restoring %d HP." % [a.name, f.get("name", f.id), t.name, healed], {"type": "heal", "source": a.id, "target": t.id, "amount": healed})
	return healed


# --- generic actions (used by player and AI) ---------------------------------

func _spend(kind: String) -> bool:
	if kind == "bonus":
		if bonus_used:
			return false
		bonus_used = true
		return true
	if kind == "free":
		return true
	if action_used:
		return false
	action_used = true
	return true


func can_act(kind: String) -> bool:
	if kind == "bonus":
		return not bonus_used
	if kind == "free":
		return true
	return not action_used


func act_attack(a: Creature, target_id: String, attack_id: String = "") -> Dictionary:
	var t := by_id(target_id)
	if t == null or t.dead or not can_act("action"):
		return {}
	var atk := _pick_attack(a, attack_id)
	if atk.is_empty():
		return {}
	_spend("action")
	var res := resolve_attack(a, t, atk)
	_check_outcome()
	changed.emit()
	return res


func act_dodge(a: Creature) -> bool:
	if not _spend("action"):
		return false
	_ref(["dodge"])
	a.add_condition("dodging")
	_say("%s takes the Dodge action." % a.name)
	changed.emit()
	return true


func act_feature(a: Creature, fid: String, target_id: String = "") -> bool:
	var f := a.feature(fid)
	if f.is_empty() or not a.can_use_feature(fid):
		return false
	var kind := str(f.get("action", "action"))
	if not can_act(kind):
		return false
	var t := by_id(target_id) if target_id != "" else a
	if t == null:
		return false
	_spend(kind)
	a.spend_feature(fid)
	match str(f.get("type", "")):
		"heal":
			resolve_heal_feature(a, t, f)
		"save_attack":
			resolve_save_feature(a, t, f)
		"guard":
			guardian_of[t.id] = a.id
			reaction_ready[a.id] = true
			_say("%s guards %s (Protection)." % [a.name, t.name])
		_:
			_say("%s uses %s." % [a.name, f.get("name", fid)])
	_check_outcome()
	changed.emit()
	return true


func act_item(a: Creature, item_id: String, target_id: String = "") -> bool:
	if int(inventory.get(item_id, 0)) <= 0:
		return false
	var def: Dictionary = item_defs.get(item_id, {})
	var use: Dictionary = def.get("use", {})
	if use.is_empty():
		return false
	var kind := str(use.get("action", "action"))
	if not _spend(kind):
		return false
	inventory[item_id] = int(inventory[item_id]) - 1
	var t := by_id(target_id) if target_id != "" else a
	if use.has("heal"):
		var amt := t.heal(dice.roll(str(use.heal)).total)
		_say("%s uses %s on %s: +%d HP." % [a.name, def.get("name", item_id), t.name, amt])
	for e in use.get("modifiers", []):
		t.add_modifier(e)
	_check_outcome()
	changed.emit()
	return true


func _pick_attack(a: Creature, attack_id: String) -> Dictionary:
	if a.attacks.is_empty():
		return {"id": "unarmed", "name": "Unarmed Strike", "ability": "str", "damage": "1", "damage_type": "bludgeoning"}
	if attack_id != "":
		for atk in a.attacks:
			if atk.get("id", "") == attack_id:
				return atk
	return a.attacks[0]


# --- AI --------------------------------------------------------------------

func _ai_turn(c: Creature) -> void:
	if not c.is_conscious():
		return
	if c.is_party():
		var mode: String = companion_modes.get(c.id, "follow")
		CompanionAI.take_turn(self, c, mode)
	else:
		_monster_turn(c)


func _monster_turn(c: Creature) -> void:
	var targets := opponents_of(c)
	if targets.is_empty():
		return
	var t: Creature = null
	var grudge: String = last_attacker_of.get(c.id, "")
	if grudge != "" and by_id(grudge) != null and by_id(grudge).is_conscious() and dice.die(2) == 1:
		t = by_id(grudge)
	else:
		t = targets[dice.die(targets.size()) - 1]
	act_attack(c, t.id, CompanionAI.best_attack(self, c, t).get("id", ""))
