extends "res://tests/test_base.gd"
## Conditions, spells/slots/concentration, opportunity attacks and other SRD combat detail.


func _monster(id: String, over: Dictionary = {}) -> Creature:
	var d := {"id": id, "name": id.capitalize(), "kind": "monster", "ac": 10, "hp": 40,
		"abilities": {"str": 12, "dex": 10, "con": 12, "int": 10, "wis": 10, "cha": 10},
		"attacks": [{"id": "claw", "name": "Claw", "to_hit": 3, "damage": "1d6", "damage_type": "slashing", "range": 5}]}
	d.merge(over, true)
	return Creature.from_dict(d)


func _caster(over: Dictionary = {}) -> Creature:
	var d := {"id": "cleric", "name": "Cleric", "kind": "companion", "level": 3,
		"abilities": {"str": 10, "dex": 10, "con": 14, "int": 10, "wis": 16, "cha": 10},
		"spellcasting_ability": "wis", "spell_slots": {"1": 4, "2": 2},
		"spells": ["sacred_flame", "guiding_bolt", "bless", "cure_wounds", "hold_person", "magic_missile"]}
	d.merge(over, true)
	return creature(d)


func _logged(cb: Combat, needle: String) -> bool:
	for l in cb.combat_log:
		if l.contains(needle):
			return true
	return false


func test_damage_resistance_vulnerability_immunity() -> void:
	var m := _monster("m", {"resistances": ["slashing"], "vulnerabilities": ["fire"], "immunities": ["poison"]})
	eq(m.adjust_damage(9, "slashing"), 4, "resistance halves, rounded down")
	eq(m.adjust_damage(5, "fire"), 10, "vulnerability doubles")
	eq(m.adjust_damage(7, "poison"), 0, "immunity negates")
	eq(m.adjust_damage(7, "cold"), 7, "untyped by traits")
	var cb := Combat.new(Dice.new(1))
	var a := creature()
	cb.setup([a], [m])
	eq(cb.deal_damage(a, m, 9, "slashing"), 4, "deal_damage applies resistance")
	eq(m.hp, 36, "hp reduced by adjusted amount")
	ok(cb.rule_refs.has("damage_resistance"), "wiki ref recorded")


func test_opportunity_attack_on_switching_melee_target() -> void:
	var d := Dice.new(2)
	var cb := Combat.new(d)
	var a := creature({"hp": 30, "attacks": [{"id": "sw", "name": "Sword", "ability": "str", "damage": "1d8", "range": 5}]})
	var m1 := _monster("m1")
	var m2 := _monster("m2")
	cb.setup([a], [m1, m2])
	d.forced_d20 = [15]
	cb.resolve_attack(m1, a, m1.attacks[0])
	ok(cb.is_engaged(a), "melee attack engages")
	d.forced_d20 = [10, 10]
	cb.act_attack(a, "m2", "sw")
	ok(_logged(cb, "%s makes an opportunity attack against T" % m1.name), "leaving m1 provokes")
	ok(not cb.reaction_ready.get("m1", true), "reaction spent")
	ok(cb.engaged_with(a).has(m2) and not cb.engaged_with(a).has(m1), "now engaged with m2 only")


func test_disengage_prevents_opportunity_attacks() -> void:
	var d := Dice.new(3)
	var cb := Combat.new(d)
	var a := creature({"hp": 30})
	var m1 := _monster("m1")
	cb.setup([a], [m1])
	d.forced_d20 = [15]
	cb.resolve_attack(m1, a, m1.attacks[0])
	ok(cb.act_disengage(a), "disengage uses the action")
	ok(cb.act_withdraw(a), "withdraw")
	ok(not _logged(cb, "opportunity attack"), "no OA after Disengage")
	ok(not cb.is_engaged(a), "out of melee")
	ok(not cb.act_withdraw(a), "only one move per turn")


