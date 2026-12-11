class_name Combat
extends RefCounted
## Turn-based SRD 5.1 combat (theatre of the mind; no grid).
##
## Each turn a creature has one action, one bonus action and one reaction per round.
## The player drives only the PC; companions act through CompanionAI according to
## their follow mode; monsters use a simple threat heuristic.
##
## Positioning is abstracted as melee *engagement*: a melee attack engages attacker and
## target. Leaving engagement (attacking someone else in melee, or Withdraw) provokes
## opportunity attacks unless the mover took the Disengage action. Ranged attacks made
## while engaged have disadvantage.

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
var moved := false
var reaction_ready := {}
var disengaged := {}
var engaged := {}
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
## Pending waves: [{round, creature}], joined at the start of that round.
var reinforcements: Array = []
## {ref, hp_fraction, next}: the fight ends in "surrender" when that foe is bloodied enough.
var surrender_rule := {}
var surrendered_id := ""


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
		engaged[c.id] = []


func by_id(cid: String) -> Creature:
	for c in combatants:
		if c.id == cid:
			return c
	return null


func add_reinforcement(c: Creature, arrives_round: int) -> void:
	c.faction = "hostile"
	reinforcements.append({"round": arrives_round, "creature": c})


func _arrive(c: Creature) -> void:
	combatants.append(c)
	engaged[c.id] = []
	var r := dice.d20()
	initiative[c.id] = r.natural + c.ability_mod("dex")
	var pos := order.size()
	for i in order.size():
		if int(initiative[order[i]]) < int(initiative[c.id]):
			pos = i
			break
	order.insert(pos, c.id)
	if pos <= turn_index:
		turn_index += 1
	_say("%s arrives! (initiative %d)" % [c.name, initiative[c.id]], {"type": "arrive", "id": c.id})


## Brings in every wave due by `rnd`.
func _arrivals(rnd: int) -> void:
	var keep: Array = []
	for w in reinforcements:
		if int(w.round) <= rnd:
			_arrive(w.creature)
		else:
			keep.append(w)
	reinforcements = keep


func _check_surrender(t: Creature) -> void:
	if surrender_rule.is_empty() or outcome != "" or t.is_party() or not t.is_conscious():
		return
	if str(t.data.get("id", t.id)) != str(surrender_rule.get("ref", "")):
		return
	if float(t.hp) <= float(t.max_hp) * float(surrender_rule.get("hp_fraction", 0.5)):
		surrendered_id = t.id
		outcome = "surrender"
		_say("%s throws down their weapon and surrenders!" % t.name, {"type": "surrender", "id": t.id})
		_say("Combat ends: SURRENDER.", {"type": "end", "outcome": outcome})
		_finish()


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
	return outcome == "" and c != null and c.kind == "pc" and c.can_take_actions()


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
	if living(enemies()).is_empty() and not reinforcements.is_empty():
		var next_round := 999
		for w in reinforcements:
			next_round = mini(next_round, int(w.round))
		_say("The next wave arrives early!")
		_arrivals(next_round)
	var hero := pc()
	if hero != null and hero.dead:
		outcome = "death"
	elif living(enemies()).is_empty():
		outcome = "victory"
	elif living(party()).is_empty():
		outcome = "defeat"
	if outcome != "":
		_say("Combat ends: %s." % outcome.to_upper(), {"type": "end", "outcome": outcome})
		_finish()
		return true
	return false


func _finish() -> void:
	for c in combatants:
		if not c.concentration.is_empty():
			_end_concentration(c, "")
	for c in party():
		c.remove_condition("dodging")
		for cond in c.condition_meta.keys():
			c.remove_condition(cond)
		c.remove_condition("prone")
		c.expire("encounter")
		if outcome in ["victory", "surrender"] and not c.dead and c.hp <= 0:
			# House rule: after a won fight, downed allies are stabilized and regain 1 HP.
			c.heal(1)
			_say("%s is patched up (1 HP)." % c.name)
	finished.emit(outcome)
	changed.emit()


