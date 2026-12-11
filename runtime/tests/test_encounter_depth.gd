extends "res://tests/test_base.gd"
## Boss phases, legendary and lair actions, terrain (fire, deep water, cover), monster spellcasting.

const LATIN := "[A-Za-z]"


## Party vs the placeholder hexer boss fight (alley_hexer: cover, dormant lamp oil, one phase).
func _hexer(seed_value: int = 1, enc_over: Dictionary = {}) -> Array:
	var ctx := new_state(seed_value)
	var s: GameState = ctx[0]
	s.recruit("lyra")
	s.recruit("mirelle")
	var enc: Dictionary = s.pack.encounter("alley_hexer").duplicate(true)
	enc.merge(enc_over, true)
	var cb := Combat.new(ctx[1])
	var enemies := SceneRunner.build_roster(s.pack, enc.monsters)
	cb.bestiary = SceneRunner.bestiary_for(s.pack, enc.get("boss", {}))
	cb.setup(s.party(), enemies, enc)
	cb.companion_modes = s.companion_modes
	cb.inventory = s.inventory
	cb.item_defs = s.pack.items
	return [s, cb, enemies, ctx[1]]


func _count(cb: Combat, needle: String) -> int:
	return cb.combat_log.filter(func(l): return l.contains(needle)).size()


func _fresh_turn(cb: Combat) -> void:
	cb.action_used = false
	cb.bonus_used = false
	cb.moved = false


func test_phase_change_barks_once_and_applies_effects() -> void:
	var ctx := _hexer()
	var cb: Combat = ctx[1]
	var boss := cb.boss()
	ok(boss != null and boss.data.id == "thornback_hexer", "boss resolved from the roster")
	eq(cb.legendary_max, 0, "no legendary actions before the phase")
	ok(cb.active_hazard("fire").is_empty(), "lamp oil starts dormant")
	cb.deal_damage(null, boss, boss.max_hp - boss.max_hp / 2, "piercing")
	eq(_count(cb, "◆ 咒术师一脚踢翻油灯"), 1, "zh bark at the phase change")
	ok(not cb.active_hazard("fire").is_empty(), "phase lights the oil")
	eq(cb.legendary_max, 1, "phase unlocks one legendary action per round")
	cb.deal_damage(null, boss, 1, "piercing")
	eq(_count(cb, "◆ 咒术师一脚踢翻油灯"), 1, "a phase fires only once")
	ok(_count(cb, "地形变化") == 1, "terrain change is logged")


func test_round_phase_and_summon() -> void:
	var ctx := _hexer(2, {"boss": {"ref": "thornback_hexer", "phases": [
		{"id": "howl", "at_round": 2, "bark": "咒术师吹响骨哨！", "effects": [{"kind": "summon", "ref": "wolf", "count": 1}]}]}})
	var cb: Combat = ctx[1]
	var before := cb.enemies().size()
	cb.round_num = 2
	cb._round_start()
	eq(cb.enemies().size(), before + 1, "summoned wolf joins")
	ok(cb.enemies().any(func(e): return e.name.contains("援兵")), "summon named as reinforcement in zh")


func test_legendary_action_after_party_turn_only() -> void:
	var ctx := _hexer(3)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var boss := cb.boss()
	cb.deal_damage(null, boss, boss.max_hp - boss.max_hp / 2, "piercing")
	cb._legendary_after(ctx[2][1])
	eq(_count(cb, "传奇动作「反手一刺」"), 0, "no legendary action after an enemy turn")
	cb._legendary_after(s.pc())
	eq(_count(cb, "传奇动作「反手一刺」"), 1, "legendary action after the PC's turn")
	eq(cb.legendary_points, 0, "point spent")
	cb._legendary_after(s.creature("lyra"))
	eq(_count(cb, "传奇动作「反手一刺」"), 1, "no points left this round")


