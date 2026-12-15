class_name CompanionAI
extends RefCounted
## Companion behaviour. The player never controls companions directly; they only pick a mode
## (follow / attack / defend), in and out of combat. Within a mode each companion plays its role.
##
## Modes:
##   follow : focus-fire the PC's last target; heal allies under the role's threshold.
##   attack : pick targets by role; spend slots offensively; heal only downed allies (healers: < 25%).
##   defend : guard the PC (Protection reaction), heal the PC under 50%, punish whoever hit the PC.
##
## Roles come from `combat_role` (tank / damage / control / support, plus the aliases in
## ROLE_ALIASES), then the class, then the stat block (see role_of). A support with ally heals
## plays as a healer.
##   tank    : hits whoever is hurting the most wounded ally; guards.
##   damage  : takes secure kills, else the weakest foe; spends slots when it has two or more.
##   control : opens with a concentration condition (e.g. Hold Person) on the biggest threat.
##   support : buffs, and uses Help on the PC when its own attack is weak.
##   healer  : heals allies under 50%; keeps a slot in reserve for healing.
##
## Turn order: yield check → healing (features, then healing potions from the shared
## inventory) → guard → concentration buff / control (never while already concentrating) →
## self-preservation → offense.
##
## Soft failure: only the PC's death ends the game. When the PC is down and dying, nobody in the
## party can heal them, the fight is being lost and no enemy is about to surrender, a companion
## yields for the party (the scene takes on_yield / on_defeat). Companions at 25% HP or less
## disengage or dodge rather than trade blows. When the encounter has a surrender rule, companions
## steer damage onto that foe so the fight ends at its hp_fraction instead of a slaughter.
## An evil-track PC's 死战令 (Combat.last_stand) turns all of that off.
##
## Opportunity attacks are reactions resolved by Combat; companions take them like anyone else.
## Companions avoid provoking them: an engaged companion keeps hitting the foes it is engaged with
## instead of walking to a new melee target.

const ROLES := ["tank", "damage", "control", "support", "healer"]
const ROLE_ALIASES := {"dps": "damage", "striker": "damage", "controller": "control", "heal": "healer"}
const CLASS_ROLE := {
	"fighter": "tank", "paladin": "tank", "barbarian": "tank",
	"rogue": "damage", "ranger": "damage", "monk": "damage", "warlock": "damage", "sorcerer": "damage",
	"wizard": "control", "bard": "support", "cleric": "healer", "druid": "healer",
}
const ROLE_HEAL := {"healer": 0.5, "support": 0.35}
const DEFAULT_HEAL := 0.25
const POTION_THRESHOLD := 0.25
const RETREAT_FRACTION := 0.25
const HELP_MIN_EV := 2.0


## Lite combat: player never issues follow/attack/defend. Map `combat_role` onto the
## existing AI modes (tank guards, damage/control press, support/healer follow).
static func lite_mode_for(c: Creature) -> String:
	match role_of(c):
		"tank":
			return "defend"
		"damage", "control":
			return "attack"
		_:
			return "follow"


