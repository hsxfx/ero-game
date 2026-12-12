extends "res://tests/test_base.gd"
## Companion AI: roles, healing and potions, concentration, opportunity attacks, soft failure.

const LATIN := "[A-Za-z]"


func _brawl(seed_value: int = 1, with_party: bool = true) -> Array:
	var ctx := new_state(seed_value)
	var s: GameState = ctx[0]
	if with_party:
		s.recruit("lyra")
		s.recruit("mirelle")
	var cb := Combat.new(ctx[1])
	var enemies := SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl"))
	cb.setup(s.party(), enemies)
	cb.companion_modes = s.companion_modes
	cb.inventory = s.inventory
	cb.item_defs = s.pack.items
	cb.round_num = 3
	return [s, cb, enemies, ctx[1]]


func _logged(cb: Combat, needle: String) -> bool:
	for l in cb.combat_log:
		if l.contains(needle):
			return true
	return false


func _fresh_turn(cb: Combat) -> void:
	cb.action_used = false
	cb.bonus_used = false
	cb.moved = false


func test_role_from_tag_class_and_stats() -> void:
	var ctx := _brawl()
	var s: GameState = ctx[0]
	eq(CompanionAI.role_of(s.creature("lyra")), "healer", "support with ally heals plays healer")
	eq(CompanionAI.role_of(s.creature("mirelle")), "tank", "tank tag")
	eq(CompanionAI.role_of(creature({"combat_role": "dps"})), "damage", "dps alias")
	eq(CompanionAI.role_of(creature({"combat_role": "controller"})), "control", "controller alias")
	eq(CompanionAI.role_of(creature({"class": "rogue"})), "damage", "class fallback")
	eq(CompanionAI.role_of(creature({"class": "cleric"})), "healer", "cleric class fallback")
	eq(CompanionAI.role_of(creature({"ac": 12, "spells": ["cure_wounds"]})), "healer", "stat fallback: ally heal")
	eq(CompanionAI.role_of(creature({"ac": 17})), "tank", "stat fallback: heavy armour")
	eq(CompanionAI.role_of(creature({"ac": 12, "spells": ["hold_person"]})), "control", "stat fallback: control spell")
	eq(CompanionAI.role_of(creature({"ac": 12, "spells": ["bless"]})), "support", "stat fallback: buff")
	eq(CompanionAI.role_of(creature({"ac": 12})), "damage", "stat fallback: default")


func test_healer_heals_ally_under_half_in_follow() -> void:
	var ctx := _brawl(3)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var mirelle := s.creature("mirelle")
	mirelle.hp = 5
	CompanionAI.take_turn(cb, s.creature("lyra"), "follow")
	ok(mirelle.hp > 5, "healer tops up a 5/12 ally (old rule waited for 25%)")
	eq(s.creature("lyra").spell_slots["1"], 1, "one slot spent on healing")


func test_healer_keeps_slots_for_healing() -> void:
	var ctx := _brawl(3)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var lyra := s.creature("lyra")
	lyra.spell_slots["1"] = 1
	CompanionAI.take_turn(cb, lyra, "follow")
	eq(lyra.spell_slots["1"], 1, "no offensive slot spending with nobody hurt")
	ok(lyra.concentration.is_empty(), "no buff on the last slot")


func test_potion_on_downed_pc_and_self_only_heals_stay_self() -> void:
	var ctx := _brawl(4)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var mirelle := s.creature("mirelle")
	cb.deal_damage(null, s.pc(), s.pc().hp, "slashing")
	ok(s.pc().hp == 0 and not s.pc().dead, "PC down")
	CompanionAI.take_turn(cb, mirelle, "follow")
	ok(s.pc().hp > 0, "tank pours a healing potion into the downed PC")
	eq(int(s.inventory.potion_healing), 1, "potion taken from the shared inventory")
	eq(mirelle.feature_uses.get("second_wind", 0), 1, "Second Wind is never spent on someone else")
	ok(_logged(cb, "治疗药水"), "zh-CN potion line")


func test_second_wind_at_half_hp() -> void:
	var ctx := _brawl(4)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var mirelle := s.creature("mirelle")
	mirelle.hp = 6
	CompanionAI.take_turn(cb, mirelle, "follow")
	ok(mirelle.hp > 6, "self heal at half HP")
	eq(mirelle.feature_uses.get("second_wind", 1), 0, "Second Wind spent")
	ok(cb.action_used, "still attacks with the action")