func test_withdraw_provokes_and_grapple_blocks() -> void:
	var d := Dice.new(4)
	var cb := Combat.new(d)
	var a := creature({"hp": 30})
	var m1 := _monster("m1")
	cb.setup([a], [m1])
	d.forced_d20 = [15]
	cb.resolve_attack(m1, a, m1.attacks[0])
	a.add_condition("grappled")
	ok(not cb.act_withdraw(a), "grappled creatures cannot move away")
	a.remove_condition("grappled")
	d.forced_d20 = [15]
	ok(cb.act_withdraw(a), "withdraw")
	ok(_logged(cb, "opportunity attack"), "withdraw without Disengage provokes")


func test_ranged_attack_while_engaged_has_disadvantage() -> void:
	var d := Dice.new(5)
	var cb := Combat.new(d)
	var a := creature({"attacks": [{"id": "bow", "name": "Bow", "ability": "dex", "damage": "1d6", "range": 80}]})
	var m1 := _monster("m1")
	cb.setup([a], [m1])
	d.forced_d20 = [15]
	cb.resolve_attack(m1, a, m1.attacks[0])
	d.forced_d20 = [18, 4]
	var r := cb.resolve_attack(a, m1, a.attacks[0])
	eq(r.natural, 4, "disadvantage from hostile within 5 ft")
	ok("Hostile within 5 ft" in r.adv.dis, "reason shown")


func test_multiattack_and_extra_attack() -> void:
	var cb := Combat.new(Dice.new(6))
	var bear := _monster("bear", {"attacks": [
		{"id": "bite", "name": "Bite", "to_hit": 5, "damage": "1d8", "range": 5},
		{"id": "claws", "name": "Claws", "to_hit": 5, "damage": "2d6", "range": 5}],
		"features": [{"id": "multiattack", "name": "Multiattack", "attacks": ["bite", "claws"]}]})
	var ftr := creature({"level": 5, "features": [{"id": "extra_attack", "name": "Extra Attack"}],
		"attacks": [{"id": "sw", "name": "Sword", "ability": "str", "damage": "1d8", "range": 5}]})
	cb.setup([ftr], [bear])
	eq(cb.attack_sequence(bear, bear.attacks[0]).map(func(x): return x.id), ["bite", "claws"], "multiattack list")
	eq(cb.attack_sequence(ftr, ftr.attacks[0]).size(), 2, "extra attack")
	var before := cb.events.size()
	cb.act_attack(ftr, "bear", "sw")
	eq(cb.events.slice(before).filter(func(e): return e.get("type") == "attack").size(), 2, "two attack rolls in one action")


func test_on_hit_prone_and_standing_up() -> void:
	var d := Dice.new(7)
	var cb := Combat.new(d)
	var a := creature({"hp": 40, "abilities": {"str": 6}})
	var wolf := _monster("wolf", {"attacks": [{"id": "bite", "name": "Bite", "to_hit": 4, "damage": "2d4+2", "range": 5,
		"on_hit": {"condition": "prone", "save": "str", "dc": 11}}]})
	cb.setup([a], [wolf])
	d.forced_d20 = [15, 2]
	cb.resolve_attack(wolf, a, wolf.attacks[0])
	ok(a.has_condition("prone"), "failed STR save -> prone")
	d.forced_d20 = [5, 17]
	var r := cb.resolve_attack(wolf, a, wolf.attacks[0])
	eq(r.natural, 17, "melee vs prone has advantage")
	cb.order = ["t", "wolf"]
	cb.turn_index = 1
	cb.round_num = 1
	cb._next_turn()
	ok(not a.has_condition("prone"), "stands up at start of turn")
	ok(cb.moved, "standing costs movement")