static func take_turn(cb: Combat, c: Creature, mode: String) -> void:
	if cb.is_lite():
		mode = lite_mode_for(c)
	elif not mode in Combat.MODES:
		mode = "follow"
	var pc := cb.pc()
	var role := role_of(c)
	cb.ai_say(c, "role", "%s 以%s身份行动。" % [c.name, Zh.role(role)])

	if should_yield(cb, c):
		cb.ai_say(c, "yield", "%s 见%s倒地不起、局势已无可挽回，高声认输！" % [c.name, pc.name], {"type": "ai_yield", "id": c.id})
		cb.act_yield()
		return

	_try_heal(cb, c, mode, role)
	if cb.outcome != "":
		return

	if not cb.is_lite() and mode == "defend" and pc != null and pc.is_conscious() and pc != c:
		var gf := _usable_feature(c, "guard", cb)
		if not gf.is_empty():
			cb.act_feature(c, gf.id, pc.id)

	if c.concentration.is_empty():
		_try_concentration(cb, c, mode, role)
	if not cb.can_act("action") or cb.outcome != "":
		return

	var low := _is_low(c)
	if low and _self_preserve(cb, c):
		return

	var target := pick_target(cb, c, mode)
	if target == null:
		if mode == "defend":
			cb.act_dodge(c)
		return
	if role == "tank" and not low and cb.hazard_shove(c, target):
		return
	var choice := best_offense(cb, c, target, _allow_offensive_slots(c, role, mode))
	if low and not cb.last_stand_active():
		var ranged := _best_ranged_attack(cb, c, target)
		if not ranged.is_empty() and choice.kind == "attack":
			choice = {"kind": "attack", "id": ranged.id, "ev": 0.0}
	if not cb.is_lite() and role == "support" and float(choice.ev) < HELP_MIN_EV and pc != null and pc != c and pc.is_conscious():
		cb.act_help(c, pc.id)
		return
	if choice.kind == "feature":
		cb.act_feature(c, choice.id, target.id)
	else:
		cb.act_attack(c, target.id, choice.id)


# --- roles -------------------------------------------------------------------

## Pack tag first (aliases accepted), then the class, then the stat block.
static func role_of(c: Creature) -> String:
	var tag := c.combat_role.to_lower()
	tag = str(ROLE_ALIASES.get(tag, tag))
	if tag == "support" and _has_ally_heal(c):
		return "healer"
	if tag in ROLES:
		return tag
	var cls := str(c.data.get("class", "")).to_lower()
	if CLASS_ROLE.has(cls):
		return str(CLASS_ROLE[cls])
	return role_from_stats(c)


static func role_from_stats(c: Creature) -> String:
	if _has_ally_heal(c):
		return "healer"
	if not c.feature("protection").is_empty() or _has_type(c, "guard"):
		return "tank"
	if c.ac() >= 17 or (c.ac() >= 16 and c.ability_mod("con") >= 2):
		return "tank"
	if _has_type(c, "save_condition"):
		return "control"
	if _has_type(c, "buff"):
		return "support"
	return "damage"


static func _has_type(c: Creature, type: String) -> bool:
	for f in c.features:
		if str(f.get("type", "")) == type:
			return true
	return false


static func _has_ally_heal(c: Creature) -> bool:
	for f in c.features:
		if str(f.get("type", "")) == "heal" and str(f.get("target", "")) != "self":
			return true
	return false


# --- assessment ----------------------------------------------------------------

## Expected damage `a` deals to `t` with one action (slots allowed).
static func expected_damage(cb: Combat, a: Creature, t: Creature) -> float:
	if a == null or t == null or not a.can_take_actions():
		return 0.0
	return float(best_offense(cb, a, t, true).ev)


## Average expected damage per round `a` deals to its living opponents.
static func damage_per_round(cb: Combat, a: Creature) -> float:
	var foes := cb.opponents_of(a)
	if foes.is_empty():
		return 0.0
	var total := 0.0
	for f in foes:
		total += expected_damage(cb, a, f)
	return total / foes.size()


## How dangerous a creature is to the other side: its expected damage per round.
static func threat_of(cb: Combat, foe: Creature) -> float:
	if foe == null or not foe.is_conscious():
		return 0.0
	return damage_per_round(cb, foe)


## Rounds the party needs to win divided by rounds it needs to lose; above 1 the party is losing.
static func outlook(cb: Combat) -> float:
	var party_hp := 0.0
	var party_dpr := 0.0
	for p in cb.living(cb.party()):
		party_hp += p.hp
		party_dpr += damage_per_round(cb, p)
	var foe_hp := 0.0
	var foe_dpr := 0.0
	for f in cb.living(cb.enemies()):
		foe_hp += f.hp
		foe_dpr += damage_per_round(cb, f)
	for w in cb.reinforcements:
		foe_hp += w.creature.hp
	if foe_hp <= 0.0:
		return 0.0
	if party_hp <= 0.0:
		return 99.0
	var to_win := foe_hp / maxf(party_dpr, 0.1)
	var to_lose := party_hp / maxf(foe_dpr, 0.1)
	return to_win / to_lose