func test_attack_mode_saves_potions() -> void:
	var ctx := _brawl(4)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	s.pc().hp = 2
	CompanionAI.take_turn(cb, s.creature("mirelle"), "attack")
	eq(int(s.inventory.potion_healing), 2, "attack mode: potions only for downed allies")


func test_concentration_respected() -> void:
	var ctx := _brawl(5)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var lyra := s.creature("lyra")
	cb.round_num = 1
	CompanionAI.take_turn(cb, lyra, "follow")
	eq(lyra.concentration.get("spell", ""), "bless", "opens with Bless")
	_fresh_turn(cb)
	cb.round_num = 2
	var slots := int(lyra.spell_slots["1"])
	CompanionAI.take_turn(cb, lyra, "attack")
	eq(lyra.concentration.get("spell", ""), "bless", "Bless kept")
	eq(int(lyra.spell_slots["1"]), slots, "no second concentration spell over Bless")


func test_control_role_holds_biggest_threat_once() -> void:
	var ctx := _brawl(6)
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	var mage := creature({"id": "mage", "kind": "companion", "combat_role": "control", "ac": 12, "hp": 20,
		"abilities": {"str": 8, "dex": 12, "con": 12, "int": 10, "wis": 16, "cha": 10},
		"spells": ["hold_person"], "spell_slots": {"2": 2}})
	mage.faction = "party"
	cb.combatants.append(mage)
	enemies[1].attacks[0].damage = "3d6+3"
	CompanionAI.take_turn(cb, mage, "follow")
	eq(mage.concentration.get("spell", ""), "hold_person", "control opens with Hold Person")
	ok(enemies[1].has_condition("paralyzed") or _logged(cb, "被抵抗"), "aimed at the harder hitter")
	ok(_logged(cb, enemies[1].name), "target is the biggest threat")
	_fresh_turn(cb)
	CompanionAI.take_turn(cb, mage, "follow")
	eq(int(mage.spell_slots["2"]), 1, "no recast while concentrating")


func test_companions_take_opportunity_attacks() -> void:
	var ctx := _brawl(7)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var d: Dice = ctx[3]
	var enemies: Array = ctx[2]
	var mirelle := s.creature("mirelle")
	d.forced_d20 = [15]
	cb.resolve_attack(mirelle, enemies[0], mirelle.attacks[0])
	ok(enemies[0] in cb.engaged_with(mirelle), "companion engaged")
	d.forced_d20 = [12, 12]
	cb.act_attack(enemies[0], s.pc_id())
	ok(_logged(cb, "%s 对 %s 发动借机攻击" % [mirelle.name, enemies[0].name]), "companion punishes the foe leaving melee")
	ok(not cb.reaction_ready.get(mirelle.id, true), "companion reaction spent")


func test_companions_take_opportunity_attacks_in_ai_fights() -> void:
	var seen := false
	for seed_value in 30:
		var ctx := _brawl(seed_value)
		var cb: Combat = ctx[1]
		cb.round_num = 0
		cb.start()
		var guard := 0
		while cb.outcome == "" and guard < 100:
			guard += 1
			cb.run_until_player()
			if cb.is_player_turn():
				var foes := cb.opponents_of(cb.current())
				if not foes.is_empty():
					cb.act_attack(cb.current(), foes[0].id)
				cb.end_turn()
		for l in cb.combat_log:
			if l.contains("发动借机攻击") and (l.begins_with("莱拉") or l.begins_with("米蕾")):
				seen = true
		if seen:
			break
	ok(seen, "companions take opportunity attacks in real fights")


func test_engaged_companion_does_not_provoke() -> void:
	var ctx := _brawl(8)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var d: Dice = ctx[3]
	var enemies: Array = ctx[2]
	var mirelle := s.creature("mirelle")
	d.forced_d20 = [2]
	cb.resolve_attack(enemies[0], mirelle, enemies[0].attacks[0])
	cb.last_target_of[s.pc_id()] = enemies[1].id
	eq(CompanionAI.pick_target(cb, mirelle, "follow").id, enemies[0].id, "keeps hitting the engaged foe")
	eq(CompanionAI.pick_target(cb, s.creature("lyra"), "follow").id, enemies[1].id, "unengaged ally follows the PC's focus")


