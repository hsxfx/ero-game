class_name CompanionAI
extends RefCounted
## Companion behaviour per follow mode. The player never controls companions directly;
## they only pick a mode (follow / attack / defend), in and out of combat.
##
## follow : focus-fire the PC's last target; heal any ally under 25% HP.
## attack : hunt the weakest enemy; prefer the highest expected damage; heal only downed allies.
## defend : guard the PC (Protection reaction), heal the PC under 50%, punish whoever hit the PC.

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

	if not cb.can_act("action") or cb.outcome != "":
		return
	var target := pick_target(cb, c, mode)
	if target == null:
		if mode == "defend":
			cb.act_dodge(c)
		return
	var choice := best_offense(cb, c, target)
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


static func best_offense(cb: Combat, a: Creature, t: Creature) -> Dictionary:
	var atk := best_attack(cb, a, t)
	var best := {"kind": "attack", "id": atk.get("id", ""), "ev": 0.0}
	if not atk.is_empty():
		best.ev = hit_chance(cb.attack_to_hit(a, atk), t.ac()) * (Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk))
	for f in a.features:
		if str(f.get("type", "")) != "save_attack" or not a.can_use_feature(f.id):
			continue
		if str(f.get("action", "action")) != "action":
			continue
		var dc := a.spell_save_dc(str(f.get("ability", "wis")))
		var sb: int = RulesChecks.save_bonus(t, str(f.save)).total
		var fail := clampf((dc - sb - 1) / 20.0, 0.05, 0.95)
		var ev := fail * Dice.average(str(f.damage))
		if f.get("half_on_save", false):
			ev += (1.0 - fail) * Dice.average(str(f.damage)) / 2.0
		if ev > best.ev:
			best = {"kind": "feature", "id": f.id, "ev": ev}
	return best