func _next_turn() -> void:
	if _check_outcome():
		return
	var prev := current()
	if prev != null and not prev.dead:
		_end_turn_effects(prev)
		if _check_outcome():
			return
	for _i in order.size() + 1:
		turn_index += 1
		if turn_index >= order.size():
			turn_index = 0
			round_num += 1
			_say("-- Round %d --" % round_num)
			_arrivals(round_num)
		var c := current()
		if c == null or c.dead:
			continue
		action_used = false
		bonus_used = false
		moved = false
		reaction_ready[c.id] = true
		disengaged.erase(c.id)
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
		_start_turn_effects(c)
		if not c.can_take_actions():
			var why := "incapacitated"
			for cond in Creature.INCAPACITATING:
				if c.has_condition(cond):
					why = cond
			_say("%s is %s and loses the turn." % [c.name, why])
			_end_turn_effects(c)
			if _check_outcome():
				return
			continue
		changed.emit()
		return
	_check_outcome()


func _start_turn_effects(c: Creature) -> void:
	if c.has_condition("prone") and not (c.has_condition("grappled") or c.has_condition("restrained")) and c.can_take_actions():
		c.remove_condition("prone")
		moved = true
		_ref(["conditions"])
		_say("%s stands up (half movement)." % c.name)


func _end_turn_effects(c: Creature) -> void:
	for cond in c.condition_meta.keys():
		var meta: Dictionary = c.condition_meta[cond]
		var ability := str(meta.get("repeat_save", ""))
		if ability != "" and c.is_conscious():
			var sv := RulesChecks.saving_throw(c, ability, int(meta.get("dc", 10)), dice)
			_ref(["saving_throws", "conditions"])
			if sv.success:
				c.remove_condition(cond)
				_say("%s shakes off %s (%s save %d vs DC %d)." % [c.name, cond, ability.to_upper(), sv.total, sv.dc])
				_drop_conc_target(str(meta.get("conc", "")), c.id)
			else:
				_say("%s remains %s (%s save %d vs DC %d)." % [c.name, cond, ability.to_upper(), sv.total, sv.dc])
		elif meta.has("rounds"):
			meta.rounds = int(meta.rounds) - 1
			if int(meta.rounds) <= 0:
				c.remove_condition(cond)
				_say("%s is no longer %s." % [c.name, cond])
	# Effects that last "until the end of the source's next turn" (e.g. Guiding Bolt).
	for o in combatants:
		for cond in o.condition_meta.keys():
			var meta: Dictionary = o.condition_meta[cond]
			if str(meta.get("source", "")) == c.id and str(meta.get("expires", "")) == "source_next_turn_end":
				if meta.get("armed", false):
					o.remove_condition(cond)
				else:
					meta.armed = true
	if not c.concentration.is_empty():
		c.concentration.rounds = int(c.concentration.get("rounds", 10)) - 1
		if int(c.concentration.rounds) <= 0:
			_end_concentration(c, "duration ends")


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
		if c.kind == "pc" and c.can_take_actions():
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


# --- damage & concentration -------------------------------------------------

## Applies typed damage (resistance/vulnerability/immunity), concentration checks
## and down/death reporting. Returns the damage actually taken.
func deal_damage(src: Creature, t: Creature, amount: int, damage_type: String, crit: bool = false) -> int:
	var adj := t.adjust_damage(amount, damage_type)
	if adj != amount:
		_ref(["damage_resistance"])
		var how := "immune" if adj == 0 else ("resists" if adj < amount else "is vulnerable")
		_say("%s %s to %s (%d -> %d)." % [t.name, how, damage_type, amount, adj])
	var was_up := t.is_conscious()
	var dealt := t.take_damage(adj, crit)
	_check_surrender(t)
	if src != null:
		last_target_of[src.id] = t.id
		last_attacker_of[t.id] = src.id
	if was_up and not t.is_conscious():
		_say("%s %s!" % [t.name, "dies" if t.dead else "falls unconscious"], {"type": "down", "id": t.id})
		_disengage_all(t)
		if t.is_party():
			_ref(["dropping_to_0_hp"])
	if not t.concentration.is_empty():
		if not t.is_conscious():
			_end_concentration(t, "knocked out")
		elif dealt > 0:
			var dc := maxi(10, floori(dealt / 2.0))
			var sv := RulesChecks.saving_throw(t, "con", dc, dice)
			_ref(["concentration"])
			if not sv.success:
				_end_concentration(t, "CON save %d vs DC %d" % [sv.total, dc])
			else:
				_say("%s keeps concentrating (CON save %d vs DC %d)." % [t.name, sv.total, dc])
	return dealt