func test_tank_protects_wounded_ally() -> void:
	var ctx := _brawl(9)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	s.creature("lyra").hp = 3
	cb.last_attacker_of["lyra"] = enemies[1].id
	eq(CompanionAI.pick_target(cb, s.creature("mirelle"), "attack").id, enemies[1].id, "tank goes for whoever hurt the healer")


func test_damage_role_takes_secure_kill() -> void:
	var ctx := _brawl(9)
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	var rogue := creature({"id": "rogue", "kind": "companion", "combat_role": "damage", "hp": 12,
		"attacks": [{"id": "rapier", "ability": "dex", "damage": "1d8", "range": 5}]})
	rogue.faction = "party"
	cb.combatants.append(rogue)
	enemies[0].hp = 2
	enemies[1].hp = 3
	enemies[1].attacks[0].damage = "4d6"
	eq(CompanionAI.pick_target(cb, rogue, "attack").id, enemies[1].id, "of two killable foes, the dangerous one")


func test_surrender_rule_steers_targeting() -> void:
	var ctx := _brawl(10)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	for e in enemies:
		e.data["id"] = "bandit"
	enemies[1].data["id"] = "bandit_boss"
	cb.surrender_rule = {"ref": "bandit_boss", "hp_fraction": 0.5}
	eq(CompanionAI.pick_target(cb, s.creature("lyra"), "attack").id, enemies[1].id, "attack mode goes for the surrender foe")
	ok(_logged(cb, "逼其投降"), "zh-CN surrender line")
	cb.last_target_of[s.pc_id()] = enemies[0].id
	eq(CompanionAI.pick_target(cb, s.creature("lyra"), "follow").id, enemies[0].id, "follow still obeys the PC's focus")
	cb.evil_track = true
	cb.last_stand = true
	cb.last_target_of.erase(s.pc_id())
	enemies[0].hp = 1
	eq(CompanionAI.pick_target(cb, s.creature("lyra"), "attack").id, enemies[0].id, "死战令: no surrender steering")


func test_companion_pulls_blow_on_surrender_foe() -> void:
	var ctx := _brawl(10)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	enemies[1].data["id"] = "bandit_boss"
	cb.surrender_rule = {"ref": "bandit_boss", "hp_fraction": 0.3}
	cb.deal_damage(s.creature("mirelle"), enemies[1], 50, "piercing")
	eq(enemies[1].hp, 1, "knocked down to 1 HP, not killed")
	eq(cb.outcome, "surrender", "fight ends in surrender")
	ok(_logged(cb, "收住力道"), "zh-CN pulled-blow line")


func test_pc_and_last_stand_do_not_pull_blows() -> void:
	var ctx := _brawl(10)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	enemies[0].data["id"] = "bandit_boss"
	enemies[1].data["id"] = "bandit_boss"
	cb.surrender_rule = {"ref": "bandit_boss", "hp_fraction": 0.3}
	cb.deal_damage(s.pc(), enemies[0], 50, "slashing")
	ok(enemies[0].dead, "the PC's blow kills")
	cb.evil_track = true
	cb.last_stand = true
	cb.deal_damage(s.creature("mirelle"), enemies[1], 50, "piercing")
	ok(enemies[1].dead, "死战令: no quarter")


func _hopeless(seed_value: int) -> Array:
	var ctx := _brawl(seed_value)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	s.inventory.potion_healing = 0
	s.creature("lyra").spell_slots["1"] = 0
	s.creature("lyra").hp = 0
	s.creature("lyra").add_condition("unconscious")
	for e in enemies:
		e.hp = 11
		e.attacks[0].damage = "3d6+3"
	cb.deal_damage(null, s.pc(), s.pc().hp, "slashing")
	return ctx


func test_yield_instead_of_last_stand() -> void:
	var ctx := _hopeless(11)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	ok(CompanionAI.outlook(cb) > 1.0, "fight is being lost")
	CompanionAI.take_turn(cb, s.creature("mirelle"), "follow")
	eq(cb.outcome, "yield", "companion yields to save the dying PC")
	ok(_logged(cb, "高声认输"), "zh-CN yield line")


