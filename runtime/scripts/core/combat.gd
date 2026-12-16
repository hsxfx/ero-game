class_name Combat
extends RefCounted
## Turn-based SRD 5.1 combat (theatre of the mind; no grid).
##
## Pack/runtime `profile` is `"full"` (银枝 demo) or `"lite"` (暗红王座 ADV fights).
## Full: each turn a creature has one action, one bonus action and one reaction per round.
## The player drives only the PC; companions act through CompanionAI according to
## their follow mode; monsters use a simple threat heuristic.
## Positioning is abstracted as melee *engagement*: a melee attack engages attacker and
## target. Leaving engagement (attacking someone else in melee, or Withdraw) provokes
## opportunity attacks unless the mover took the Disengage action. Ranged attacks made
## while engaged have disadvantage.
##
## Lite keeps d20+mod vs AC, HP, damage, initiative, the round log, yield/injury, and
## one action per turn (攻击 / 技能 / 物品 / 防御). Companions auto-act from `combat_role`.
## Lite drops opportunity/engagement/disengage, bonus/reaction economy, legendary/lair/
## boss phases, terrain tiles, and player-issued companion orders.
## Attacks and in-fight saves do not use the scene story floor (house_story_checks).

signal changed
signal finished(outcome: String)

const MODES := ["follow", "attack", "defend"]
const PROFILE_FULL := "full"
const PROFILE_LITE := "lite"
const PROFILES := [PROFILE_FULL, PROFILE_LITE]
## Lite fights are authored as 3–5 round story beats (validator warns above 3 enemies).
const LITE_ROUND_BUDGET := 5
const LITE_ENEMY_CAP := 3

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
## The PC walks an evil track (good_evil at or below the alignment threshold); only then can
## `last_stand` (the 死战令 order) stop companions from retreating or yielding.
var evil_track := false
var last_stand := false
## Once-per-fight AI remarks already logged, keyed "<creature id>:<topic>".
var ai_notes := {}
## Encounter `boss` block: {ref, intro_bark, phases[], legendary {per_round, actions[]}, lair {actions[]}}.
var boss_rule := {}
## Encounter `terrain`: [{id, kind: fire | deep_water | cover, name, active, ...}] (copied; phases toggle `active`).
var terrain: Array = []
## Character data for creatures a boss phase can summon (ref -> pack character dict).
var bestiary := {}
var legendary_max := 0
var legendary_points := 0
var phases_done := {}
var _summoned := 0
## `"full"` SRD (default, 银枝) or `"lite"` ADV (暗红王座).
var profile := PROFILE_FULL


func _init(p_dice: Dice) -> void:
	dice = p_dice


## Pack default, then an encounter-level `combat` override. Unknown values become full.
static func normalize_profile(value: String) -> String:
	var v := value.strip_edges().to_lower()
	return v if v in PROFILES else PROFILE_FULL


static func resolve_profile(pack_profile: String, encounter: Dictionary = {}) -> String:
	if encounter.has("combat"):
		return normalize_profile(str(encounter.combat))
	return normalize_profile(pack_profile)


func is_lite() -> bool:
	return profile == PROFILE_LITE


func setup(party: Array, enemies: Array, p_encounter: Dictionary = {}) -> void:
	encounter = p_encounter
	if p_encounter.has("combat"):
		profile = normalize_profile(str(p_encounter.combat))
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
	if is_lite():
		boss_rule = {}
		terrain = []
		legendary_max = 0
		legendary_points = 0
		return
	boss_rule = encounter.get("boss", {})
	terrain = []
	for t in encounter.get("terrain", []):
		var tt: Dictionary = t.duplicate(true)
		tt.active = bool(t.get("active", true))
		terrain.append(tt)
	legendary_max = int(boss_rule.get("legendary", {}).get("per_round", 0))
	legendary_points = legendary_max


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
	_say("%s 加入战斗！（先攻 %d）" % [c.name, initiative[c.id]], {"type": "arrive", "id": c.id})
	_boss_intro()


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
		_say("%s 扔下武器，投降了！" % t.name, {"type": "surrender", "id": t.id})
		_say("战斗结束：敌方投降。", {"type": "end", "outcome": outcome})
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


func last_stand_active() -> bool:
	return evil_track and last_stand


func note(msg: String, ev: Dictionary = {}) -> void:
	_say(msg, ev)


## Logs an AI remark at most once per fight for each creature and topic.
func ai_say(c: Creature, topic: String, msg: String, ev: Dictionary = {}) -> void:
	var key := "%s:%s" % [c.id, topic]
	if ai_notes.has(key):
		return
	ai_notes[key] = true
	_say(msg, ev)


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
		_say("%s 投先攻：%d（%s）" % [c.name, initiative[c.id], Srd.fmt_mod(bonus)])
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
	_say("—— 第 1 轮 ——")
	_boss_intro()
	if not terrain.is_empty():
		_ref(["house_terrain"])
		_say("地形：" + "；".join(terrain.map(func(t): return terrain_text(t))))
	_round_start()
	_next_turn()