func test_lair_actions_rotate_each_round() -> void:
	var ctx := _hexer(4, {"boss": {"ref": "thornback_hexer", "lair": {"actions": [
		{"id": "rubble", "name": "落石", "save": "dex", "dc": 40, "damage": "2", "targets": "all"},
		{"id": "mend", "name": "暗影缝合", "kind": "heal", "amount": "5"}]}}})
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var hp := s.pc().hp
	cb.round_num = 1
	cb._round_start()
	eq(s.pc().hp, hp - 2, "round 1: rubble hits everyone on a failed save")
	ok(_count(cb, "巢穴动作「落石」") == 1, "zh lair line")
	var boss := cb.boss()
	boss.hp = 10
	cb.round_num = 2
	cb._round_start()
	eq(boss.hp, 15, "round 2: the next lair action heals")


func test_fire_burns_only_creatures_in_melee() -> void:
	var ctx := _hexer(5, {"terrain": [{"id": "blaze", "kind": "fire", "name": "火堆", "damage": "3", "save": "dex", "dc": 40}]})
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	var pc := s.pc()
	var lyra := s.creature("lyra")
	cb._engage(pc, enemies[1])
	var pc_hp := pc.hp
	var lyra_hp := lyra.hp
	cb.round_num = 1
	cb._hazard_tick()
	eq(pc.hp, pc_hp, "no burn in round 1")
	cb.round_num = 2
	cb._hazard_tick()
	eq(pc.hp, pc_hp - 3, "engaged PC burns")
	eq(lyra.hp, lyra_hp, "unengaged companion is safe")
	ok(_count(cb, "被火堆燎到") >= 1, "zh hazard line")


func test_shove_into_fire_deals_damage() -> void:
	var ctx := _hexer(6, {"terrain": [{"id": "blaze", "kind": "fire", "name": "火堆", "damage": "4", "save": "dex", "dc": 12}]})
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var wolf: Creature = ctx[2][1]
	var pc := s.pc()
	pc.add_modifier({"id": "strong", "key": "check.all", "value": 40})
	var hp := wolf.hp
	_fresh_turn(cb)
	ok(cb.act_shove(pc, wolf.id), "shove resolves")
	ok(wolf.has_condition("prone"), "shoved prone")
	eq(wolf.hp, hp - 4, "fell into the fire")


func test_shove_into_deep_water_costs_the_action_to_climb_out() -> void:
	var ctx := _hexer(7, {"terrain": [{"id": "canal", "kind": "deep_water", "name": "运河", "dc": 12}]})
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var wolf: Creature = ctx[2][1]
	var pc := s.pc()
	pc.add_modifier({"id": "strong", "key": "check.all", "value": 40})
	_fresh_turn(cb)
	cb.act_shove(pc, wolf.id)
	ok(wolf.has_condition("in_water"), "shoved into the water")
	ok(not wolf.has_condition("prone"), "not prone")
	ok(not cb.is_engaged(wolf), "out of melee")
	ok(_count(cb, "推进了运河") == 1, "zh shove line")
	cb.reaction_ready[wolf.id] = true
	cb._opportunity_attack(wolf, pc)
	ok(cb.reaction_ready[wolf.id], "no opportunity attacks from the water")
	wolf.add_modifier({"id": "weak", "key": "check.all", "value": -40})
	_fresh_turn(cb)
	cb._start_turn_effects(wolf)
	ok(cb.action_used, "climbing attempt uses the action")
	ok(wolf.has_condition("in_water"), "failed the climb")
	wolf.remove_modifier("weak")
	wolf.add_modifier({"id": "strong", "key": "check.all", "value": 40})
	_fresh_turn(cb)
	cb._start_turn_effects(wolf)
	ok(not wolf.has_condition("in_water"), "climbed out")