func _start_concentration(a: Creature, f: Dictionary, targets: Array) -> void:
	if not a.concentration.is_empty():
		_end_concentration(a, "new spell")
	_ref(["concentration"])
	a.concentration = {"spell": str(f.get("spell", f.id)), "name": str(f.get("name", f.id)),
		"targets": targets.map(func(t): return t.id), "rounds": int(f.get("rounds", 10))}


func _end_concentration(a: Creature, reason: String) -> void:
	if a.concentration.is_empty():
		return
	var conc: Dictionary = a.concentration
	a.concentration = {}
	var src := "conc:" + a.id
	for o in combatants:
		o.remove_modifiers_from(src)
		for cond in o.condition_meta.keys():
			if str(o.condition_meta[cond].get("conc", "")) == a.id:
				o.remove_condition(cond)
	if reason != "":
		_say("%s loses concentration on %s (%s)." % [a.name, conc.name, reason])


func _drop_conc_target(caster_id: String, target_id: String) -> void:
	var a := by_id(caster_id)
	if a == null or a.concentration.is_empty():
		return
	a.concentration.targets.erase(target_id)
	if a.concentration.targets.is_empty() and str(SpellBook.get_spell(a.concentration.spell).get("effect", "")) == "save_condition":
		a.concentration = {}


# --- engagement & opportunity attacks ----------------------------------------

func engaged_with(c: Creature) -> Array:
	var out: Array = []
	for oid in engaged.get(c.id, []):
		var o := by_id(oid)
		if o != null and o.is_conscious() and o.is_party() != c.is_party():
			out.append(o)
	return out


func is_engaged(c: Creature) -> bool:
	return not engaged_with(c).is_empty()


func _engage(a: Creature, t: Creature) -> void:
	if not engaged.has(a.id):
		engaged[a.id] = []
	if not engaged.has(t.id):
		engaged[t.id] = []
	if not t.id in engaged[a.id]:
		engaged[a.id].append(t.id)
	if not a.id in engaged[t.id]:
		engaged[t.id].append(a.id)


func _disengage_all(c: Creature) -> void:
	for oid in engaged.get(c.id, []):
		if engaged.has(oid):
			engaged[oid].erase(c.id)
	engaged[c.id] = []


func melee_attack_of(c: Creature) -> Dictionary:
	for atk in c.attacks:
		if int(atk.get("range", 5)) <= 5:
			return atk
	return {}


## Moves `c` out of melee with everyone except `keep`. Each enemy left behind may
## spend its reaction on an opportunity attack unless `c` took the Disengage action.
func _leave_melee(c: Creature, keep: Creature = null) -> void:
	var foes := engaged_with(c).filter(func(o): return o != keep)
	if foes.is_empty():
		return
	if disengaged.get(c.id, false):
		_say("%s slips away (Disengage)." % c.name)
	else:
		for o in foes:
			if not c.is_conscious() or outcome != "":
				break
			_opportunity_attack(o, c)
	for o in foes:
		if engaged.has(o.id):
			engaged[o.id].erase(c.id)
		engaged[c.id].erase(o.id)