func _check_outcome() -> bool:
	if outcome != "":
		return true
	if living(enemies()).is_empty() and not reinforcements.is_empty():
		var next_round := 999
		for w in reinforcements:
			next_round = mini(next_round, int(w.round))
		_say("下一波敌人提前赶到！")
		_arrivals(next_round)
	var hero := pc()
	if hero != null and hero.dead:
		outcome = "death"
	elif living(enemies()).is_empty():
		outcome = "victory"
	elif living(party()).is_empty():
		outcome = "defeat"
	if outcome != "":
		_say("战斗结束：%s。" % Zh.outcome(outcome), {"type": "end", "outcome": outcome})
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
			_say("%s 被包扎好伤口（1 生命值）。" % c.name)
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
		if not is_lite():
			_legendary_after(prev)
			if _check_outcome():
				return
	for _i in order.size() + 1:
		turn_index += 1
		if turn_index >= order.size():
			turn_index = 0
			round_num += 1
			_say("—— 第 %d 轮 ——" % round_num)
			_arrivals(round_num)
			_round_start()
			if _check_outcome():
				return
		var c := current()
		if c == null or c.dead:
			continue
		action_used = false
		bonus_used = false
		moved = false
		reaction_ready[c.id] = true
		disengaged.erase(c.id)
		c.remove_condition("dodging")
		if c == boss():
			legendary_points = legendary_max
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
			_say("%s 处于%s状态，失去本回合。" % [c.name, Zh.condition(why)])
			_end_turn_effects(c)
			if _check_outcome():
				return
			continue
		changed.emit()
		return
	_check_outcome()


func _start_turn_effects(c: Creature) -> void:
	if c.has_condition("in_water") and c.can_take_actions():
		_ref(["house_terrain", "ability_checks"])
		var r := RulesChecks.ability_check(c, "str", "athletics", water_dc(), dice)
		action_used = true
		if r.success:
			c.remove_condition("in_water")
			_say("%s 爬回岸上（运动 %d 对难度 %d），用掉了动作。" % [c.name, r.total, r.dc])
		else:
			_say("%s 在水里挣扎，没能爬上来（运动 %d 对难度 %d）。" % [c.name, r.total, r.dc])
	if c.has_condition("prone") and not (c.has_condition("grappled") or c.has_condition("restrained")) and c.can_take_actions():
		c.remove_condition("prone")
		moved = true
		_ref(["conditions"])
		_say("%s 站起身（消耗一半移动力）。" % c.name)


func _end_turn_effects(c: Creature) -> void:
	for cond in c.condition_meta.keys():
		var meta: Dictionary = c.condition_meta[cond]
		var ability := str(meta.get("repeat_save", ""))
		if ability != "" and c.is_conscious():
			var sv := RulesChecks.saving_throw(c, ability, int(meta.get("dc", 10)), dice)
			_ref(["saving_throws", "conditions"])
			if sv.success:
				c.remove_condition(cond)
				_say("%s 摆脱了%s（%s豁免 %d 对难度 %d）。" % [c.name, Zh.condition(cond), Zh.ability(ability), sv.total, sv.dc])
				_drop_conc_target(str(meta.get("conc", "")), c.id)
			else:
				_say("%s 仍处于%s（%s豁免 %d 对难度 %d）。" % [c.name, Zh.condition(cond), Zh.ability(ability), sv.total, sv.dc])
		elif meta.has("rounds"):
			meta.rounds = int(meta.rounds) - 1
			if int(meta.rounds) <= 0:
				c.remove_condition(cond)
				_say("%s 不再%s。" % [c.name, Zh.condition(cond)])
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
			_end_concentration(c, "持续时间结束")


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
		_say("%s 的死亡豁免掷出天然 20，恢复 1 生命值！" % c.name)
		return
	if n == 1:
		c.death_failures += 2
	elif n >= 10:
		c.death_successes += 1
	else:
		c.death_failures += 1
	_say("%s 死亡豁免：%d（成功 %d，失败 %d）" % [c.name, n, c.death_successes, c.death_failures])
	if c.death_failures >= 3:
		c.dead = true
		_say("%s 死去了。" % c.name, {"type": "death", "id": c.id})
	elif c.death_successes >= 3:
		c.stable = true
		_say("%s 伤势稳定了。" % c.name)


# --- damage & concentration -------------------------------------------------

## Applies typed damage (resistance/vulnerability/immunity), concentration checks
## and down/death reporting. Returns the damage actually taken.
func deal_damage(src: Creature, t: Creature, amount: int, damage_type: String, crit: bool = false) -> int:
	var adj := t.adjust_damage(amount, damage_type)
	if adj != amount:
		_ref(["damage_resistance"])
		var how := "免疫" if adj == 0 else ("抗性" if adj < amount else "易伤")
		_say("%s 对%s伤害%s（%d → %d）。" % [t.name, Zh.damage(damage_type), how, amount, adj])
	var was_up := t.is_conscious()
	if _pulls_blow(src, t, adj):
		adj = t.hp + t.temp_hp - 1
		_say("%s 收住力道，给 %s 留了一条活路。" % [src.name, t.name], {"type": "pulled_blow", "id": t.id})
	var dealt := t.take_damage(adj, crit)
	_check_phases()
	_check_surrender(t)
	if src != null:
		last_target_of[src.id] = t.id
		last_attacker_of[t.id] = src.id
	if was_up and not t.is_conscious():
		_say("%s %s！" % [t.name, "死了" if t.dead else "倒地昏迷"], {"type": "down", "id": t.id})
		_disengage_all(t)
		if t.is_party():
			_ref(["dropping_to_0_hp"])
	if not t.concentration.is_empty():
		if not t.is_conscious():
			_end_concentration(t, "被击倒")
		elif dealt > 0:
			var dc := maxi(10, floori(dealt / 2.0))
			var sv := RulesChecks.saving_throw(t, "con", dc, dice)
			_ref(["concentration"])
			if not sv.success:
				_end_concentration(t, "体质豁免 %d 对难度 %d" % [sv.total, dc])
			else:
				_say("%s 维持住专注（体质豁免 %d 对难度 %d）。" % [t.name, sv.total, dc])
	return dealt