## The conscious foe named by the encounter's surrender rule, or null.
static func surrender_target(cb: Combat) -> Creature:
	if cb.surrender_rule.is_empty():
		return null
	var ref := str(cb.surrender_rule.get("ref", ""))
	for f in cb.living(cb.enemies()):
		if str(f.data.get("id", f.id)) == ref:
			return f
	return null


## Damage still needed before the surrender foe gives up.
static func surrender_gap(cb: Combat, t: Creature) -> int:
	var at := floori(float(t.max_hp) * float(cb.surrender_rule.get("hp_fraction", 0.5)))
	return maxi(t.hp - at, 0)


static func party_dpr(cb: Combat) -> float:
	var total := 0.0
	for p in cb.living(cb.party()):
		total += damage_per_round(cb, p)
	return total


## True when someone in the party could still heal `t` (an ally heal feature or a healing item).
static func party_can_heal(cb: Combat, t: Creature) -> bool:
	if heal_item(cb) != "":
		return true
	for p in cb.living(cb.party()):
		if not p.can_take_actions():
			continue
		for f in p.features:
			if str(f.get("type", "")) != "heal" or not p.can_use_feature(f.id):
				continue
			if str(f.get("target", "")) == "self" and p != t:
				continue
			return true
	return false


static func should_yield(cb: Combat, c: Creature) -> bool:
	var pc := cb.pc()
	if pc == null or pc == c or pc.dead or pc.hp > 0 or pc.stable:
		return false
	if party_can_heal(cb, pc):
		return false
	var st := surrender_target(cb)
	if st != null and surrender_gap(cb, st) <= party_dpr(cb):
		return false
	if outlook(cb) <= 1.0:
		return false
	if cb.last_stand_active():
		cb.ai_say(c, "last_stand", "%s 遵从死战令，绝不认输！" % c.name)
		return false
	return true


# --- healing -------------------------------------------------------------------

static func _heal_threshold(role: String, mode: String) -> float:
	var thr: float = ROLE_HEAL.get(role, DEFAULT_HEAL)
	match mode:
		"attack":
			return DEFAULT_HEAL if role == "healer" else 0.0
		"defend":
			return maxf(thr, 0.5)
	return thr


static func _pick_heal_target(cb: Combat, c: Creature, mode: String, role: String = "") -> Creature:
	var pc := cb.pc()
	var allies := cb.allies_of(c)
	var downed := allies.filter(func(x): return x.hp <= 0 and not x.dead)
	if not downed.is_empty():
		if pc in downed:
			return pc
		return downed[0]
	var thr := _heal_threshold(role if role != "" else role_of(c), mode)
	if thr <= 0.0:
		return null
	if mode == "defend":
		if pc != null and pc.hp < pc.max_hp * thr:
			return pc
		return c if c.hp < c.max_hp * DEFAULT_HEAL else null
	var worst: Creature = null
	for a in allies:
		if a.hp < a.max_hp * thr and (worst == null or float(a.hp) / a.max_hp < float(worst.hp) / worst.max_hp):
			worst = a
	return worst


## First usable healing item in the shared inventory ("" when none).
static func heal_item(cb: Combat) -> String:
	for item_id in cb.inventory:
		if int(cb.inventory[item_id]) <= 0:
			continue
		var use: Dictionary = cb.item_defs.get(item_id, {}).get("use", {})
		if use.has("heal"):
			return str(item_id)
	return ""


static func _try_heal(cb: Combat, c: Creature, mode: String, role: String) -> void:
	# Self-only heals (Second Wind) are free value at half HP.
	if c.hp * 2 <= c.max_hp:
		var sf := _heal_feature(cb, c, c, true)
		if not sf.is_empty():
			cb.act_feature(c, sf.id, c.id)
	var t := _pick_heal_target(cb, c, mode, role)
	if t == null:
		return
	var hf := _heal_feature(cb, c, t)
	if not hf.is_empty():
		cb.act_feature(c, hf.id, t.id)
		return
	if t.hp > 0 and (mode == "attack" or t.hp > t.max_hp * POTION_THRESHOLD):
		return
	var item := heal_item(cb)
	if item == "":
		return
	var kind := str(cb.item_defs[item].use.get("action", "action"))
	if cb.can_act(kind):
		cb.act_item(c, item, t.id)