func test_no_yield_while_healing_is_possible() -> void:
	var ctx := _hopeless(12)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	s.inventory.potion_healing = 1
	CompanionAI.take_turn(cb, s.creature("mirelle"), "follow")
	ok(cb.outcome == "", "a potion is used instead")
	ok(s.pc().hp > 0, "PC back up")


func test_no_yield_when_surrender_is_close() -> void:
	var ctx := _hopeless(13)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	enemies[0].data["id"] = "boss"
	enemies[0].hp = 6
	cb.surrender_rule = {"ref": "boss", "hp_fraction": 0.5}
	ok(not CompanionAI.should_yield(cb, s.creature("mirelle")), "one more hit makes the boss surrender")


func test_last_stand_order_needs_evil_track() -> void:
	var ctx := _hopeless(14)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	cb.last_stand = true
	ok(CompanionAI.should_yield(cb, s.creature("mirelle")), "order ignored for a non-evil PC")
	cb.evil_track = true
	ok(not CompanionAI.should_yield(cb, s.creature("mirelle")), "evil-track 死战令 forbids yielding")
	ok(_logged(cb, "死战令"), "zh-CN order line")


func test_scene_runner_sets_evil_track() -> void:
	var ctx := new_state(2)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("brawl")
	s.flags[SceneRunner.LAST_STAND_FLAG] = true
	ok(not r.make_combat().last_stand_active(), "neutral PC: order inactive")
	s.alignment.good_evil = -(ClassSystem.TRACK_THRESHOLD - 1)
	ok(not r.make_combat().last_stand_active(), "just short of the evil track: order inactive")
	s.alignment.good_evil = -ClassSystem.TRACK_THRESHOLD
	ok(r.make_combat().last_stand_active(), "evil track at the class-track threshold: order active")


func test_low_hp_companion_retreats_without_provoking() -> void:
	var ctx := _brawl(15)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var d: Dice = ctx[3]
	var enemies: Array = ctx[2]
	var mirelle := s.creature("mirelle")
	mirelle.feature_uses["second_wind"] = 0
	s.inventory.potion_healing = 0
	d.forced_d20 = [2]
	cb.resolve_attack(enemies[0], mirelle, enemies[0].attacks[0])
	mirelle.hp = 2
	CompanionAI.take_turn(cb, mirelle, "follow")
	ok(not cb.is_engaged(mirelle), "out of melee")
	ok(not _logged(cb, "借机攻击"), "Disengage first: no opportunity attack")
	ok(_logged(cb, "撤出前线"), "zh-CN retreat line")


func test_last_stand_companion_keeps_fighting() -> void:
	var ctx := _brawl(15)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var d: Dice = ctx[3]
	var enemies: Array = ctx[2]
	var mirelle := s.creature("mirelle")
	mirelle.feature_uses["second_wind"] = 0
	s.inventory.potion_healing = 0
	d.forced_d20 = [2]
	cb.resolve_attack(enemies[0], mirelle, enemies[0].attacks[0])
	mirelle.hp = 2
	cb.evil_track = true
	cb.last_stand = true
	CompanionAI.take_turn(cb, mirelle, "follow")
	ok(cb.is_engaged(mirelle), "stays in melee")
	ok(_logged(cb, "绝不后退"), "zh-CN last stand line")


func test_support_helps_when_its_attack_is_weak() -> void:
	var ctx := _brawl(16)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var bard := creature({"id": "bard", "kind": "companion", "combat_role": "support", "hp": 12,
		"attacks": [{"id": "slap", "ability": "str", "damage": "1", "range": 5}]})
	bard.faction = "party"
	cb.combatants.append(bard)
	CompanionAI.take_turn(cb, bard, "follow")
	ok(s.pc().has_mode(["attack"], "adv"), "PC gets advantage from Help")


