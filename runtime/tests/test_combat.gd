extends "res://tests/test_base.gd"


func _party(s: GameState) -> void:
	s.recruit("lyra")
	s.recruit("mirelle")


func test_initiative_order_sorted() -> void:
	var ctx := new_state(3)
	var s: GameState = ctx[0]
	_party(s)
	var cb := Combat.new(ctx[1])
	cb.setup(s.party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl")))
	cb.start()
	for i in cb.order.size() - 1:
		ok(cb.initiative[cb.order[i]] >= cb.initiative[cb.order[i + 1]], "initiative descending")
	eq(cb.order.size(), 5, "3 party + 2 bandits")
	ok(cb.by_id("bandit#1") != null and cb.by_id("bandit#2") != null, "unique monster ids")


func test_attack_hit_crit_miss() -> void:
	var d := Dice.new(1)
	var cb := Combat.new(d)
	var a := creature({"attacks": [{"id": "sw", "name": "Sword", "ability": "str", "damage": "1d8"}]})
	var t := creature({"id": "m", "kind": "monster", "ac": 30, "hp": 50})
	cb.setup([a], [t])
	d.forced_d20 = [20]
	var r := cb.resolve_attack(a, t, a.attacks[0])
	ok(r.hit and r.crit, "nat 20 hits vs AC 30 and crits")
	d.forced_d20 = [1]
	t.base_ac = 1
	r = cb.resolve_attack(a, t, a.attacks[0])
	ok(not r.hit, "nat 1 misses vs AC 1")
	d.forced_d20 = [12]
	t.base_ac = 16
	r = cb.resolve_attack(a, t, a.attacks[0])
	# 12 + str 2 + prof 2 = 16 vs 16 -> hit
	ok(r.hit and not r.crit, "meets AC hits")


func test_dodge_imposes_disadvantage() -> void:
	var d := Dice.new(1)
	var cb := Combat.new(d)
	var a := creature({"attacks": [{"id": "sw", "ability": "str", "damage": "1d8"}]})
	var t := creature({"id": "m", "kind": "monster", "ac": 10, "hp": 50})
	cb.setup([a], [t])
	t.add_condition("dodging")
	d.forced_d20 = [18, 3]
	var r := cb.resolve_attack(a, t, a.attacks[0])
	eq(r.natural, 3, "dodge -> disadvantage")


func test_protection_guard_reaction() -> void:
	var ctx := new_state(5)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	_party(s)
	var cb := Combat.new(d)
	var enemies := SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl"))
	cb.setup(s.party(), enemies)
	cb.act_feature(s.creature("mirelle"), "protection", s.pc_id())
	eq(cb.guardian_of.get(s.pc_id(), ""), "mirelle", "mirelle guards pc")
	d.forced_d20 = [19, 2]
	var r := cb.resolve_attack(enemies[0], s.pc(), enemies[0].attacks[0])
	eq(r.natural, 2, "protection imposes disadvantage")
	d.forced_d20 = [19]
	r = cb.resolve_attack(enemies[1], s.pc(), enemies[1].attacks[0])
	eq(r.natural, 19, "reaction used once per round")


func test_companion_modes_target_selection() -> void:
	var ctx := new_state(9)
	var s: GameState = ctx[0]
	_party(s)
	var cb := Combat.new(ctx[1])
	var enemies := SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl"))
	cb.setup(s.party(), enemies)
	enemies[0].hp = 9
	enemies[1].hp = 3
	cb.last_target_of[s.pc_id()] = enemies[0].id
	cb.last_attacker_of[s.pc_id()] = enemies[1].id
	var lyra := s.creature("lyra")
	eq(CompanionAI.pick_target(cb, lyra, "follow").id, enemies[0].id, "follow focuses PC target")
	eq(CompanionAI.pick_target(cb, lyra, "attack").id, enemies[1].id, "attack hunts weakest")
	eq(CompanionAI.pick_target(cb, lyra, "defend").id, enemies[1].id, "defend punishes PC's attacker")


func test_defend_mode_heals_pc_and_guards() -> void:
	var ctx := new_state(11)
	var s: GameState = ctx[0]
	_party(s)
	var cb := Combat.new(ctx[1])
	cb.setup(s.party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl")))
	s.pc().hp = 4
	var lyra := s.creature("lyra")
	var before := s.pc().hp
	CompanionAI.take_turn(cb, lyra, "defend")
	ok(s.pc().hp > before, "defend heals PC under 50%")
	eq(lyra.spell_slots["1"], 1, "slot spent")
	cb.action_used = false
	cb.bonus_used = false
	CompanionAI.take_turn(cb, s.creature("mirelle"), "defend")
	eq(cb.guardian_of.get(s.pc_id(), ""), "mirelle", "defend guards pc")


func test_full_fight_terminates() -> void:
	var wins := 0
	for seed_value in 40:
		var ctx := new_state(seed_value)
		var s: GameState = ctx[0]
		_party(s)
		var cb := Combat.new(ctx[1])
		cb.setup(s.party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl")))
		cb.companion_modes = s.companion_modes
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
		ok(cb.outcome != "", "seed %d fight ended" % seed_value)
		if cb.outcome == "victory":
			wins += 1
	ok(wins >= 30, "full party should beat 2 bandits most of the time (won %d/40)" % wins)


func test_death_saves_in_combat() -> void:
	var d := Dice.new(1)
	var cb := Combat.new(d)
	var p := creature({"id": "p"})
	var m := creature({"id": "m", "kind": "monster", "hp": 50})
	cb.setup([p], [m])
	p.take_damage(10)
	d.forced_d20 = [5, 5, 5]
	cb._death_save(p)
	cb._death_save(p)
	cb._death_save(p)
	ok(p.dead, "three failed death saves")
	var p2 := creature({"id": "p2"})
	p2.take_damage(10)
	d.forced_d20 = [20]
	cb._death_save(p2)
	eq(p2.hp, 1, "nat 20 death save = 1 hp")


func test_potion_item() -> void:
	var ctx := new_state(2)
	var s: GameState = ctx[0]
	var cb := Combat.new(ctx[1])
	cb.setup(s.party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl")))
	cb.inventory = s.inventory
	cb.item_defs = s.pack.items
	s.pc().hp = 2
	ok(cb.act_item(s.pc(), "potion_healing"), "potion used")
	ok(s.pc().hp >= 6, "healed 2d4+2")
	eq(s.inventory.potion_healing, 1, "potion consumed from shared inventory")
	ok(not cb.act_item(s.pc(), "potion_healing"), "action already used")