## Best heal feature `c` can use on `t` right now; bonus actions first. `self_only` picks only
## features that target the user.
static func _heal_feature(cb: Combat, c: Creature, t: Creature, self_only: bool = false) -> Dictionary:
	var best := {}
	for f in c.features:
		if str(f.get("type", "")) != "heal" or not c.can_use_feature(f.id):
			continue
		var is_self := str(f.get("target", "")) == "self"
		if (self_only and not is_self) or (is_self and t != c):
			continue
		if not cb.can_act(str(f.get("action", "action"))):
			continue
		if best.is_empty() or (str(f.get("action", "")) == "bonus" and str(best.get("action", "")) != "bonus"):
			best = f
	return best


# --- concentration -------------------------------------------------------------

static func _try_concentration(cb: Combat, c: Creature, mode: String, role: String) -> void:
	var pc := cb.pc()
	if cb.round_num <= 2:
		var bf := _usable_feature(c, "buff", cb)
		if not bf.is_empty() and (mode == "attack" or _total_slots(c) >= 2):
			cb.act_feature(c, bf.id, pc.id if pc != null and pc.is_conscious() else c.id)
			return
	if not role in ["control", "support"] and mode != "attack":
		return
	var cf := _usable_feature(c, "save_condition", cb)
	if cf.is_empty():
		return
	var foes := cb.opponents_of(c)
	var best: Creature = null
	var best_threat := -1.0
	for f in foes:
		if f.has_condition(str(cf.get("condition", ""))) or str(cf.get("condition", "")) in f.condition_immunities:
			continue
		if cf.has("creature_type") and f.creature_type != str(cf.creature_type):
			continue
		var th := threat_of(cb, f)
		if th > best_threat:
			best_threat = th
			best = f
	# Not worth a slot on something one more hit will drop.
	if best != null and (foes.size() >= 2 or best.hp > expected_damage(cb, c, best) * 2.0):
		cb.act_feature(c, cf.id, best.id)


# --- self-preservation -----------------------------------------------------------

static func _is_low(c: Creature) -> bool:
	return c.hp <= c.max_hp * RETREAT_FRACTION


## Low on HP: break away from melee (Disengage, then step back) or Dodge. Returns true when it
## used the action. Never when the companion is the last one standing or under the 死战令.
static func _self_preserve(cb: Combat, c: Creature) -> bool:
	if cb.living(cb.party()).size() <= 1:
		return false
	if cb.last_stand_active():
		cb.ai_say(c, "last_stand", "%s 遵从死战令，绝不后退！" % c.name)
		return false
	if cb.is_engaged(c):
		if c.has_condition("grappled") or c.has_condition("restrained") or cb.moved:
			cb.note("%s 伤势过重，无法脱身，只能闪避自保。" % c.name, {"type": "ai_retreat", "id": c.id})
			cb.act_dodge(c)
			return true
		cb.note("%s 伤势过重，撤出前线。" % c.name, {"type": "ai_retreat", "id": c.id})
		cb.act_disengage(c)
		cb.act_withdraw(c)
		return true
	if not _best_ranged_attack(cb, c, null).is_empty() or _has_offensive_spell(c):
		return false
	cb.note("%s 伤势过重，闪避自保。" % c.name, {"type": "ai_retreat", "id": c.id})
	cb.act_dodge(c)
	return true


static func _has_offensive_spell(c: Creature) -> bool:
	for f in c.features:
		if str(f.get("type", "")) in ["spell_attack", "save_attack", "auto_damage"] and c.can_use_feature(f.id):
			return true
	return false