func test_spells_become_features_with_slots() -> void:
	var c := _caster()
	ok(not c.feature("cure_wounds").is_empty(), "spell feature added")
	eq(str(c.feature("cure_wounds").type), "heal", "heal type reused by AI")
	eq(str(c.feature("sacred_flame").type), "save_attack", "cantrip save attack")
	eq(c.lowest_slot(1), 1, "lowest slot")
	eq(c.slots_at_or_above(2), [2], "level 2 slots")
	eq(SpellBook.dice_for(c.feature("cure_wounds"), "heal", 3, 2), "1d8+mod+1d8", "upcast cure wounds")
	eq(SpellBook.dice_for(c.feature("sacred_flame"), "damage", 5, 0), "2d8", "cantrip scaling at 5th")
	eq(SpellBook.dice_for(c.feature("sacred_flame"), "damage", 4, 0), "1d8", "no scaling before 5th")
	var cb := Combat.new(Dice.new(8))
	var m := _monster("m", {"hp": 60})
	cb.setup([c], [m])
	ok(cb.act_feature(c, "magic_missile", "m", 2), "cast at 2nd level")
	eq(int(c.spell_slots["2"]), 1, "2nd-level slot spent")
	eq(int(c.spell_slots["1"]), 4, "1st-level slots untouched")
	ok(_logged(cb, "4 darts"), "upcast adds a dart")
	ok(m.hp <= 60 - 8 and m.hp >= 60 - 20, "4 darts of 1d4+1")
	ok(cb.rule_refs.has("spell_slots"), "spell slot ref")


func test_bless_dice_and_concentration_break() -> void:
	var d := Dice.new(9)
	var cb := Combat.new(d)
	var c := _caster()
	var ally := creature({"id": "ally", "attacks": [{"id": "sw", "ability": "str", "damage": "1d8", "range": 5}]})
	var m := _monster("m", {"ac": 30})
	cb.setup([c, ally], [m])
	ok(cb.act_feature(c, "bless", "ally"), "bless")
	eq(str(c.concentration.get("spell", "")), "bless", "concentrating")
	eq(ally.modifier_dice(["attack"]).size(), 1, "ally gets a d4 on attacks")
	eq(c.modifier_dice(["save.all"]).size(), 1, "caster also blessed (3 targets)")
	d.forced_d20 = [2]
	cb.deal_damage(m, c, 12, "slashing")
	ok(c.concentration.is_empty(), "failed CON save ends concentration")
	eq(ally.modifier_dice(["attack"]).size(), 0, "bless removed from ally")
	ok(_logged(cb, "loses concentration on Bless"), "logged")


func test_hold_person_paralysis_flow() -> void:
	var d := Dice.new(10)
	var cb := Combat.new(d)
	var c := _caster()
	var thug := _monster("thug", {"creature_type": "humanoid", "hp": 30})
	var beast := _monster("beast")
	cb.setup([c], [thug, beast])
	d.forced_d20 = [1]
	ok(cb.act_feature(c, "hold_person", "beast"), "cast on beast")
	ok(not beast.has_condition("paralyzed"), "beasts are unaffected")
	cb.action_used = false
	d.forced_d20 = [1]
	cb.act_feature(c, "hold_person", "thug")
	ok(thug.has_condition("paralyzed"), "failed WIS save -> paralyzed")
	ok(not thug.can_take_actions(), "paralyzed creatures can't act")
	d.forced_d20 = [12]
	var r := cb.resolve_attack(c, thug, {"id": "mace", "name": "Mace", "ability": "str", "damage": "1d6", "range": 5})
	ok(r.hit and r.crit, "melee hit on paralyzed target is a critical hit")
	cb.order = ["cleric", "thug", "beast"]
	cb.turn_index = 0
	cb.round_num = 1
	d.forced_d20 = [20]
	cb._next_turn()
	ok(_logged(cb, "Thug is paralyzed and loses the turn"), "turn lost")
	ok(not thug.has_condition("paralyzed"), "repeat save at end of turn ends it")
	ok(c.concentration.is_empty(), "concentration released when the last target frees itself")


func test_help_grants_one_advantage() -> void:
	var d := Dice.new(11)
	var cb := Combat.new(d)
	var a := creature()
	var ally := creature({"id": "ally", "attacks": [{"id": "sw", "ability": "str", "damage": "1d8", "range": 5}]})
	var m := _monster("m")
	cb.setup([a, ally], [m])
	ok(cb.act_help(a, "ally"), "help")
	d.forced_d20 = [3, 16]
	eq(cb.resolve_attack(ally, m, ally.attacks[0]).natural, 16, "advantage")
	d.forced_d20 = [3, 16]
	eq(cb.resolve_attack(ally, m, ally.attacks[0]).natural, 3, "only the next attack")