func _opportunity_attack(o: Creature, c: Creature) -> void:
	if not reaction_ready.get(o.id, true) or not o.can_take_actions():
		return
	var atk := melee_attack_of(o)
	if atk.is_empty():
		return
	reaction_ready[o.id] = false
	_ref(["opportunity_attacks", "reactions"])
	_say("%s makes an opportunity attack against %s!" % [o.name, c.name])
	resolve_attack(o, c, atk)
	_check_outcome()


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
	var melee := int(atk.get("range", 5)) <= 5
	if t.has_condition("dodging") and t.can_take_actions():
		dis.append("Dodge")
	for cond in ["unconscious", "paralyzed", "stunned", "restrained", "petrified", "blinded"]:
		if t.has_condition(cond):
			adv.append("Target %s" % cond)
			break
	if t.has_condition("prone"):
		if melee:
			adv.append("Target prone")
		else:
			dis.append("Target prone")
	if t.has_condition("marked"):
		adv.append("Guiding Bolt")
		t.remove_condition("marked")
	if t.has_condition("invisible"):
		dis.append("Target invisible")
	if a.has_condition("invisible"):
		adv.append("Unseen attacker")
	for cond in ["poisoned", "prone", "blinded", "restrained", "frightened"]:
		if a.has_condition(cond):
			dis.append(cond.capitalize())
	if not melee and is_engaged(a):
		dis.append("Hostile within 5 ft")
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
		if g != null and g.can_take_actions() and reaction_ready.get(guard, true):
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
	var bonus_txt := ""
	for md in a.modifier_dice(["attack", "attack." + str(atk.get("ability", "str"))]):
		var extra: int = dice.roll(str(md.die)).total
		to_hit += extra
		bonus_txt += " +%d %s" % [extra, md.label]
	a.modifier_total(["attack", "attack." + str(atk.get("ability", "str"))], true)
	var total := nat + to_hit
	var hit := nat != 1 and (nat == 20 or total >= t.ac())
	var crit := nat == 20
	var melee := int(atk.get("range", 5)) <= 5
	if hit and melee and (t.has_condition("unconscious") or t.has_condition("paralyzed")):
		crit = true
	var res := {"type": "attack", "attacker": a.id, "target": t.id, "attack": atk.get("id", ""),
		"natural": nat, "rolls": r.rolls, "to_hit": to_hit, "total": total, "ac": t.ac(),
		"hit": hit, "crit": crit, "damage": 0, "adv": advinfo}
	var advtxt := bonus_txt
	if advinfo.mode == Dice.Adv.ADVANTAGE:
		advtxt += " (adv: %s)" % ", ".join(advinfo.adv)
	elif advinfo.mode == Dice.Adv.DISADVANTAGE:
		advtxt += " (dis: %s)" % ", ".join(advinfo.dis)
	if melee:
		_engage(a, t)
	if hit:
		if crit:
			_ref(["critical_hits"])
		var dr := dice.roll(str(atk.get("damage", "1d4")), {}, crit)
		var dmg: int = maxi(dr.total + attack_damage_bonus(a, atk), 0)
		a.modifier_total(["damage"], true)
		_say("%s %s %s with %s: %d%s vs AC %d — %d %s damage." % [
			a.name, "CRITS" if crit else "hits", t.name, atk.get("name", "an attack"), total, advtxt, t.ac(),
			dmg, atk.get("damage_type", "")], res)
		res.damage = deal_damage(a, t, dmg, str(atk.get("damage_type", "")), crit)
		if t.is_conscious() and atk.has("on_hit"):
			_apply_on_hit(a, t, atk.on_hit)
	else:
		_say("%s misses %s with %s: %d%s vs AC %d." % [a.name, t.name, atk.get("name", "an attack"), total, advtxt, t.ac()], res)
		last_target_of[a.id] = t.id
		last_attacker_of[t.id] = a.id
	return res


## on_hit: {"condition": "prone", "save": "str", "dc": 11, "repeat_save": false, "rounds": 0}
func _apply_on_hit(a: Creature, t: Creature, oh: Dictionary) -> void:
	var cond := str(oh.get("condition", ""))
	if cond == "":
		return
	if oh.has("save"):
		var sv := RulesChecks.saving_throw(t, str(oh.save), int(oh.get("dc", 10)), dice)
		_ref(["saving_throws"])
		if sv.success:
			_say("%s resists being %s (%s save %d vs DC %d)." % [t.name, cond, str(oh.save).to_upper(), sv.total, sv.dc])
			return
	var meta := {"source": a.id}
	if oh.get("repeat_save", false):
		meta.repeat_save = str(oh.save)
		meta.dc = int(oh.get("dc", 10))
	if int(oh.get("rounds", 0)) > 0:
		meta.rounds = int(oh.rounds)
	if t.add_condition(cond, meta if meta.size() > 1 else {}):
		_ref(["conditions"])
		_say("%s is %s!" % [t.name, cond], {"type": "condition", "id": t.id, "condition": cond})
	else:
		_say("%s is immune to %s." % [t.name, cond])