func test_cover_raises_ranged_ac_and_dex_saves_out_of_melee() -> void:
	var ctx := _hexer(8, {"terrain": [{"id": "wall", "kind": "cover", "name": "矮墙", "grade": "three_quarters", "side": "party"}]})
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var enemies: Array = ctx[2]
	var pc := s.pc()
	eq(cb.effective_ac(pc, {"range": 80}), pc.ac() + 5, "three-quarters cover vs ranged")
	eq(cb.effective_ac(pc, {"range": 5}), pc.ac(), "no cover vs melee")
	eq(cb.cover_bonus(enemies[0]), 0, "cover is the party's side only")
	var plain: int = RulesChecks.save_bonus(pc, "dex").total
	var d: Dice = ctx[3]
	d.forced_d20 = [10]
	var sv := cb.save_throw(pc, "dex", 10)
	eq(sv.total, 10 + plain + 5, "cover adds to DEX saves")
	ok(pc.modifiers.all(func(m): return m.id != "_cover_save"), "temporary save modifier removed")
	d.forced_d20 = [10]
	eq(cb.save_throw(pc, "dex", 10, true).total, 10 + plain, "sacred flame ignores cover")
	cb._engage(pc, enemies[0])
	eq(cb.cover_bonus(pc), 0, "no cover while engaged in melee")


func test_monster_control_targets_likely_failure_and_skips_immune() -> void:
	var ctx := _hexer(9)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var hexer := cb.boss()
	var f := {}
	for ft in hexer.features:
		if str(ft.get("type", "")) == "save_condition":
			f = ft
	ok(not f.is_empty(), "hexer knows hold person")
	var pc := s.pc()
	var lyra := s.creature("lyra")
	var mirelle := s.creature("mirelle")
	pc.add_modifier({"id": "ward", "key": "save.wis", "value": 20})
	lyra.condition_immunities.append(str(f.condition))
	var pick := MonsterSpells.control_target(cb, hexer, f, [pc, lyra, mirelle])
	eq(pick, mirelle, "warded PC and immune Lyra are skipped")
	mirelle.add_condition(str(f.condition))
	eq(MonsterSpells.control_target(cb, hexer, f, [pc, lyra, mirelle]), null, "nobody sensible left")


func test_monster_healer_patches_badly_hurt_ally() -> void:
	var ctx := _hexer(10)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var priest := creature({"id": "priest", "name": "祭司", "kind": "monster", "hp": 20,
		"spells": ["cure_wounds"], "spell_slots": {"1": 2}, "spellcasting_ability": "wis"})
	priest.faction = "hostile"
	cb.combatants.append(priest)
	cb.engaged[priest.id] = []
	var wolf: Creature = ctx[2][1]
	wolf.hp = 2
	_fresh_turn(cb)
	ok(cb._monster_heal(priest), "priest heals")
	ok(wolf.hp > 2, "wolf healed")
	ok(s.pc().hp == s.pc().max_hp, "nobody hit")


func test_slots_not_wasted_on_nearly_dead() -> void:
	var ctx := _hexer(11)
	var s: GameState = ctx[0]
	var cb: Combat = ctx[1]
	var hexer := cb.boss()
	var pc := s.pc()
	pc.hp = 1
	ok(not MonsterSpells.worth_a_slot(cb, hexer, pc), "a dagger finishes a 1 HP target")
	pc.hp = pc.max_hp
	ok(MonsterSpells.worth_a_slot(cb, hexer, pc) or pc.max_hp < 10, "healthy target can be worth a slot")


func test_validator_checks_boss_and_terrain() -> void:
	var chars := {"boss": {"id": "boss", "attacks": [{"id": "boss_melee_1"}]}, "imp": {"id": "imp"}}
	var errors: Array[String] = []
	PackValidator._battlefield(
		{"ref": "boss", "phases": [
			{"id": "p1", "at_hp_fraction": 0.3, "effects": [{"kind": "hazard", "hazard": "nope"}, {"kind": "summon", "ref": "ghost"}]},
			{"id": "p2", "bark": "喝！", "at_hp_fraction": 0.6, "at_round": 3}],
		"legendary": {"per_round": 1, "actions": [{"id": "a", "name": "挥击", "attack": "claw"}, {"id": "b", "name": "怒吼"}]}},
		[{"id": "pit", "kind": "lava", "name": "坑"}, {"id": "w", "kind": "cover", "name": "墙", "grade": "full"}],
		[{"ref": "boss"}], {"ref": "boss", "hp_fraction": 0.4}, "encounters.x", chars, errors)
	var all := "\n".join(errors)
	for needle in ["needs a bark", "above the surrender", "hazard nope", "summon ref ghost", "exactly one of",
			"attack claw", "needs attack, save", "terrain kind", "cover grade"]:
		ok(all.contains(needle), "validator reports: " + needle)
	var clean: Array[String] = []
	PackValidator._battlefield({"ref": "boss", "phases": [{"id": "p", "bark": "喝！", "at_hp_fraction": 0.6}],
		"legendary": {"per_round": 1, "actions": [{"id": "a", "name": "挥击", "attack": "boss_melee_1"}]}},
		[{"id": "w", "kind": "cover", "name": "墙"}], [{"ref": "boss"}], {"ref": "boss", "hp_fraction": 0.4}, "e", chars, clean)
	eq(clean.size(), 0, "valid boss block passes: %s" % str(clean))


