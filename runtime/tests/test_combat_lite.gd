extends "res://tests/test_base.gd"
## Lite combat profile (暗红王座). Full SRD tests stay in test_combat.gd / test_combat_fidelity.gd.


func _logged(cb: Combat, needle: String) -> bool:
	for l in cb.combat_log:
		if l.contains(needle):
			return true
	return false


func _lite(s: GameState, d: Dice, enc_id: String = "tavern_brawl") -> Combat:
	var cb := Combat.new(d)
	cb.profile = Combat.PROFILE_LITE
	cb.setup(s.fight_party(), SceneRunner.build_enemies(s.pack, s.pack.encounter(enc_id)), s.pack.encounter(enc_id))
	cb.companion_modes = s.companion_modes
	cb.inventory = s.inventory
	cb.item_defs = s.pack.items
	return cb


func _min_manifest() -> Dictionary:
	return {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true,
		"entry": {"chapter": "c"}, "combat": "lite"}


func _min_docs() -> Array:
	var abs := {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}
	return [{
		"characters": [
			{"id": "p", "kind": "pc", "name": "P", "age": 20, "ancestry": "human", "appearance": "human",
				"abilities": abs, "hp": 8, "combat_role": "damage"},
			{"id": "gob", "kind": "monster", "name": "G", "abilities": abs, "hp": 4,
				"attacks": [{"id": "club", "damage": "1d4"}]},
		],
		"chapters": [{"id": "c", "title": "C", "entry_node": "n", "wrap_node": "n"}],
		"nodes": [{"id": "n", "type": "end", "text": "x",
			"wrap": {"recap": "本章收束。", "closed": [{"id": "q", "status": "resolved", "summary": "正事了结。"}],
				"continuing": [{"id": "road", "summary": "下一程还在前头。"}], "handoff": "接下章。"}}],
		"encounters": [{"id": "skirmish", "monsters": [{"ref": "gob", "count": 2}]}],
	}]


func test_placeholder_stays_full() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	eq(s.pack.combat_profile(), Combat.PROFILE_FULL, "银枝 placeholder is full")
	r.start("brawl")
	var cb := r.make_combat()
	eq(cb.profile, Combat.PROFILE_FULL, "make_combat defaults to full")
	ok(not cb.is_lite(), "not lite")


func test_pack_and_encounter_flags() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.pack.manifest["combat"] = "lite"
	eq(s.pack.combat_profile(), Combat.PROFILE_LITE, "pack flag")
	r.start("brawl")
	eq(r.make_combat().profile, Combat.PROFILE_LITE, "runner honours pack lite")
	s.pack.manifest["combat"] = "full"
	s.pack.encounters["tavern_brawl"]["combat"] = "lite"
	eq(r.make_combat().profile, Combat.PROFILE_LITE, "encounter overrides pack full")


func test_invalid_combat_flag_rejected() -> void:
	var m := _min_manifest()
	m.combat = "srd"
	var r := PackLoader.from_documents(m, _min_docs())
	ok(r.pack == null, "invalid combat rejected")
	ok(" ".join(r.errors).contains("lite"), "error names lite/full: %s" % str(r.errors))


func test_lite_pack_warns_on_fat_roster_and_boss() -> void:
	var docs := _min_docs()
	docs[0].encounters[0].monsters[0].count = 4
	docs[0].encounters[0].boss = {"ref": "gob"}
	docs[0].encounters[0].terrain = [{"id": "firepit", "kind": "fire", "name": "火堆"}]
	var r := PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack != null, "still loads: %s" % str(r.errors))
	var w := " ".join(r.warnings)
	ok(w.contains("1–3"), "enemy cap warning: %s" % w)
	ok(w.contains("ignores"), "boss/terrain ignored warning")