func resolve_save_feature(a: Creature, t: Creature, f: Dictionary, slot_level: int = 0) -> Dictionary:
	_ref(["saving_throws", "spellcasting"])
	var ab := str(f.get("ability", "wis"))
	var dc := a.spell_save_dc(ab)
	var sv := RulesChecks.saving_throw(t, str(f.save), dc, dice)
	var expr := SpellBook.dice_for(f, "damage", a.level, slot_level)
	var dmg := 0
	if not sv.success:
		dmg = dice.roll(expr).total
	elif f.get("half_on_save", false):
		dmg = floori(dice.roll(expr).total / 2.0)
	_say("%s casts %s on %s: %s save %d vs DC %d — %s, %d %s damage." % [
		a.name, f.get("name", f.id), t.name, str(f.save).to_upper(), sv.total, dc,
		"saved" if sv.success else "failed", dmg, f.get("damage_type", "")],
		{"type": "save_attack", "attacker": a.id, "target": t.id, "save": sv, "damage": dmg})
	var dealt := deal_damage(a, t, dmg, str(f.get("damage_type", "")))
	return {"save": sv, "damage": dealt}


func resolve_heal_feature(a: Creature, t: Creature, f: Dictionary, slot_level: int = 0) -> int:
	var vars := {"level": a.level, "mod": a.ability_mod(str(f.get("ability", "wis")))}
	var amt: int = dice.roll(SpellBook.dice_for(f, "heal", a.level, slot_level), vars).total
	var healed := t.heal(amt)
	_say("%s uses %s on %s, restoring %d HP." % [a.name, f.get("name", f.id), t.name, healed], {"type": "heal", "source": a.id, "target": t.id, "amount": healed})
	return healed


func spell_attack_bonus(a: Creature, f: Dictionary) -> int:
	return a.prof_bonus() + a.ability_mod(str(f.get("ability", a.spellcasting_ability)))


func _spell_targets(a: Creature, f: Dictionary, primary: Creature, slot_level: int) -> Array:
	var n := SpellBook.target_count(f, slot_level)
	var out: Array = [primary]
	var pool: Array = living(allies_of(a)) if str(f.get("target_side", "enemy")) == "ally" else opponents_of(a)
	for c in pool:
		if out.size() >= n:
			break
		if not c in out:
			out.append(c)
	return out


func _cast(a: Creature, f: Dictionary, t: Creature, slot_level: int) -> void:
	_ref(["spellcasting", "spell_" + str(f.spell)])
	if slot_level > 0:
		_ref(["spell_slots"])
	var lvl_txt := " (level %d slot)" % slot_level if slot_level > int(f.get("spell_level", 0)) and slot_level > 0 else ""
	match str(f.get("type", "")):
		"heal":
			resolve_heal_feature(a, t, f, slot_level)
		"save_attack":
			for tt in _spell_targets(a, f, t, slot_level):
				if outcome == "":
					resolve_save_feature(a, tt, f, slot_level)
		"spell_attack":
			var atk := {"id": f.id, "name": str(f.get("name", f.id)) + lvl_txt, "to_hit": spell_attack_bonus(a, f), "damage_bonus": 0,
				"damage": SpellBook.dice_for(f, "damage", a.level, slot_level), "damage_type": f.get("damage_type", ""),
				"range": int(f.get("range", 60)), "ability": "spell"}
			var res := resolve_attack(a, t, atk)
			if res.hit and f.get("grants_advantage", false) and t.is_conscious():
				t.add_condition("marked", {"source": a.id, "expires": "source_next_turn_end"})
		"auto_damage":
			var darts := int(f.get("darts", 1)) + int(f.get("upcast_darts", 0)) * maxi(slot_level - int(f.get("spell_level", 1)), 0)
			var total := 0
			_say("%s casts %s%s: %d darts streak toward %s." % [a.name, f.get("name", f.id), lvl_txt, darts, t.name])
			for _i in darts:
				if not t.is_conscious():
					break
				total += deal_damage(a, t, dice.roll(str(f.damage)).total, str(f.get("damage_type", "")))
			_say("%s takes %d %s damage in total." % [t.name, total, f.get("damage_type", "")], {"type": "auto_damage", "attacker": a.id, "target": t.id, "damage": total})
		"buff":
			var targets := _spell_targets(a, f, t, slot_level)
			if f.get("concentration", false):
				_start_concentration(a, f, targets)
			for tt in targets:
				var i := 0
				for m in f.get("modifiers", []):
					var mod: Dictionary = m.duplicate(true)
					mod.id = "%s_%s_%d" % [f.id, a.id, i]
					mod.source = "conc:" + a.id if f.get("concentration", false) else a.id
					mod.duration = "encounter"
					tt.add_modifier(mod)
					i += 1
			_say("%s casts %s%s on %s." % [a.name, f.get("name", f.id), lvl_txt, ", ".join(targets.map(func(x): return x.name))])
		"save_condition":
			var targets := _spell_targets(a, f, t, slot_level)
			var held: Array = []
			var dc := a.spell_save_dc(str(f.get("ability", "wis")))
			for tt in targets:
				if f.has("creature_type") and tt.creature_type != str(f.creature_type):
					_say("%s casts %s on %s — no effect (not a %s)." % [a.name, f.get("name", f.id), tt.name, f.creature_type])
					continue
				var sv := RulesChecks.saving_throw(tt, str(f.save), dc, dice)
				_ref(["saving_throws", "conditions"])
				if sv.success:
					_say("%s casts %s on %s: %s save %d vs DC %d — resisted." % [a.name, f.get("name", f.id), tt.name, str(f.save).to_upper(), sv.total, dc])
					continue
				var meta := {"source": a.id}
				if f.get("concentration", false):
					meta.conc = a.id
				if f.get("repeat_save", false):
					meta.repeat_save = str(f.save)
					meta.dc = dc
				if tt.add_condition(str(f.condition), meta):
					held.append(tt)
					_say("%s casts %s on %s: %s save %d vs DC %d — %s!" % [a.name, f.get("name", f.id), tt.name, str(f.save).to_upper(), sv.total, dc, str(f.condition).to_upper()],
						{"type": "condition", "id": tt.id, "condition": f.condition})
			if f.get("concentration", false) and not held.is_empty():
				_start_concentration(a, f, held)
				for tt in held:
					tt.condition_meta[str(f.condition)]["conc"] = a.id
		_:
			_say("%s casts %s." % [a.name, f.get("name", f.id)])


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