## Companions knock the surrender foe down to 1 HP instead of killing it outright (SRD: a melee
## attacker may knock a creature out rather than kill it), so the fight can end in surrender.
## The PC decides for themself; the 死战令 order turns this off.
func _pulls_blow(src: Creature, t: Creature, amount: int) -> bool:
	if src == null or not src.is_party() or src.kind == "pc" or last_stand_active():
		return false
	if surrender_rule.is_empty() or outcome != "" or t.is_party() or t.hp <= 1:
		return false
	if str(t.data.get("id", t.id)) != str(surrender_rule.get("ref", "")):
		return false
	return amount >= t.hp + t.temp_hp


func _start_concentration(a: Creature, f: Dictionary, targets: Array) -> void:
	if not a.concentration.is_empty():
		_end_concentration(a, "施放了新法术")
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
		_say("%s 失去对「%s」的专注（%s）。" % [a.name, conc.name, reason])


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
	if is_lite():
		return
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
	if is_lite():
		return
	var foes := engaged_with(c).filter(func(o): return o != keep)
	if foes.is_empty():
		return
	if disengaged.get(c.id, false):
		_say("%s 抽身离开（撤离）。" % c.name)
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
	if is_lite():
		return
	if not reaction_ready.get(o.id, true) or not o.can_take_actions() or o.has_condition("in_water"):
		return
	var atk := melee_attack_of(o)
	if atk.is_empty():
		return
	reaction_ready[o.id] = false
	_ref(["opportunity_attacks", "reactions"])
	_say("%s 对 %s 发动借机攻击！" % [o.name, c.name])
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
		dis.append("闪避")
	for cond in ["unconscious", "paralyzed", "stunned", "restrained", "petrified", "blinded"]:
		if t.has_condition(cond):
			adv.append("目标%s" % Zh.condition(cond))
			break
	if t.has_condition("prone"):
		if melee:
			adv.append("目标倒地")
		else:
			dis.append("目标倒地")
	if t.has_condition("marked"):
		adv.append("光导箭")
		t.remove_condition("marked")
	if t.has_condition("invisible"):
		dis.append("目标隐形")
	if a.has_condition("invisible"):
		adv.append("攻击者未被察觉")
	for cond in ["poisoned", "prone", "blinded", "restrained", "frightened"]:
		if a.has_condition(cond):
			dis.append("自身%s" % Zh.condition(cond))
	if not melee and not is_lite() and is_engaged(a):
		dis.append("5 尺内有敌人")
	if a.has_mode(["attack"], "adv"):
		adv.append("效果")
	if a.has_mode(["attack"], "dis"):
		dis.append("效果")
	if not a.feature("pack_tactics").is_empty():
		var buddies := living(allies_of(a)).filter(func(x): return x != a)
		if not buddies.is_empty():
			adv.append("群体战术")
	var guard: String = guardian_of.get(t.id, "")
	if not is_lite() and guard != "" and guard != a.id:
		var g := by_id(guard)
		if g != null and g.can_take_actions() and reaction_ready.get(guard, true):
			dis.append("守护（%s）" % g.name)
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
	var melee := int(atk.get("range", 5)) <= 5
	var ac := effective_ac(t, atk)
	if ac > t.ac():
		_ref(["cover"])
		bonus_txt += "（目标有掩护 +%d）" % (ac - t.ac())
	var hit := nat != 1 and (nat == 20 or total >= ac)
	var crit := nat == 20
	if hit and melee and (t.has_condition("unconscious") or t.has_condition("paralyzed")):
		crit = true
	var res := {"type": "attack", "attacker": a.id, "target": t.id, "attack": atk.get("id", ""),
		"natural": nat, "rolls": r.rolls, "to_hit": to_hit, "total": total, "ac": ac,
		"hit": hit, "crit": crit, "damage": 0, "adv": advinfo}
	var advtxt := bonus_txt
	if advinfo.mode == Dice.Adv.ADVANTAGE:
		advtxt += "（优势：%s）" % "、".join(advinfo.adv)
	elif advinfo.mode == Dice.Adv.DISADVANTAGE:
		advtxt += "（劣势：%s）" % "、".join(advinfo.dis)
	if melee:
		_engage(a, t)
	if hit:
		if crit:
			_ref(["critical_hits"])
		var dr := dice.roll(str(atk.get("damage", "1d4")), {}, crit)
		var extra := 0
		var extra_txt := ""
		if str(atk.get("ability", "")) != "spell":
			for md in a.modifier_dice(["damage"]):
				var x: int = dice.roll(str(md.die), {}, crit).total
				extra += x
				extra_txt += "，含 %s +%d" % [md.label, x]
		var dmg: int = maxi(dr.total + extra + attack_damage_bonus(a, atk), 0)
		a.modifier_total(["damage"], true)
		_say("%s 用%s%s %s：%d%s 对护甲 %d —— %d 点%s伤害%s。" % [
			a.name, atk.get("name", "攻击"), "重击" if crit else "命中", t.name, total, advtxt, ac,
			dmg, Zh.damage(str(atk.get("damage_type", ""))), ("（%s）" % extra_txt.substr(1)) if extra_txt != "" else ""], res)
		res.damage = deal_damage(a, t, dmg, str(atk.get("damage_type", "")), crit)
		if t.is_conscious() and atk.has("on_hit"):
			_apply_on_hit(a, t, atk.on_hit)
	else:
		_say("%s 用%s攻击 %s 未命中：%d%s 对护甲 %d。" % [a.name, atk.get("name", "攻击"), t.name, total, advtxt, ac], res)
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
			_say("%s 抵抗了%s（%s豁免 %d 对难度 %d）。" % [t.name, Zh.condition(cond), Zh.ability(str(oh.save)), sv.total, sv.dc])
			return
	var meta := {"source": a.id}
	if oh.get("repeat_save", false):
		meta.repeat_save = str(oh.save)
		meta.dc = int(oh.get("dc", 10))
	if int(oh.get("rounds", 0)) > 0:
		meta.rounds = int(oh.rounds)
	if t.add_condition(cond, meta if meta.size() > 1 else {}):
		_ref(["conditions"])
		_say("%s 陷入%s！" % [t.name, Zh.condition(cond)], {"type": "condition", "id": t.id, "condition": cond})
	else:
		_say("%s 免疫%s。" % [t.name, Zh.condition(cond)])