func test_placeholder_pack_validates_with_boss_block() -> void:
	var r := PackLoader.load_pack(PLACEHOLDER)
	ok(r.pack != null and r.errors.is_empty(), "placeholder pack still validates: %s" % str(r.errors))


func test_boss_fights_end_and_log_is_zh() -> void:
	var latin := RegEx.create_from_string(LATIN)
	var ended := 0
	var phased := 0
	for seed_value in 30:
		var ctx := _hexer(100 + seed_value)
		var cb: Combat = ctx[1]
		cb.start()
		var guard := 0
		while cb.outcome == "" and guard < 120:
			guard += 1
			cb.run_until_player()
			if cb.is_player_turn():
				var foes := cb.opponents_of(cb.current())
				if not foes.is_empty():
					cb.act_attack(cb.current(), foes[0].id)
				cb.end_turn()
		if cb.outcome != "":
			ended += 1
		if _count(cb, "◆ 咒术师一脚踢翻油灯") > 0:
			phased += 1
		for l in cb.combat_log:
			var stripped := RegEx.create_from_string("\\d*d\\d+").sub(l, "", true)
			if latin.search(stripped) != null:
				fail("non-zh combat log line: " + l)
	eq(ended, 30, "every boss fight ends")
	ok(phased >= 15, "the phase change happens in most fights (%d/30)" % phased)


func test_field_text_shows_terrain_and_legendary() -> void:
	var ctx := _hexer(12)
	var cb: Combat = ctx[1]
	var boss := cb.boss()
	ok(CombatPanel.field_text(cb).contains("倒塌的货箱"), "cover listed")
	ok(not CombatPanel.field_text(cb).contains("泼洒的灯油"), "dormant hazard hidden")
	cb.deal_damage(null, boss, boss.max_hp - boss.max_hp / 2, "piercing")
	ok(CombatPanel.field_text(cb).contains("传奇动作 1/1"), "legendary points shown")


func test_late_boss_barks_on_arrival_and_phase_precedes_surrender() -> void:
	var ctx := _hexer(13)
	var s: GameState = ctx[0]
	var cb := Combat.new(ctx[3])
	var enc: Dictionary = s.pack.encounter("alley_hexer").duplicate(true)
	var roster := SceneRunner.build_roster(s.pack, enc.monsters)
	var hexer: Creature = roster[0]
	cb.setup(s.party(), [roster[1]], enc)
	cb.surrender_rule = {"ref": "thornback_hexer", "hp_fraction": 0.25}
	cb.add_reinforcement(hexer, 2)
	cb.start()
	eq(_count(cb, "又来几个送上门的"), 0, "no intro before the boss arrives")
	cb._arrivals(2)
	eq(_count(cb, "又来几个送上门的"), 1, "intro bark on arrival")
	cb.deal_damage(null, hexer, hexer.hp - 1, "piercing")
	var lines: Array = cb.combat_log
	var bark := -1
	var yielded := -1
	for i in lines.size():
		if lines[i].contains("踢翻油灯") and bark < 0:
			bark = i
		if lines[i].contains("投降") and yielded < 0:
			yielded = i
	ok(bark >= 0 and yielded > bark, "phase bark logged before the surrender (%d, %d)" % [bark, yielded])