func test_shove_knocks_prone() -> void:
	var d := Dice.new(12)
	var cb := Combat.new(d)
	var a := creature({"abilities": {"str": 18}, "proficiencies": {"skills": ["athletics"]}})
	var m := _monster("m")
	cb.setup([a], [m])
	d.forced_d20 = [15, 3]
	ok(cb.act_shove(a, "m"), "shove")
	ok(m.has_condition("prone"), "winner knocks prone")


func test_companion_slot_discipline_by_mode() -> void:
	var c := _caster({"spells": ["sacred_flame", "guiding_bolt"]})
	var cb := Combat.new(Dice.new(13))
	var m := _monster("m", {"ac": 8, "hp": 60})
	cb.setup([c], [m])
	var follow := CompanionAI.best_offense(cb, c, m, false)
	ok(follow.id != "guiding_bolt", "follow/defend keep slots")
	var attack := CompanionAI.best_offense(cb, c, m, true)
	eq(attack.id, "guiding_bolt", "attack mode spends slots on the best damage")


func test_conditions_affect_attacks_and_saves() -> void:
	var d := Dice.new(14)
	var cb := Combat.new(d)
	var a := creature()
	var m := _monster("m")
	cb.setup([a], [m])
	a.add_condition("blinded")
	d.forced_d20 = [17, 2]
	eq(cb.resolve_attack(a, m, {"id": "x", "ability": "str", "damage": "1", "range": 5}).natural, 2, "blinded attacker: disadvantage")
	a.remove_condition("blinded")
	m.add_condition("restrained")
	d.forced_d20 = [2, 17]
	eq(cb.resolve_attack(a, m, {"id": "x", "ability": "str", "damage": "1", "range": 5}).natural, 17, "restrained target: advantage")
	d.forced_d20 = [17, 2]
	eq(RulesChecks.saving_throw(m, "dex", 10, d).natural, 2, "restrained: disadvantage on DEX saves")
	m.add_condition("stunned")
	d.forced_d20 = [20]
	ok(not RulesChecks.saving_throw(m, "str", 5, d).success, "stunned auto-fails STR saves")
	m.condition_immunities = ["frightened"]
	ok(not m.add_condition("frightened"), "condition immunity")


func test_placeholder_hexer_fight_simulates_cleanly() -> void:
	var cast_hold := 0
	var lyra_bless := 0
	var outcomes := {}
	for seed_value in range(1, 31):
		var ctx := new_state(seed_value)
		var s: GameState = ctx[0]
		s.recruit("lyra")
		s.recruit("mirelle")
		var cb := Combat.new(ctx[1])
		cb.setup(s.party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("alley_hexer")))
		cb.companion_modes = s.companion_modes
		cb.start()
		var guard := 0
		while cb.outcome == "" and guard < 300:
			guard += 1
			cb.run_until_player()
			if cb.is_player_turn():
				var foes := cb.opponents_of(cb.pc())
				if not foes.is_empty():
					cb.act_attack(cb.pc(), foes[0].id)
				cb.end_turn()
		ok(cb.outcome != "", "seed %d: fight ends" % seed_value)
		outcomes[cb.outcome] = int(outcomes.get(cb.outcome, 0)) + 1
		for l in cb.combat_log:
			if l.contains("casts Hold Person"):
				cast_hold += 1
			if l.contains("Lyra Thistledown casts Bless"):
				lyra_bless += 1
	ok(cast_hold > 0, "hexer uses Hold Person")
	ok(lyra_bless > 0, "Lyra opens with Bless")
	ok(int(outcomes.get("victory", 0)) > 0, "party can win: %s" % str(outcomes))


func _staged_state(seed_value: int) -> Array:
	var ctx := new_state(seed_value)
	var s: GameState = ctx[0]
	s.pack.encounters["staged_test"] = {"id": "staged_test", "name": "Staged", "monsters": [{"ref": "bandit"}], "xp": 10,
		"staged": {
			"monsters": [{"ref": "bandit", "count": 1}, {"ref": "wolf", "count": 1, "arrives_round": 3}],
			"surrender": {"ref": "bandit", "hp_fraction": 0.5, "next": "after_brawl"},
			"variants": [{"id": "with_lyra", "requires": [{"kind": "in_party", "companion": "lyra"}],
				"monsters": [{"ref": "bandit", "count": 1}, {"ref": "bandit", "count": 1, "arrives_round": 2}]}]}}
	s.pack.nodes["staged_fight"] = {"id": "staged_fight", "type": "combat", "encounter": "staged_test",
		"on_victory": {"next": "chapter_end"}, "on_defeat": {}}
	return ctx