func resolve_save_feature(a: Creature, t: Creature, f: Dictionary, slot_level: int = 0) -> Dictionary:
	_ref(["saving_throws", "spellcasting"])
	var ab := str(f.get("ability", "wis"))
	var dc := a.spell_save_dc(ab)
	var sv := save_throw(t, str(f.save), dc, f.get("ignores_cover", false))
	var expr := SpellBook.dice_for(f, "damage", a.level, slot_level)
	var dmg := 0
	if not sv.success:
		dmg = dice.roll(expr).total
	elif f.get("half_on_save", false):
		dmg = floori(dice.roll(expr).total / 2.0)
	_say("%s 对 %s 施放「%s」：%s豁免 %d 对难度 %d —— %s，%d 点%s伤害。" % [
		a.name, t.name, f.get("name", f.id), Zh.ability(str(f.save)), sv.total, dc,
		"豁免成功" if sv.success else "豁免失败", dmg, Zh.damage(str(f.get("damage_type", "")))],
		{"type": "save_attack", "attacker": a.id, "target": t.id, "save": sv, "damage": dmg})
	var dealt := deal_damage(a, t, dmg, str(f.get("damage_type", "")))
	return {"save": sv, "damage": dealt}


func resolve_heal_feature(a: Creature, t: Creature, f: Dictionary, slot_level: int = 0) -> int:
	var vars := {"level": a.level, "mod": a.ability_mod(str(f.get("ability", "wis")))}
	var amt: int = dice.roll(SpellBook.dice_for(f, "heal", a.level, slot_level), vars).total
	var healed := t.heal(amt)
	_say("%s 对 %s 使用「%s」，恢复 %d 生命值。" % [a.name, t.name, f.get("name", f.id), healed], {"type": "heal", "source": a.id, "target": t.id, "amount": healed})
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
	var lvl_txt := "（%d 环法术位）" % slot_level if slot_level > int(f.get("spell_level", 0)) and slot_level > 0 else ""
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
			_say("%s 施放「%s」%s：%d 枚飞弹射向 %s。" % [a.name, f.get("name", f.id), lvl_txt, darts, t.name])
			for _i in darts:
				if not t.is_conscious():
					break
				total += deal_damage(a, t, dice.roll(str(f.damage)).total, str(f.get("damage_type", "")))
			_say("%s 共受到 %d 点%s伤害。" % [t.name, total, Zh.damage(str(f.get("damage_type", "")))], {"type": "auto_damage", "attacker": a.id, "target": t.id, "damage": total})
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
			_say("%s 对 %s 施放「%s」%s。" % [a.name, "、".join(targets.map(func(x): return x.name)), f.get("name", f.id), lvl_txt])
		"save_condition":
			var targets := _spell_targets(a, f, t, slot_level)
			var held: Array = []
			var dc := a.spell_save_dc(str(f.get("ability", "wis")))
			for tt in targets:
				if f.has("creature_type") and tt.creature_type != str(f.creature_type):
					_say("%s 对 %s 施放「%s」—— 无效（对方不是%s）。" % [a.name, tt.name, f.get("name", f.id), Zh.creature_type(str(f.creature_type))])
					continue
				var sv := save_throw(tt, str(f.save), dc, f.get("ignores_cover", false))
				_ref(["saving_throws", "conditions"])
				if sv.success:
					_say("%s 对 %s 施放「%s」：%s豁免 %d 对难度 %d —— 被抵抗。" % [a.name, tt.name, f.get("name", f.id), Zh.ability(str(f.save)), sv.total, dc])
					continue
				var meta := {"source": a.id}
				if f.get("concentration", false):
					meta.conc = a.id
				if f.get("repeat_save", false):
					meta.repeat_save = str(f.save)
					meta.dc = dc
				if tt.add_condition(str(f.condition), meta):
					held.append(tt)
					_say("%s 对 %s 施放「%s」：%s豁免 %d 对难度 %d —— %s！" % [a.name, tt.name, f.get("name", f.id), Zh.ability(str(f.save)), sv.total, dc, Zh.condition(str(f.condition))],
						{"type": "condition", "id": tt.id, "condition": f.condition})
			if f.get("concentration", false) and not held.is_empty():
				_start_concentration(a, f, held)
				for tt in held:
					tt.condition_meta[str(f.condition)]["conc"] = a.id
		_:
			_say("%s 施放「%s」。" % [a.name, f.get("name", f.id)])