func test_lite_attack_has_no_story_floor() -> void:
	var d := Dice.new(1)
	var cb := Combat.new(d)
	cb.profile = Combat.PROFILE_LITE
	var a := creature({"hp": 20, "attacks": [{"id": "sw", "name": "剑", "ability": "str", "damage": "1d8"}]})
	var t := creature({"id": "m", "kind": "monster", "ac": 15, "hp": 40,
		"attacks": [{"id": "claw", "damage": "1d4", "range": 5}]})
	cb.setup([a], [t])
	d.forced_d20 = [8]
	var res := cb.resolve_attack(a, t, a.attacks[0])
	# STR 14 (+2) + prof +2 = +4; 8+4=12 vs AC 15 misses. A story floor would hit.
	ok(not res.hit, "lite attack is d20+mod vs AC, not a story check")
	d.forced_d20 = [11]
	res = cb.resolve_attack(a, t, a.attacks[0])
	ok(res.hit, "11+4 meets AC 15")


func test_lite_keeps_d20_hp_damage_initiative_log() -> void:
	var ctx := new_state(2)
	var s: GameState = ctx[0]
	s.recruit("lyra")
	var cb := _lite(s, ctx[1])
	cb.start()
	ok(cb.order.size() >= 3, "initiative order")
	ok(_logged(cb, "投先攻"), "initiative log")
	ok(_logged(cb, "第 1 轮"), "round log")
	var a := cb.pc()
	var t: Creature = cb.opponents_of(a)[0]
	var dice: Dice = ctx[1]
	dice.forced_d20 = [18]
	var res := cb.resolve_attack(a, t, a.attacks[0])
	ok(res.has("hit"), "d20 vs AC")
	ok(t.hp < t.max_hp or not res.hit, "HP tracked")


func test_lite_one_action_attack_skill_item_defend() -> void:
	var d := Dice.new(1)
	var cb := Combat.new(d)
	cb.profile = Combat.PROFILE_LITE
	var a := creature({"hp": 20, "attacks": [{"id": "sw", "name": "剑", "ability": "str", "damage": "1d8"}],
		"features": [{"id": "swind", "name": "回气", "type": "heal", "action": "bonus", "heal": "1d10", "target": "self"}]})
	var t := creature({"id": "m", "kind": "monster", "ac": 10, "hp": 40,
		"attacks": [{"id": "claw", "damage": "1d4", "range": 5}]})
	cb.setup([a], [t])
	cb.inventory = {"potion_healing": 2}
	cb.item_defs = {"potion_healing": {"id": "potion_healing", "name": "治疗药水", "use": {"heal": "1d4", "action": "action"}}}
	ok(cb.can_act("bonus"), "bonus skill is offered as the one action")
	ok(cb.act_feature(a, "swind"), "技能")
	ok(cb.action_used, "action spent on bonus skill")
	ok(not cb.can_act("action") and not cb.can_act("bonus"), "no bonus economy")
	cb.action_used = false
	ok(not cb.act_attack(a, "m").is_empty(), "攻击")
	ok(not cb.act_item(a, "potion_healing"), "物品 blocked after attack")
	cb.action_used = false
	ok(cb.act_item(a, "potion_healing"), "物品")
	cb.action_used = false
	ok(cb.act_dodge(a), "防御")
	ok(a.has_condition("dodging"), "dodge condition")
	ok(cb.act_yield(), "yield still available")
	eq(cb.outcome, "yield", "yield ends the fight")