static func _best_ranged_attack(cb: Combat, a: Creature, t: Creature) -> Dictionary:
	var best := {}
	var best_ev := -1.0
	for atk in a.attacks:
		if int(atk.get("range", 5)) <= 5:
			continue
		var ev := Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk)
		if t != null:
			ev *= hit_chance(cb.attack_to_hit(a, atk), cb.effective_ac(t, atk))
		if ev > best_ev:
			best_ev = ev
			best = atk
	return best


# --- helpers --------------------------------------------------------------------

static func _total_slots(c: Creature) -> int:
	var n := 0
	for k in c.spell_slots:
		n += int(c.spell_slots[k])
	return n


static func _allow_offensive_slots(c: Creature, role: String, mode: String) -> bool:
	var n := _total_slots(c)
	if n == 0:
		return false
	match role:
		"healer":
			return mode == "attack" and n > 1
		"damage", "control":
			return mode == "attack" or n >= 2
	return mode == "attack"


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


# --- targeting -------------------------------------------------------------------

static func pick_target(cb: Combat, c: Creature, mode: String) -> Creature:
	var foes := cb.opponents_of(c)
	if foes.is_empty():
		return null
	var pc := cb.pc()
	if mode == "defend" and pc != null:
		var att := cb.by_id(cb.last_attacker_of.get(pc.id, ""))
		if att != null and att.is_conscious():
			return att
	var focus: Creature = null
	if pc != null and pc != c and pc.is_conscious():
		var f := cb.by_id(cb.last_target_of.get(pc.id, ""))
		if f != null and f.is_conscious() and not f.is_party():
			focus = f
	var t: Creature = null
	var sref := surrender_target(cb)
	if sref != null and not cb.last_stand_active() and (mode == "attack" or focus == null):
		cb.ai_say(c, "surrender", "%s 盯住 %s，逼其投降。" % [c.name, sref.name])
		t = sref
	if t == null and focus != null and mode != "attack":
		t = focus
	if t == null:
		t = _role_target(cb, c, role_of(c), foes)
	return _avoid_provoking(cb, c, t, sref)


static func _weakest(list: Array) -> Creature:
	var w: Creature = list[0]
	for f in list:
		if f.hp < w.hp:
			w = f
	return w


static func _most_threatening(cb: Combat, list: Array) -> Creature:
	var best: Creature = list[0]
	var best_t := -1.0
	for f in list:
		var th := threat_of(cb, f)
		if th > best_t:
			best_t = th
			best = f
	return best


static func _role_target(cb: Combat, c: Creature, role: String, foes: Array) -> Creature:
	var near := cb.engaged_with(c)
	match role:
		"tank":
			var hurt := cb.living(cb.allies_of(c)).filter(func(x): return x != c)
			hurt.sort_custom(func(a, b): return float(a.hp) / a.max_hp < float(b.hp) / b.max_hp)
			for ally in hurt:
				var att := cb.by_id(cb.last_attacker_of.get(ally.id, ""))
				if att != null and att.is_conscious() and not att.is_party():
					return att
			return _most_threatening(cb, near if not near.is_empty() else foes)
		"damage":
			var kills: Array = []
			for f in foes:
				var atk := best_attack(cb, c, f)
				var hit_dmg := 0.0
				if not atk.is_empty():
					hit_dmg = (Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(c, atk)) * cb.attack_sequence(c, atk).size()
				if f.hp <= hit_dmg:
					kills.append(f)
			if not kills.is_empty():
				return _most_threatening(cb, kills)
		"control":
			return _most_threatening(cb, foes)
	return _weakest(near if not near.is_empty() else foes)


## An engaged companion does not walk to a new melee target (that provokes opportunity attacks)
## unless the target is the surrender foe.
static func _avoid_provoking(cb: Combat, c: Creature, t: Creature, sref: Creature) -> Creature:
	if t == null or t == sref:
		return t
	var near := cb.engaged_with(c)
	if near.is_empty() or t in near:
		return t
	var choice := best_offense(cb, c, t, false)
	if choice.kind == "attack" and int(cb._pick_attack(c, str(choice.id)).get("range", 5)) <= 5:
		return _weakest(near)
	return t