# --- generic actions (used by player and AI) ---------------------------------

func _spend(kind: String) -> bool:
	if is_lite() and kind == "bonus":
		kind = "action"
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
	if is_lite() and kind in ["bonus", "reaction"]:
		return not action_used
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
	_say("队伍认输了。", {"type": "end", "outcome": outcome})
	_finish()
	return true


func act_dodge(a: Creature) -> bool:
	if not _spend("action"):
		return false
	_ref(["dodge"])
	a.add_condition("dodging")
	_say("%s 采取闪避动作。" % a.name)
	changed.emit()
	return true


func act_disengage(a: Creature) -> bool:
	if is_lite():
		return false
	if not _spend("action"):
		return false
	_ref(["disengage", "opportunity_attacks"])
	disengaged[a.id] = true
	_say("%s 采取撤离动作。" % a.name)
	changed.emit()
	return true


## Moves out of melee reach; provokes opportunity attacks unless Disengaged.
func act_withdraw(a: Creature) -> bool:
	if is_lite():
		return false
	if moved or not is_engaged(a) or a.has_condition("grappled") or a.has_condition("restrained"):
		return false
	moved = true
	_say("%s 退出近战。" % a.name)
	_leave_melee(a, null)
	_check_outcome()
	changed.emit()
	return true


## Help action: the ally's next attack roll has advantage.
func act_help(a: Creature, ally_id: String) -> bool:
	if is_lite():
		return false
	var ally := by_id(ally_id)
	if ally == null or ally == a or not ally.is_conscious() or not _spend("action"):
		return false
	_ref(["help"])
	ally.add_modifier({"id": "help_" + a.id, "key": "attack", "mode": "adv", "uses": 1, "duration": "encounter", "label": "受 %s 协助" % a.name})
	_say("%s 采取协助动作：%s 的下一次攻击具有优势。" % [a.name, ally.name])
	changed.emit()
	return true


## Shove (SRD): Athletics vs the target's Athletics or Acrobatics; on a win the target is knocked prone.
func act_shove(a: Creature, target_id: String) -> bool:
	if is_lite():
		return false
	var t := by_id(target_id)
	if t == null or not t.is_conscious() or not _spend("action"):
		return false
	_ref(["contests", "conditions"])
	var t_skill := "acrobatics" if t.ability_mod("dex") > t.ability_mod("str") else "athletics"
	var r := RulesChecks.contest(a, "str", "athletics", t, "dex" if t_skill == "acrobatics" else "str", t_skill, dice)
	_engage(a, t)
	var water := active_hazard("deep_water")
	var fire := active_hazard("fire")
	if r.attacker_wins and not water.is_empty() and t.add_condition("in_water"):
		_ref(["house_terrain"])
		_disengage_all(t)
		_say("%s 把 %s 推进了%s（%d 对 %d）！" % [a.name, t.name, water.get("name", "深水"), r.attacker.total, r.defender.total], {"type": "condition", "id": t.id, "condition": "in_water"})
	elif r.attacker_wins:
		t.add_condition("prone")
		_say("%s 把 %s 推倒在地（%d 对 %d）。" % [a.name, t.name, r.attacker.total, r.defender.total], {"type": "condition", "id": t.id, "condition": "prone"})
		if not fire.is_empty():
			_ref(["house_terrain"])
			var dmg: int = dice.roll(str(fire.get("damage", "1d6"))).total
			_say("%s 摔进%s，受到 %d 点%s伤害！" % [t.name, fire.get("name", "火中"), dmg, Zh.damage(str(fire.get("damage_type", "fire")))], {"type": "hazard", "id": t.id})
			deal_damage(a, t, dmg, str(fire.get("damage_type", "fire")))
	else:
		_say("%s 没能推倒 %s（%d 对 %d）。" % [a.name, t.name, r.attacker.total, r.defender.total])
	changed.emit()
	return true


func act_feature(a: Creature, fid: String, target_id: String = "", slot_level: int = 0) -> bool:
	var f := a.feature(fid)
	if f.is_empty() or not a.can_use_feature(fid) or not a.can_take_actions():
		return false
	if is_lite() and str(f.get("type", "")) == "guard":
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
				_say("%s 护住 %s（守护）。" % [a.name, t.name])
			"buff":
				_feature_buff(a, f, t)
			_:
				_say("%s 使用「%s」。" % [a.name, f.get("name", fid)])
	_check_outcome()
	changed.emit()
	return true


## Class buffs (至圣斩, 吟游激励): modifiers last the encounter; `uses` on a modifier spends it on the next roll.
## An ally buff aimed at its own user goes to the first standing companion instead, when there is one.
func _feature_buff(a: Creature, f: Dictionary, t: Creature) -> void:
	if t == a and str(f.get("target", "")) != "self":
		for o in living(allies_of(a)):
			if o != a:
				t = o
				break
	var i := 0
	for m in f.get("modifiers", []):
		var mod: Dictionary = m.duplicate(true)
		mod.id = "%s_%s_%d" % [f.id, a.id, i]
		mod.source = a.id
		mod.duration = "encounter"
		t.add_modifier(mod)
		i += 1
	_say("%s 对 %s 使用「%s」。" % [a.name, t.name, f.get("name", f.id)] if t != a else "%s 使用「%s」。" % [a.name, f.get("name", f.id)])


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
		_say("%s 对 %s 使用%s：+%d 生命值。" % [a.name, t.name, def.get("name", item_id), amt])
	for e in use.get("modifiers", []):
		t.add_modifier(e)
	_check_outcome()
	changed.emit()
	return true


