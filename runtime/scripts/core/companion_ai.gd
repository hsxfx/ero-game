class_name CompanionAI
extends RefCounted
## Companion behaviour per follow mode. The player never controls companions directly;
## they only pick a mode (follow / attack / defend), in and out of combat.
##
## follow : focus-fire the PC's last target; heal any ally under 25% HP.
## attack : hunt the weakest enemy; prefer the highest expected damage; heal only downed allies.
## defend : guard the PC (Protection reaction), heal the PC under 50%, punish whoever hit the PC.
##
## Spell slots are spent offensively only in attack mode; follow/defend keep slots for
## healing and open with a concentration buff (e.g. Bless) when one is known.

const HEAL_THRESHOLD := {"follow": 0.25, "attack": 0.0, "defend": 0.5}


static func take_turn(cb: Combat, c: Creature, mode: String) -> void:
	if not mode in Combat.MODES:
		mode = "follow"
	var pc := cb.pc()

	var heal_target := _pick_heal_target(cb, c, mode, pc)
	if heal_target != null:
		var hf := _usable_feature(c, "heal", cb)
		if not hf.is_empty():
			cb.act_feature(c, hf.id, heal_target.id)

	if mode == "defend" and pc != null and pc.is_conscious() and pc != c:
		var gf := _usable_feature(c, "guard", cb)
		if not gf.is_empty():
			cb.act_feature(c, gf.id, pc.id)

	if c.concentration.is_empty() and cb.round_num <= 2:
		var bf := _usable_feature(c, "buff", cb)
		if not bf.is_empty() and (mode == "attack" or _total_slots(c) >= 2):
			cb.act_feature(c, bf.id, pc.id if pc != null and pc.is_conscious() else c.id)

	if not cb.can_act("action") or cb.outcome != "":
		return
	var target := pick_target(cb, c, mode)
	if target == null:
		if mode == "defend":
			cb.act_dodge(c)
		return
	var choice := best_offense(cb, c, target, mode == "attack")
	if choice.kind == "feature":
		cb.act_feature(c, choice.id, target.id)
	else:
		cb.act_attack(c, target.id, choice.id)


static func _pick_heal_target(cb: Combat, c: Creature, mode: String, pc: Creature) -> Creature:
	var allies := cb.allies_of(c)
	var downed := allies.filter(func(x): return x.hp <= 0 and not x.dead)
	if not downed.is_empty():
		if pc in downed:
			return pc
		return downed[0]
	var thr: float = HEAL_THRESHOLD.get(mode, 0.25)
	if thr <= 0.0:
		return null
	if mode == "defend":
		if pc != null and pc.hp < pc.max_hp * thr:
			return pc
		return null
	var worst: Creature = null
	for a in allies:
		if a.hp < a.max_hp * thr and (worst == null or float(a.hp) / a.max_hp < float(worst.hp) / worst.max_hp):
			worst = a
	return worst


static func _total_slots(c: Creature) -> int:
	var n := 0
	for k in c.spell_slots:
		n += int(c.spell_slots[k])
	return n


static func _usable_feature(c: Creature, type: String, cb: Combat) -> Dictionary:
	var best := {}
	for f in c.features:
		if str(f.get("type", "")) != type or not c.can_use_feature(f.id):
			continue
		if not cb.can_act(str(f.get("action", "action"))):
			continue
		# Prefer bonus-action versions so the action stays free for offense.
		if best.is_empty() or (str(f.get("action", "")) == "bonus" and str(best.get("action", "")) != "bonus"):
			best = f
	return best


static func pick_target(cb: Combat, c: Creature, mode: String) -> Creature:
	var foes := cb.opponents_of(c)
	if foes.is_empty():
		return null
	var pc := cb.pc()
	if mode == "defend" and pc != null:
		var att := cb.by_id(cb.last_attacker_of.get(pc.id, ""))
		if att != null and att.is_conscious():
			return att
	if mode == "follow" or mode == "defend":
		if pc != null:
			var focus := cb.by_id(cb.last_target_of.get(pc.id, ""))
			if focus != null and focus.is_conscious():
				return focus
		return foes[0]
	var near := cb.engaged_with(c)
	if not near.is_empty():
		foes = near
	var weakest: Creature = foes[0]
	for f in foes:
		if f.hp < weakest.hp:
			weakest = f
	return weakest


static func hit_chance(to_hit: int, ac: int) -> float:
	return clampf((21.0 - (ac - to_hit)) / 20.0, 0.05, 0.95)


static func best_attack(cb: Combat, a: Creature, t: Creature) -> Dictionary:
	if a.attacks.is_empty():
		return {}
	var best: Dictionary = a.attacks[0]
	var best_ev := -1.0
	for atk in a.attacks:
		var ev := hit_chance(cb.attack_to_hit(a, atk), t.ac()) * (Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk))
		if ev > best_ev:
			best_ev = ev
			best = atk
	return best


static func _attack_ev(cb: Combat, a: Creature, t: Creature, atk: Dictionary) -> float:
	var ev := hit_chance(cb.attack_to_hit(a, atk), t.ac()) * (Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk))
	if int(atk.get("range", 5)) > 5 and cb.is_engaged(a):
		ev *= 0.7
	return ev


## Best damage option against t. Slotted spells are considered only when allow_slots.
static func best_offense(cb: Combat, a: Creature, t: Creature, allow_slots: bool = false) -> Dictionary:
	var atk := best_attack(cb, a, t)
	var best := {"kind": "attack", "id": atk.get("id", ""), "ev": 0.0}
	if not atk.is_empty():
		best.ev = _attack_ev(cb, a, t, atk) * cb.attack_sequence(a, atk).size()
	for f in a.features:
		if not a.can_use_feature(f.id) or str(f.get("action", "action")) != "action":
			continue
		if f.has("slot_level") and not allow_slots:
			continue
		var ev := 0.0
		match str(f.get("type", "")):
			"save_attack":
				var dc := a.spell_save_dc(str(f.get("ability", "wis")))
				var sb: int = RulesChecks.save_bonus(t, str(f.save)).total
				var fail := clampf((dc - sb - 1) / 20.0, 0.05, 0.95)
				var avg := Dice.average(SpellBook.dice_for(f, "damage", a.level, int(f.get("slot_level", 0))))
				ev = fail * avg
				if f.get("half_on_save", false):
					ev += (1.0 - fail) * avg / 2.0
				ev *= mini(SpellBook.target_count(f, 0), cb.opponents_of(a).size())
			"spell_attack":
				ev = hit_chance(cb.spell_attack_bonus(a, f), t.ac()) * Dice.average(SpellBook.dice_for(f, "damage", a.level, int(f.get("slot_level", 0))))
				if cb.is_engaged(a):
					ev *= 0.7
			"auto_damage":
				ev = int(f.get("darts", 1)) * Dice.average(str(f.damage))
			_:
				continue
		if ev > best.ev:
			best = {"kind": "feature", "id": f.id, "ev": ev}
	return best