func test_ai_fights_end_and_log_is_zh() -> void:
	var wins := 0
	var latin := RegEx.create_from_string(LATIN)
	for seed_value in 40:
		var ctx := _brawl(seed_value)
		var s: GameState = ctx[0]
		var cb: Combat = ctx[1]
		var modes := ["follow", "attack", "defend"]
		s.companion_modes["lyra"] = modes[seed_value % 3]
		s.companion_modes["mirelle"] = modes[(seed_value + 1) % 3]
		cb.round_num = 0
		cb.start()
		var guard := 0
		while cb.outcome == "" and guard < 100:
			guard += 1
			cb.run_until_player()
			if cb.is_player_turn():
				var foes := cb.opponents_of(cb.current())
				if not foes.is_empty():
					cb.act_attack(cb.current(), foes[0].id)
				cb.end_turn()
		ok(cb.outcome != "", "seed %d ended" % seed_value)
		if cb.outcome == "victory":
			wins += 1
		for l in cb.combat_log:
			var stripped := RegEx.create_from_string("\\d*d\\d+").sub(l, "", true)
			if latin.search(stripped) != null:
				fail("non-zh combat log line: " + l)
	ok(wins >= 30, "party in mixed modes beats 2 bandits most of the time (won %d/40)" % wins)


func test_attack_forecast_accounts_for_disadvantage() -> void:
	var ctx := _brawl(17)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	var pc := s.pc()
	var sword: Dictionary = pc.attacks[0]
	var plain := CompanionAI.attack_forecast(cb, pc, enemies[0], sword)
	ok(plain.hit > 0.5 and plain.hit < 0.95, "plain hit chance in range (%.2f)" % plain.hit)
	ok(plain.ev > 0.0, "expected damage")
	enemies[0].add_condition("dodging")
	var dodged := CompanionAI.attack_forecast(cb, pc, enemies[0], sword)
	ok(absf(dodged.hit - plain.hit * plain.hit) < 0.001, "dodging target: disadvantage squares the chance")
	enemies[0].remove_condition("dodging")
	enemies[0].add_condition("prone")
	ok(CompanionAI.attack_forecast(cb, pc, enemies[0], sword).hit > plain.hit, "prone target: melee advantage")
	ok(not cb.reaction_ready.has("mirelle") or cb.reaction_ready["mirelle"], "forecast spends no reactions")


func test_suggested_target_and_attackers_on() -> void:
	var ctx := _brawl(18)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	enemies[1].attacks[0].damage = "4d6"
	eq(CompanionAI.suggested_target(cb).id, enemies[1].id, "no PC target yet: the biggest threat")
	cb.last_target_of[s.pc_id()] = enemies[0].id
	cb.last_target_of["lyra"] = enemies[0].id
	eq(CompanionAI.suggested_target(cb).id, enemies[0].id, "keeps the PC's last target")
	eq(CompanionAI.attackers_on(cb, enemies[0]).size(), 2, "PC and Lyra are on it")
	enemies[0].hp = 0
	enemies[0].dead = true
	eq(CompanionAI.suggested_target(cb).id, enemies[1].id, "falls back once it drops")


func test_combat_panel_renders_threat_and_highlight() -> void:
	var ctx := new_state(19)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	r.start("brawl")
	var panel := CombatPanel.new()
	var cb := r.make_combat()
	panel.start(cb, s)
	var guard := 0
	while not cb.is_player_turn() and cb.outcome == "" and guard < 20:
		guard += 1
		cb.run_until_player()
	ok(cb.is_player_turn(), "reached the player's turn")
	panel._refresh()
	var texts: Array = []
	var stack: Array = [panel]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			texts.append(n.text)
		elif n is Button:
			texts.append(n.text)
		stack.append_array(n.get_children())
	var all := "\n".join(texts)
	ok(all.contains("威胁"), "threat numbers shown")
	ok(all.contains("命中") and all.contains("期望"), "PC forecast shown")
	ok(all.contains("（治疗）"), "companion role shown")
	ok(all.contains("◉ 目标"), "a target is preselected")
	ok(panel._target() == panel._selected_target, "actions use the highlighted target")
	panel.free()


func test_combat_panel_collapses_fallen_and_shows_party_targets() -> void:
	var ctx := new_state(19)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	r.start("brawl")
	var panel := CombatPanel.new()
	var cb := r.make_combat()
	panel.start(cb, s)
	var foes := cb.living(cb.enemies())
	cb.deal_damage(null, foes[0], 999, "slashing")
	cb.last_target_of["lyra"] = foes[1].id
	panel._refresh()
	var texts: Array = []
	var stack: Array = [panel]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			texts.append(n.text)
		stack.append_array(n.get_children())
	var all := "\n".join(texts)
	ok(all.contains("已倒下：" + foes[0].name), "fallen foes collapse into one line")
	ok(all.contains("→ " + foes[1].name), "companion's current target shown")
	panel.free()