func _pick_attack(a: Creature, attack_id: String) -> Dictionary:
	if a.attacks.is_empty():
		return {"id": "unarmed", "name": "徒手打击", "ability": "str", "damage": "1", "damage_type": "bludgeoning"}
	if attack_id != "":
		for atk in a.attacks:
			if atk.get("id", "") == attack_id:
				return atk
	return a.attacks[0]


# --- terrain -----------------------------------------------------------------

func active_hazard(kind: String) -> Dictionary:
	for t in terrain:
		if str(t.get("kind", "")) == kind and t.active:
			return t
	return {}


func water_dc() -> int:
	var w := active_hazard("deep_water")
	return int(w.get("dc", 12)) if not w.is_empty() else 10


## One-line zh-CN description of a terrain feature for the log and the combat panel.
func terrain_text(t: Dictionary) -> String:
	var nm := str(t.get("name", ""))
	var off := "" if t.active else "（尚未出现）"
	match str(t.get("kind", "")):
		"fire":
			return "%s%s：近战中的人每轮%s豁免难度 %d，失败受 %s 点%s伤害；被推倒者直接摔进火里" % [nm, off, Zh.ability(str(t.get("save", "dex"))), int(t.get("dc", 12)), t.get("damage", "1d6"), Zh.damage(str(t.get("damage_type", "fire")))]
		"deep_water":
			return "%s%s：被推撞者落水，须用动作通过运动检定（难度 %d）才能爬上岸" % [nm, off, int(t.get("dc", 12))]
		"cover":
			var side: String = {"party": "你方", "hostile": "敌方", "both": "双方"}.get(str(t.get("side", "both")), "双方")
			var grade := "四分之三掩护 +5" if str(t.get("grade", "half")) == "three_quarters" else "半身掩护 +2"
			return "%s%s：%s未陷入近战时，远程攻击与敏捷豁免享有%s" % [nm, off, side, grade]
	return nm


## Cover bonus `t` has against ranged attacks and DEX saves (0 while engaged in melee).
func cover_bonus(t: Creature) -> int:
	if is_engaged(t):
		return 0
	var best := 0
	for c in terrain:
		if str(c.get("kind", "")) != "cover" or not c.active:
			continue
		var side := str(c.get("side", "both"))
		if side == "both" or (side == "party") == t.is_party():
			best = maxi(best, 5 if str(c.get("grade", "half")) == "three_quarters" else 2)
	return best


func effective_ac(t: Creature, atk: Dictionary) -> int:
	if int(atk.get("range", 5)) > 5:
		return t.ac() + cover_bonus(t)
	return t.ac()


## Saving throw with terrain applied (cover adds to DEX saves).
func save_throw(t: Creature, ability: String, dc: int, ignores_cover: bool = false) -> Dictionary:
	var cov := cover_bonus(t) if ability == "dex" and not ignores_cover else 0
	if cov > 0:
		_ref(["cover"])
		t.add_modifier({"id": "_cover_save", "key": "save.dex", "value": cov, "label": "掩护"})
	var sv := RulesChecks.saving_throw(t, ability, dc, dice)
	if cov > 0:
		t.remove_modifier("_cover_save")
	return sv


## Fire hits everyone brawling in melee at the start of each round after the first.
func _hazard_tick() -> void:
	var fire := active_hazard("fire")
	if fire.is_empty() or round_num <= 1:
		return
	var ability := str(fire.get("save", "dex"))
	var dc := int(fire.get("dc", 12))
	for c in living(combatants):
		if outcome != "":
			return
		if not is_engaged(c):
			continue
		var sv := save_throw(c, ability, dc)
		if sv.success:
			_say("%s 避开了%s的火舌（%s豁免 %d 对难度 %d）。" % [c.name, fire.get("name", "火焰"), Zh.ability(ability), sv.total, dc])
			continue
		var dmg: int = dice.roll(str(fire.get("damage", "1d6"))).total
		_say("%s 被%s燎到（%s豁免 %d 对难度 %d），受到 %d 点%s伤害。" % [c.name, fire.get("name", "火焰"), Zh.ability(ability), sv.total, dc, dmg, Zh.damage(str(fire.get("damage_type", "fire")))], {"type": "hazard", "id": c.id})
		deal_damage(null, c, dmg, str(fire.get("damage_type", "fire")))


func _set_hazard(id: String, on: bool) -> void:
	for t in terrain:
		if str(t.get("id", "")) == id and t.active != on:
			t.active = on
			_say("地形变化：%s" % terrain_text(t), {"type": "terrain", "id": id})


# --- boss fights -------------------------------------------------------------

## The standing creature the encounter's boss block is about (null when none or gone).
func boss() -> Creature:
	if boss_rule.is_empty():
		return null
	var ref := str(boss_rule.get("ref", ""))
	for c in combatants:
		if not c.dead and not c.is_party() and str(c.data.get("id", c.id)) == ref:
			return c
	return null


## Logs the boss's intro bark once, when it is first on the field (at the start or on arrival).
func _boss_intro() -> void:
	if is_lite():
		return
	var b := boss()
	if b == null or phases_done.has("intro"):
		return
	phases_done["intro"] = true
	_ref(["house_boss_fights"])
	if str(boss_rule.get("intro_bark", "")) != "":
		_say("◆ " + str(boss_rule.intro_bark), {"type": "bark", "id": b.id})