## Attacks made by one Attack action: Multiattack lists for monsters, Extra Attack repeats.
func attack_sequence(a: Creature, atk: Dictionary) -> Array:
	var ma := a.feature("multiattack")
	if not ma.is_empty() and ma.has("attacks"):
		var seq: Array = []
		for aid in ma.attacks:
			var x := _pick_attack(a, str(aid))
			if not x.is_empty():
				seq.append(x)
		if not seq.is_empty():
			return seq
	var ma_data = a.data.get("multiattack", null)
	if ma_data is Array and not ma_data.is_empty():
		var listed: Array = []
		for aid in ma_data:
			listed.append(_pick_attack(a, str(aid)))
		return listed
	if (ma_data is int or ma_data is float) and int(ma_data) > 1:
		var reps: Array = []
		for _i in int(ma_data):
			reps.append(atk)
		return reps
	var ea := a.feature("extra_attack")
	var n := int(ea.get("count", 2)) if not ea.is_empty() else 1
	var out: Array = []
	for _i in n:
		out.append(atk)
	return out


func act_attack(a: Creature, target_id: String, attack_id: String = "") -> Dictionary:
	var t := by_id(target_id)
	if t == null or t.dead or not can_act("action") or not a.can_take_actions():
		return {}
	var atk := _pick_attack(a, attack_id)
	if atk.is_empty():
		return {}
	_spend("action")
	var seq := attack_sequence(a, atk)
	if seq.size() > 1:
		_ref(["multiattack"])
	var res := {}
	for x in seq:
		if outcome != "" or not a.can_take_actions():
			break
		if not t.is_conscious():
			var foes := engaged_with(a)
			if foes.is_empty():
				foes = opponents_of(a)
			if foes.is_empty():
				break
			t = foes[0]
		if int(x.get("range", 5)) <= 5 and not t in engaged_with(a):
			_leave_melee(a, t)
			if not a.can_take_actions() or outcome != "":
				break
		res = resolve_attack(a, t, x)
		_check_outcome()
	changed.emit()
	return res


## The party gives up the fight (house rule). The scene continues through on_yield /
## on_defeat; only the PC's death ends the game.
func act_yield() -> bool:
	if outcome != "":
		return false
	_ref(["house_defeat"])
	outcome = "yield"
	_say("The party yields.", {"type": "end", "outcome": outcome})
	_finish()
	return true