static func hit_chance(to_hit: int, ac: int) -> float:
	return clampf((21.0 - (ac - to_hit)) / 20.0, 0.05, 0.95)


# --- forecasts for the combat UI (read-only) ---------------------------------------

## Advantage (+1), disadvantage (-1) or neither (0) the attack would most likely roll with.
## Read-only approximation of Combat._attack_adv, which also spends reactions.
static func adv_estimate(cb: Combat, a: Creature, t: Creature, atk: Dictionary) -> int:
	var melee := int(atk.get("range", 5)) <= 5
	var adv := t.has_condition("marked") or a.has_mode(["attack"], "adv") or a.has_condition("invisible")
	var dis := a.has_mode(["attack"], "dis") or (t.has_condition("dodging") and t.can_take_actions()) or t.has_condition("invisible")
	for cond in ["unconscious", "paralyzed", "stunned", "restrained", "petrified", "blinded"]:
		if t.has_condition(cond):
			adv = true
	if t.has_condition("prone"):
		if melee:
			adv = true
		else:
			dis = true
	for cond in ["poisoned", "prone", "blinded", "restrained", "frightened"]:
		if a.has_condition(cond):
			dis = true
	if not melee and cb.is_engaged(a):
		dis = true
	if adv == dis:
		return 0
	return 1 if adv else -1


## {hit, ev}: chance one swing hits and expected damage of the whole Attack action.
static func attack_forecast(cb: Combat, a: Creature, t: Creature, atk: Dictionary) -> Dictionary:
	var p := hit_chance(cb.attack_to_hit(a, atk), cb.effective_ac(t, atk))
	match adv_estimate(cb, a, t, atk):
		1:
			p = 1.0 - (1.0 - p) * (1.0 - p)
		-1:
			p = p * p
	var per := maxf(Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk), 0.0)
	return {"hit": p, "ev": p * per * cb.attack_sequence(a, atk).size()}


## The foe the PC most likely wants next: their last target while it stands, else the biggest threat.
static func suggested_target(cb: Combat) -> Creature:
	var pc := cb.pc()
	if pc == null:
		return null
	var foes := cb.opponents_of(pc)
	if foes.is_empty():
		return null
	var last := cb.by_id(cb.last_target_of.get(pc.id, ""))
	if last != null and last in foes:
		return last
	return _most_threatening(cb, foes)


## Party members whose last attack went at `t`.
static func attackers_on(cb: Combat, t: Creature) -> Array:
	return cb.living(cb.party()).filter(func(p): return cb.last_target_of.get(p.id, "") == t.id)


static func best_attack(cb: Combat, a: Creature, t: Creature) -> Dictionary:
	if a.attacks.is_empty():
		return {}
	var best: Dictionary = a.attacks[0]
	var best_ev := -1.0
	for atk in a.attacks:
		var ev := hit_chance(cb.attack_to_hit(a, atk), cb.effective_ac(t, atk)) * (Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk))
		if ev > best_ev:
			best_ev = ev
			best = atk
	return best


static func _attack_ev(cb: Combat, a: Creature, t: Creature, atk: Dictionary) -> float:
	var ev := hit_chance(cb.attack_to_hit(a, atk), cb.effective_ac(t, atk)) * (Dice.average(str(atk.get("damage", "1"))) + cb.attack_damage_bonus(a, atk))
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
				ev = hit_chance(cb.spell_attack_bonus(a, f), cb.effective_ac(t, {"range": int(f.get("range", 60))})) * Dice.average(SpellBook.dice_for(f, "damage", a.level, int(f.get("slot_level", 0))))
				if cb.is_engaged(a):
					ev *= 0.7
			"auto_damage":
				ev = int(f.get("darts", 1)) * Dice.average(str(f.damage))
			_:
				continue
		if ev > best.ev:
			best = {"kind": "feature", "id": f.id, "ev": ev}
	return best