func _round_start() -> void:
	if outcome != "" or is_lite():
		return
	_hazard_tick()
	var b := boss()
	if b == null or not b.is_conscious() or outcome != "":
		return
	_check_phases()
	var lair: Array = boss_rule.get("lair", {}).get("actions", [])
	if not lair.is_empty() and b.can_take_actions():
		_ref(["lair_actions"])
		var act: Dictionary = lair[(round_num - 1) % lair.size()]
		_say("巢穴动作「%s」%s" % [act.get("name", ""), "：" + str(act.bark) if str(act.get("bark", "")) != "" else "。"], {"type": "lair", "id": str(act.get("id", ""))})
		_boss_action(b, act)


func _check_phases() -> void:
	if is_lite():
		return
	var b := boss()
	if b == null or not b.is_conscious() or outcome != "":
		return
	var phases: Array = boss_rule.get("phases", [])
	for i in phases.size():
		if phases_done.has(i):
			continue
		var ph: Dictionary = phases[i]
		var due := false
		if ph.has("at_hp_fraction"):
			due = float(b.hp) <= float(b.max_hp) * float(ph.at_hp_fraction)
		elif ph.has("at_round"):
			due = round_num >= int(ph.at_round)
		if due:
			phases_done[i] = true
			_enter_phase(b, ph, i)


func _enter_phase(b: Creature, ph: Dictionary, idx: int) -> void:
	_ref(["house_boss_fights"])
	_say("◆ " + str(ph.get("bark", "%s 改变了战法！" % b.name)), {"type": "phase", "id": b.id, "phase": str(ph.get("id", str(idx)))})
	var n := 0
	for e in ph.get("effects", []):
		n += 1
		match str(e.get("kind", "")):
			"modifier":
				var m: Dictionary = e.duplicate(true)
				m.erase("kind")
				m.id = "phase_%d_%d" % [idx, n]
				m.duration = "encounter"
				if not m.has("label"):
					m.label = str(ph.get("name", "阶段"))
				b.add_modifier(m)
			"heal":
				var amt := b.heal(dice.roll(str(e.get("amount", "1d6"))).total)
				_say("%s 恢复了 %d 点生命值。" % [b.name, amt])
			"cleanse":
				for cond in b.conditions.duplicate():
					if cond != "unconscious":
						b.remove_condition(cond)
				_say("%s 挣脱了身上的一切束缚。" % b.name)
			"summon":
				for _k in int(e.get("count", 1)):
					_summon(str(e.get("ref", "")))
			"hazard":
				_set_hazard(str(e.get("hazard", "")), bool(e.get("active", true)))
			"legendary":
				legendary_max = int(e.get("per_round", 1))
				legendary_points = legendary_max
				_say("%s 每轮可以发动 %d 次传奇动作了。" % [b.name, legendary_max])
	changed.emit()


func _summon(ref: String) -> void:
	var d: Dictionary = bestiary.get(ref, {})
	if d.is_empty():
		return
	_summoned += 1
	var c := Creature.from_dict(d)
	c.id = "%s#援%d" % [ref, _summoned]
	c.name = "%s（援兵%s）" % [c.name, "甲乙丙丁戊己庚辛壬癸"[(_summoned - 1) % 10]]
	c.faction = "hostile"
	_arrive(c)


## Legendary actions: after each of the party's turns the boss may spend points on one action.
func _legendary_after(prev: Creature) -> void:
	if is_lite():
		return
	var b := boss()
	if b == null or prev == b or not prev.is_party() or legendary_points <= 0 or not b.can_take_actions() or outcome != "":
		return
	var best := {}
	for act in boss_rule.get("legendary", {}).get("actions", []):
		var cost := int(act.get("cost", 1))
		if cost > legendary_points:
			continue
		if best.is_empty() or cost > int(best.get("cost", 1)):
			best = act
	if best.is_empty():
		return
	legendary_points -= int(best.get("cost", 1))
	_ref(["legendary_actions"])
	_say("%s 发动传奇动作「%s」！" % [b.name, best.get("name", "")], {"type": "legendary", "id": b.id})
	_boss_action(b, best)


## Resolves one legendary or lair action: an attack from the boss's stat block, a save effect on
## party members (damage, condition), a self heal, a retreat out of melee, or a terrain change.
func _boss_action(b: Creature, act: Dictionary) -> void:
	var foes := opponents_of(b)
	if act.has("hazard"):
		_set_hazard(str(act.hazard), bool(act.get("active", true)))
	if act.has("attack") and not foes.is_empty():
		resolve_attack(b, smart_target(b, foes), _pick_attack(b, str(act.attack)))
	elif act.has("save") and not foes.is_empty():
		var n := foes.size() if str(act.get("targets", "1")) == "all" else mini(int(act.get("targets", 1)), foes.size())
		var pool := foes.duplicate()
		var picked: Array = []
		while picked.size() < n and not pool.is_empty():
			var t: Creature = smart_target(b, pool)
			pool.erase(t)
			picked.append(t)
		for t in picked:
			if outcome != "":
				break
			_save_effect(b, t, act)
	elif str(act.get("kind", "")) == "heal":
		var amt := b.heal(dice.roll(str(act.get("amount", "1d6"))).total)
		_say("%s 恢复了 %d 点生命值。" % [b.name, amt])
	elif str(act.get("kind", "")) == "withdraw" and is_engaged(b):
		disengaged[b.id] = true
		_leave_melee(b, null)
	_check_outcome()