func act_dodge(a: Creature) -> bool:
	if not _spend("action"):
		return false
	_ref(["dodge"])
	a.add_condition("dodging")
	_say("%s takes the Dodge action." % a.name)
	changed.emit()
	return true


func act_disengage(a: Creature) -> bool:
	if not _spend("action"):
		return false
	_ref(["disengage", "opportunity_attacks"])
	disengaged[a.id] = true
	_say("%s takes the Disengage action." % a.name)
	changed.emit()
	return true


## Moves out of melee reach; provokes opportunity attacks unless Disengaged.
func act_withdraw(a: Creature) -> bool:
	if moved or not is_engaged(a) or a.has_condition("grappled") or a.has_condition("restrained"):
		return false
	moved = true
	_say("%s withdraws from melee." % a.name)
	_leave_melee(a, null)
	_check_outcome()
	changed.emit()
	return true


## Help action: the ally's next attack roll has advantage.
func act_help(a: Creature, ally_id: String) -> bool:
	var ally := by_id(ally_id)
	if ally == null or ally == a or not ally.is_conscious() or not _spend("action"):
		return false
	_ref(["help"])
	ally.add_modifier({"id": "help_" + a.id, "key": "attack", "mode": "adv", "uses": 1, "duration": "encounter", "label": "Helped by " + a.name})
	_say("%s takes the Help action: %s's next attack has advantage." % [a.name, ally.name])
	changed.emit()
	return true


## Shove (SRD): Athletics vs the target's Athletics or Acrobatics; on a win the target is knocked prone.
func act_shove(a: Creature, target_id: String) -> bool:
	var t := by_id(target_id)
	if t == null or not t.is_conscious() or not _spend("action"):
		return false
	_ref(["contests", "conditions"])
	var t_skill := "acrobatics" if t.ability_mod("dex") > t.ability_mod("str") else "athletics"
	var r := RulesChecks.contest(a, "str", "athletics", t, "dex" if t_skill == "acrobatics" else "str", t_skill, dice)
	_engage(a, t)
	if r.attacker_wins:
		t.add_condition("prone")
		_say("%s shoves %s prone (%d vs %d)." % [a.name, t.name, r.attacker.total, r.defender.total], {"type": "condition", "id": t.id, "condition": "prone"})
	else:
		_say("%s fails to shove %s (%d vs %d)." % [a.name, t.name, r.attacker.total, r.defender.total])
	changed.emit()
	return true


func act_feature(a: Creature, fid: String, target_id: String = "", slot_level: int = 0) -> bool:
	var f := a.feature(fid)
	if f.is_empty() or not a.can_use_feature(fid) or not a.can_take_actions():
		return false
	var kind := str(f.get("action", "action"))
	if not can_act(kind):
		return false
	var t := by_id(target_id) if target_id != "" else a
	if t == null:
		return false
	_spend(kind)
	var used_slot := a.spend_feature(fid, slot_level)
	if f.has("spell"):
		_cast(a, f, t, used_slot)
	else:
		match str(f.get("type", "")):
			"heal":
				resolve_heal_feature(a, t, f, used_slot)
			"save_attack":
				resolve_save_feature(a, t, f, used_slot)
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
	if not c.can_take_actions():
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
	var near := engaged_with(c)
	if not near.is_empty() and dice.die(4) > 1:
		t = near[dice.die(near.size()) - 1]
	elif grudge != "" and by_id(grudge) != null and by_id(grudge).is_conscious() and dice.die(2) == 1:
		t = by_id(grudge)
	else:
		t = targets[dice.die(targets.size()) - 1]
	if c.concentration.is_empty():
		for f in c.features:
			if str(f.get("type", "")) == "save_condition" and c.can_use_feature(f.id) and can_act(str(f.get("action", "action"))):
				var victim := t
				for o in targets:
					if (not f.has("creature_type") or o.creature_type == str(f.creature_type)) and not o.has_condition(str(f.condition)):
						victim = o
						break
				if not f.has("creature_type") or victim.creature_type == str(f.creature_type):
					act_feature(c, f.id, victim.id)
					return
	var choice := CompanionAI.best_offense(self, c, t, true)
	if choice.kind == "feature":
		act_feature(c, choice.id, t.id)
	else:
		act_attack(c, t.id, choice.id)