func test_staged_variant_selection_and_ids() -> void:
	var ctx := _staged_state(20)
	var s: GameState = ctx[0]
	var enc := s.pack.encounter("staged_test")
	var plan := SceneRunner.encounter_plan(s, enc)
	eq(plan.variant, "", "base staged roster without lyra")
	eq(plan.monsters.size(), 2, "staged monsters")
	s.recruit("lyra")
	plan = SceneRunner.encounter_plan(s, enc)
	eq(plan.variant, "with_lyra", "companion variant chosen")
	var roster := SceneRunner.build_roster(s.pack, plan.monsters)
	eq(roster.map(func(c): return c.id), ["bandit#1", "bandit#2"], "ids unique across roster entries")
	eq(int(roster[1].data._arrives_round), 2, "arrival round kept")
	eq(str(plan.surrender.get("ref", "")), "bandit", "variant inherits base surrender")


func test_waves_arrive_on_their_round_and_early_when_field_clears() -> void:
	var ctx := _staged_state(21)
	var sr: SceneRunner = ctx[2]
	sr.start("staged_fight")
	var cb := sr.make_combat()
	cb.surrender_rule = {}
	eq(cb.combatants.size(), 2, "PC + bandit at the start")
	eq(cb.reinforcements.size(), 1, "wolf waits")
	cb.start()
	var guard := 0
	while cb.round_num < 3 and cb.outcome == "" and guard < 50:
		guard += 1
		cb.run_until_player()
		if cb.is_player_turn():
			cb.act_dodge(cb.current())
			cb.end_turn()
	ok(cb.by_id("wolf") != null or cb.outcome != "", "wolf joined by round 3")
	if cb.by_id("wolf") != null:
		ok(cb.order.has("wolf"), "wolf in initiative order")
	var ctx2 := _staged_state(22)
	var sr2: SceneRunner = ctx2[2]
	sr2.start("staged_fight")
	var cb2 := sr2.make_combat()
	cb2.surrender_rule = {}
	cb2.start()
	var bandit := cb2.by_id("bandit")
	cb2.deal_damage(cb2.pc(), bandit, 999, "")
	cb2._check_outcome()
	ok(cb2.by_id("wolf") != null, "next wave arrives early when the field is clear")
	eq(cb2.outcome, "", "fight continues")


func test_surrender_ends_fight_and_routes_next() -> void:
	var ctx := _staged_state(23)
	var s: GameState = ctx[0]
	var sr: SceneRunner = ctx[2]
	sr.start("staged_fight")
	var cb := sr.make_combat()
	cb.start()
	var bandit := cb.by_id("bandit")
	cb.deal_damage(cb.pc(), bandit, bandit.max_hp - 2, "")
	eq(cb.outcome, "surrender", "bloodied leader yields")
	eq(cb.surrendered_id, "bandit", "who surrendered")
	ok(bandit.is_conscious(), "surrendered foe is alive")
	var gold_before := s.gold
	sr.resolve_combat(cb.outcome)
	eq(sr.node.get("id", ""), "after_brawl", "surrender.next overrides on_victory.next")
	ok(s.xp > 0, "xp awarded on surrender")
	eq(s.gold, gold_before, "no gold reward configured")


func test_character_level_multiattack_count() -> void:
	var cb := Combat.new(Dice.new(24))
	var thug := _monster("thug", {"multiattack": 2})
	var a := creature({"hp": 40})
	cb.setup([a], [thug])
	eq(cb.attack_sequence(thug, thug.attacks[0]).size(), 2, "integer multiattack repeats the attack")
	var lister := _monster("lister", {"multiattack": ["claw", "claw", "claw"]})
	eq(cb.attack_sequence(lister, lister.attacks[0]).size(), 3, "list multiattack")