func test_lite_drops_engagement_oa_disengage() -> void:
	var d := Dice.new(2)
	var cb := Combat.new(d)
	cb.profile = Combat.PROFILE_LITE
	var a := creature({"hp": 30, "attacks": [{"id": "sw", "name": "Sword", "ability": "str", "damage": "1d8", "range": 5}]})
	var m1 := creature({"id": "m1", "kind": "monster", "ac": 10, "hp": 40,
		"attacks": [{"id": "claw", "name": "Claw", "to_hit": 3, "damage": "1d6", "range": 5}]})
	var m2 := creature({"id": "m2", "kind": "monster", "ac": 10, "hp": 40,
		"attacks": [{"id": "claw", "name": "Claw", "to_hit": 3, "damage": "1d6", "range": 5}]})
	cb.setup([a], [m1, m2])
	d.forced_d20 = [15]
	cb.resolve_attack(m1, a, m1.attacks[0])
	ok(not cb.is_engaged(a), "no engagement")
	d.forced_d20 = [10, 10]
	cb.act_attack(a, "m2", "sw")
	ok(not _logged(cb, "借机攻击"), "no opportunity attack")
	ok(not cb.act_disengage(a), "no disengage")
	ok(not cb.act_withdraw(a), "no withdraw")
	ok(not cb.act_help(a, a.id), "no help")
	ok(not cb.act_shove(a, "m1"), "no shove")


func test_lite_ignores_legendary_lair_terrain() -> void:
	var ctx := new_state(3)
	var s: GameState = ctx[0]
	s.recruit("lyra")
	var enc: Dictionary = s.pack.encounter("alley_hexer").duplicate(true)
	var cb := Combat.new(ctx[1])
	cb.profile = Combat.PROFILE_LITE
	cb.setup(s.party(), SceneRunner.build_roster(s.pack, enc.monsters), enc)
	eq(cb.legendary_max, 0, "no legendary points")
	eq(cb.terrain.size(), 0, "no terrain tiles")
	eq(cb.boss(), null, "boss block ignored")
	cb.start()
	ok(not _logged(cb, "传奇"), "no legendary log")
	ok(not _logged(cb, "巢穴"), "no lair log")
	ok(not _logged(cb, "地形"), "no terrain log")
	var hexer: Creature = null
	for e in cb.enemies():
		if str(e.data.get("id", "")) == "thornback_hexer":
			hexer = e
			break
	if hexer != null:
		cb.deal_damage(null, hexer, hexer.max_hp / 2, "piercing")
	ok(not _logged(cb, "◆"), "no phase bark")


func test_lite_companions_auto_from_combat_role() -> void:
	eq(CompanionAI.lite_mode_for(creature({"combat_role": "tank"})), "defend", "tank")
	eq(CompanionAI.lite_mode_for(creature({"combat_role": "damage"})), "attack", "damage")
	eq(CompanionAI.lite_mode_for(creature({"combat_role": "control"})), "attack", "control")
	eq(CompanionAI.lite_mode_for(creature({"combat_role": "support"})), "follow", "support")
	var ctx := new_state(5)
	var s: GameState = ctx[0]
	s.recruit("mirelle")
	s.set_mode("mirelle", "attack")
	var cb := _lite(s, ctx[1])
	eq(cb.companion_modes.get("mirelle", ""), "attack", "player mode stored but unused")
	CompanionAI.take_turn(cb, s.creature("mirelle"), "attack")
	eq(cb.guardian_of.get(s.pc_id(), ""), "", "Protection reaction unused in lite")


func test_lite_pc_death_is_game_over_yield_is_not() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.pack.manifest["combat"] = "lite"
	var reasons := []
	r.ended.connect(func(why): reasons.append(why))
	r.start("brawl")
	var cb := r.make_combat()
	ok(cb.is_lite(), "lite fight")
	cb.start()
	cb.deal_damage(null, cb.pc(), cb.pc().max_hp * 3, "slashing")
	cb._check_outcome()
	eq(cb.outcome, "death", "PC death")
	r.resolve_combat(cb.outcome)
	eq(reasons, ["game_over"], "game over")
	var ctx2 := new_state(4)
	var s2: GameState = ctx2[0]
	var r2: SceneRunner = ctx2[2]
	s2.pack.manifest["combat"] = "lite"
	r2.start("brawl")
	var cb2 := r2.make_combat()
	cb2.start()
	ok(cb2.act_yield(), "yield")
	r2.resolve_combat(cb2.outcome)
	ok(s2.flags.get("yielded:tavern_brawl", false), "yield flag")
	ok(not s2.flags.get("_game_over", false), "yield is not game over")