func test_combat_ranks_tank_front_healer_back() -> void:
	var tank := creature({"id": "t", "kind": "companion", "combat_role": "tank",
		"attacks": [{"id": "a", "range": 5, "damage": "1d6"}]})
	var healer := creature({"id": "h", "kind": "companion", "combat_role": "healer",
		"attacks": [{"id": "b", "range": 5, "damage": "1d6"}]})
	var mage := creature({"id": "m", "kind": "companion", "combat_role": "control",
		"attacks": [{"id": "c", "range": 60, "damage": "1d8"}]})
	eq(CombatPanel.preferred_rank(null, tank), 1, "tank front")
	eq(CombatPanel.preferred_rank(null, healer), 4, "healer back")
	eq(CombatPanel.preferred_rank(null, mage), 3, "control mid-back")
	var placed := CombatPanel.assign_ranks(null, [healer, tank, mage])
	eq(placed["t"], 1, "tank unique front")
	eq(placed["h"], 4, "healer unique back")
	eq(placed["m"], 3, "mage unique far")
	eq(CombatPanel.rank_label(1), "前排", "front label")
	eq(CombatPanel.rank_label(4), "后排", "back label")


func test_combat_panel_two_sided_stage() -> void:
	var ctx := new_state(19)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	r.start("brawl")
	var panel := CombatPanel.new()
	var cb := r.make_combat()
	panel.start(cb, s)
	var guard := 0
	while not cb.is_player_turn() and cb.outcome == "" and guard < 20:
		guard += 1
		cb.run_until_player()
	panel._refresh()
	var stage := panel.find_child("combat_stage", true, false)
	ok(stage != null, "battlefield stage")
	var party := panel.find_child("party_lane", true, false)
	var enemy := panel.find_child("enemy_lane", true, false)
	ok(party != null and enemy != null, "two facing lanes")
	var party_ids: Array = []
	var enemy_ids: Array = []
	var stack: Array = [panel]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and (n as Control).has_meta("side"):
			if str(n.get_meta("side")) == "party":
				party_ids.append(n.get_meta("cid"))
			else:
				enemy_ids.append(n.get_meta("cid"))
		stack.append_array(n.get_children())
	ok(not party_ids.is_empty(), "party on the left lane")
	ok(not enemy_ids.is_empty(), "foes on the right lane")
	for cid in party_ids:
		ok(cb.by_id(str(cid)).is_party(), "left slot is party")
	for cid in enemy_ids:
		ok(not cb.by_id(str(cid)).is_party(), "right slot is foe")
	ok(panel.find_child("clash", true, false) != null, "distance gap between the ranks")
	var texts: Array = []
	stack = [panel]
	while not stack.is_empty():
		var n2: Node = stack.pop_back()
		if n2 is Label:
			texts.append(n2.text)
		stack.append_array(n2.get_children())
	var all := "\n".join(texts)
	ok(all.contains("前排") and all.contains("后排"), "front and back rank labels")
	ok(all.contains("近战"), "melee distance marked at the clash")
	panel.set_compact(true)
	eq(panel._split.vertical, true, "compact stacks stage above the log")
	panel.free()


func test_combat_panel_caps_phone_width() -> void:
	var panel := CombatPanel.new()
	panel.set_compact(true)
	var fat := Control.new()
	fat.name = "fat"
	fat.custom_minimum_size = Vector2(759, 24)
	panel.add_child(fat)
	panel.add_child(UiKit.button("队伍", func(): pass, 64))
	var cap := panel.get_combined_minimum_size().x
	ok(cap <= 720 - 16 + 0.5, "min width capped (got %.0f)" % cap)
	eq(panel.offset_right, -8.0, "compact right margin")
	var laid := 720.0 + panel.offset_right - panel.offset_left
	ok(laid <= 720 - 16 + 0.5, "laid-out width (got %.0f)" % laid)
	print("combat panel min width %.0f laid-out %.0f on 720 host" % [cap, laid])  # zh-ok: test log
	panel.free()