func _save_effect(src: Creature, t: Creature, act: Dictionary) -> void:
	var ability := str(act.save)
	var dc := int(act.get("dc", 12))
	var sv := save_throw(t, ability, dc)
	_ref(["saving_throws"])
	var dmg := 0
	if act.has("damage") and (not sv.success or act.get("half_on_save", false)):
		dmg = dice.roll(str(act.damage)).total
		if sv.success:
			dmg = floori(dmg / 2.0)
	var cond := str(act.get("condition", ""))
	var txt := "%s %s豁免 %d 对难度 %d —— %s" % [t.name, Zh.ability(ability), sv.total, dc, "成功" if sv.success else "失败"]
	if act.has("damage"):
		txt += "，%d 点%s伤害" % [dmg, Zh.damage(str(act.get("damage_type", "")))]
	_say(txt + "。", {"type": "save_attack", "attacker": src.id, "target": t.id, "save": sv, "damage": dmg})
	if dmg > 0:
		deal_damage(src, t, dmg, str(act.get("damage_type", "")))
	if cond != "" and not sv.success and t.is_conscious():
		var meta := {"source": src.id}
		if int(act.get("rounds", 0)) > 0:
			meta.rounds = int(act.rounds)
		elif cond != "in_water" and cond != "prone":
			meta.repeat_save = ability
			meta.dc = dc
		if t.add_condition(cond, meta if meta.size() > 1 else {}):
			if cond == "in_water":
				_disengage_all(t)
			_ref(["conditions"])
			_say("%s 陷入%s！" % [t.name, Zh.condition(cond)], {"type": "condition", "id": t.id, "condition": cond})


## Casters and bosses go after concentration first (to break it), then whoever is engaged with
## them, then anyone.
func smart_target(c: Creature, pool: Array) -> Creature:
	for o in pool:
		if not o.concentration.is_empty():
			return o
	var near := engaged_with(c).filter(func(o): return o in pool)
	if not near.is_empty():
		return near[dice.die(near.size()) - 1]
	return pool[dice.die(pool.size()) - 1]


# --- AI --------------------------------------------------------------------

func _ai_turn(c: Creature) -> void:
	if not c.can_take_actions():
		return
	if c.is_party():
		var mode: String = CompanionAI.lite_mode_for(c) if is_lite() else companion_modes.get(c.id, "follow")
		CompanionAI.take_turn(self, c, mode)
	else:
		_monster_turn(c)


func _monster_turn(c: Creature) -> void:
	var targets := opponents_of(c)
	if targets.is_empty():
		return
	if _monster_heal(c) or not can_act("action"):
		return
	if c.concentration.is_empty() and (_monster_buff(c) or _monster_control(c, targets)):
		return
	var t: Creature = null
	var grudge: String = last_attacker_of.get(c.id, "")
	var near := engaged_with(c)
	if MonsterSpells.is_caster(c):
		t = smart_target(c, targets)
	elif not near.is_empty() and dice.die(4) > 1:
		t = near[dice.die(near.size()) - 1]
	elif grudge != "" and by_id(grudge) != null and by_id(grudge).is_conscious() and dice.die(2) == 1:
		t = by_id(grudge)
	else:
		t = targets[dice.die(targets.size()) - 1]
	if not MonsterSpells.is_caster(c) and hazard_shove(c, t):
		return
	var choice := CompanionAI.best_offense(self, c, t, MonsterSpells.worth_a_slot(self, c, t))
	if choice.kind == "feature":
		act_feature(c, choice.id, t.id)
	else:
		act_attack(c, t.id, choice.id)


## Healers patch up an ally under 40% HP.
func _monster_heal(c: Creature) -> bool:
	var f := MonsterSpells.feature_of(self, c, "heal")
	if f.is_empty():
		return false
	var hurt: Creature = null
	for a in living(allies_of(c)):
		if a.hp < a.max_hp * 0.4 and (hurt == null or float(a.hp) / a.max_hp < float(hurt.hp) / hurt.max_hp):
			hurt = a
	if hurt == null or (str(f.get("target", "")) == "self" and hurt != c):
		return false
	return act_feature(c, f.id, hurt.id)


## Opens with a concentration buff while it has allies to share it with.
func _monster_buff(c: Creature) -> bool:
	if round_num > 2 or living(allies_of(c)).size() < 2:
		return false
	var f := MonsterSpells.feature_of(self, c, "buff")
	return not f.is_empty() and act_feature(c, f.id, c.id)


## Condition spells go to the most dangerous foe that is likely to fail the save.
func _monster_control(c: Creature, targets: Array) -> bool:
	var f := MonsterSpells.feature_of(self, c, "save_condition")
	if f.is_empty():
		return false
	var victim := MonsterSpells.control_target(self, c, f, targets)
	return victim != null and act_feature(c, f.id, victim.id)


## Shoves an engaged foe into deep water or fire about a third of the time when the terrain
## allows it and the Athletics odds clearly favour `c`.
func hazard_shove(c: Creature, t: Creature) -> bool:
	if is_lite():
		return false
	if active_hazard("deep_water").is_empty() and active_hazard("fire").is_empty():
		return false
	if not t in engaged_with(c) or t.has_condition("in_water") or not can_act("action"):
		return false
	var mine: int = RulesChecks.check_bonus(c, "str", "athletics").total
	var theirs: int = maxi(RulesChecks.check_bonus(t, "str", "athletics").total, RulesChecks.check_bonus(t, "dex", "acrobatics").total)
	if mine - theirs < 2 or dice.die(3) != 1:
		return false
	return act_shove(c, t.id)