func test_lite_prep_party_and_buffs() -> void:
	var ctx := new_state(6)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	s.recruit("mirelle")
	s.pack.manifest["combat"] = "lite"
	eq(s.fight_party().size(), 3, "empty roster is whole party")
	s.set_fight_party([s.pc_id()])
	eq(s.fight_party().size(), 1, "PC only")
	r.start("brawl")
	var cb := r.make_combat()
	eq(cb.party().size(), 1, "make_combat uses fight_party")
	eq(cb.by_id("lyra"), null, "left-out companion stays out")
	s.set_fight_party([])
	eq(s.fight_party().size(), 3, "reset to whole party")
	ok(s.apply_prep_buff("pc", {"key": "attack", "value": 4}), "buff applied")
	eq(s.pc().modifier_total(["attack"]), 4, "prep attack bonus")
	var raw: Dictionary = s.to_save()
	ok(raw.fight_party_ids.is_empty(), "empty roster saved as empty")
	s.set_fight_party(["lyra"])
	var s2 := GameState.new(s.pack)
	s2.load_save(s.to_save())
	eq(s2.fight_party_ids, s.fight_party_ids, "fight party saved")
	eq(s2.pc().modifier_total(["attack"]), 4, "prep buff saved")
	s.clear_prep_buffs()
	eq(s.pc().modifier_total(["attack"]), 0, "buffs cleared")
	s.apply_prep_buff(s.pc_id(), {"key": "attack", "value": 3})
	var fight := Combat.new(ctx[1])
	fight.profile = Combat.PROFILE_LITE
	fight.setup(s.fight_party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl")))
	fight.outcome = "victory"
	fight._finish()
	eq(s.pc().modifier_total(["attack"]), 0, "encounter buff expires after the fight")


func test_lite_fight_terminates() -> void:
	var wins := 0
	for seed_value in 20:
		var ctx := new_state(seed_value)
		var s: GameState = ctx[0]
		s.recruit("lyra")
		s.recruit("mirelle")
		var cb := _lite(s, ctx[1])
		cb.start()
		var guard := 0
		while cb.outcome == "" and guard < 80:
			guard += 1
			cb.run_until_player()
			if cb.is_player_turn():
				var foes := cb.opponents_of(cb.current())
				if not foes.is_empty():
					cb.act_attack(cb.current(), foes[0].id)
				cb.end_turn()
		ok(cb.outcome != "", "seed %d fight ended" % seed_value)
		ok(cb.round_num <= 20, "seed %d stayed short (round %d)" % [seed_value, cb.round_num])
		if cb.outcome == "victory":
			wins += 1
	ok(wins >= 12, "lite party beats 2 bandits often (won %d/20)" % wins)


func test_lite_panel_hides_srd_micro() -> void:
	var ctx := new_state(19)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	s.pack.manifest["combat"] = "lite"
	r.start("brawl")
	var panel := CombatPanel.new()
	var cb := r.make_combat()
	panel.start(cb, s)
	var guard := 0
	while not cb.is_player_turn() and cb.outcome == "" and guard < 20:
		guard += 1
		cb.run_until_player()
	ok(cb.is_player_turn(), "player turn")
	panel._refresh()
	var actions: Array = []
	for n in panel._actions.get_children():
		if n is Button or n is Label:
			actions.append(n.text)
	var bar := "\n".join(actions)
	ok(bar.contains("防御"), "defend action")
	ok(not bar.contains("闪避"), "no SRD dodge label")
	ok(not bar.contains("撤离") and not bar.contains("后撤") and not bar.contains("推撞"), "no disengage/withdraw/shove")
	ok(not bar.contains("附赠动作"), "no bonus economy")
	ok(panel._modes_hint.visible and panel._modes_hint.text.contains("战斗职责"), "role auto hint")
	ok(not panel._modes.visible, "no mode picker")
	panel.free()
