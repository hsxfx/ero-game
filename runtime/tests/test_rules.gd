extends "res://tests/test_base.gd"


func test_ability_mod_and_prof() -> void:
	eq(Srd.ability_mod(10), 0, "mod 10")
	eq(Srd.ability_mod(9), -1, "mod 9")
	eq(Srd.ability_mod(1), -5, "mod 1")
	eq(Srd.ability_mod(20), 5, "mod 20")
	eq(Srd.proficiency_bonus(1), 2, "pb 1")
	eq(Srd.proficiency_bonus(5), 3, "pb 5")
	eq(Srd.proficiency_bonus(17), 6, "pb 17")
	eq(Srd.level_for_xp(299), 1, "lvl 299xp")
	eq(Srd.level_for_xp(300), 2, "lvl 300xp")
	eq(Srd.resolve_dc("hard"), 20, "dc hard")


func test_dice_parse_and_crit() -> void:
	var p := Dice.parse("2d6+3")
	eq([p.count, p.sides, p.bonus], [2, 6, 3], "parse 2d6+3")
	p = Dice.parse("1d10+level", {"level": 4})
	eq(p.bonus, 4, "level var")
	p = Dice.parse("d4-1")
	eq([p.count, p.sides, p.bonus], [1, 4, -1], "parse d4-1")
	var d := Dice.new(7)
	var r := d.roll("1d8+2", {}, true)
	eq(r.rolls.size(), 2, "crit doubles dice")
	ok(r.total >= 4 and r.total <= 18, "crit range")
	eq(Dice.average("2d6+1"), 8.0, "average")


func test_advantage_combination() -> void:
	eq(Dice.combine_adv(true, true), Dice.Adv.NORMAL, "adv+dis cancel")
	eq(Dice.combine_adv(true, false), Dice.Adv.ADVANTAGE, "adv")
	var d := Dice.new(1)
	d.forced_d20 = [3, 17]
	eq(d.d20(Dice.Adv.ADVANTAGE).natural, 17, "adv takes high")
	d.forced_d20 = [3, 17]
	eq(d.d20(Dice.Adv.DISADVANTAGE).natural, 3, "dis takes low")


func test_skill_check_breakdown_with_charm() -> void:
	var c := creature({"resources": {"charm": 45}})
	var d := Dice.new(1)
	d.forced_d20 = [10]
	var r := RulesChecks.ability_check(c, "", "persuasion", 15, d)
	# CHA 16 (+3) + prof 2 + charm 45/20=2 => +7
	eq(r.bonus, 7, "persuasion bonus")
	eq(r.total, 17, "total")
	ok(r.success, "success vs 15")
	ok("skills" in r.rule_refs, "rule refs")


func test_nat20_no_auto_success_on_checks() -> void:
	var c := creature({"abilities": {"str": 1, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}})
	var d := Dice.new(1)
	d.forced_d20 = [20]
	var r := RulesChecks.ability_check(c, "str", "", 30, d)
	ok(not r.success, "nat 20 not auto success on checks")


func test_modifiers_and_uses() -> void:
	var c := creature()
	c.add_modifier({"id": "a", "key": "skill.persuasion", "value": 2, "duration": "long_rest"})
	c.add_modifier({"id": "b", "key": "check.cha", "mode": "dis", "uses": 1, "duration": "long_rest"})
	var d := Dice.new(1)
	d.forced_d20 = [15, 4]
	var r := RulesChecks.ability_check(c, "cha", "persuasion", 10, d)
	eq(r.adv, Dice.Adv.DISADVANTAGE, "dis from modifier")
	eq(r.natural, 4, "took low die")
	ok(c.modifiers.size() == 1, "uses-limited modifier consumed")
	c.expire("short_rest")
	eq(c.modifiers.size(), 1, "long_rest mod survives short rest")
	c.long_rest()
	eq(c.modifiers.size(), 0, "long rest clears")


func test_spent_stamina_disadvantage() -> void:
	var c := creature()
	c.stamina = 0
	var d := Dice.new(1)
	d.forced_d20 = [18, 2]
	var r := RulesChecks.ability_check(c, "str", "athletics", 10, d)
	eq(r.adv, Dice.Adv.DISADVANTAGE, "spent gives dis on STR")
	d.forced_d20 = [18]
	r = RulesChecks.ability_check(c, "cha", "persuasion", 10, d)
	eq(r.adv, Dice.Adv.NORMAL, "spent does not affect CHA")


func test_saves_and_autofail() -> void:
	var c := creature()
	var d := Dice.new(1)
	d.forced_d20 = [10]
	var r := RulesChecks.saving_throw(c, "str", 14, d)
	eq(r.bonus, 4, "str save +2 mod +2 prof")
	ok(r.success, "14 vs 14")
	c.add_condition("unconscious")
	d.forced_d20 = [20]
	r = RulesChecks.saving_throw(c, "dex", 5, d)
	ok(not r.success, "unconscious auto-fails DEX")


func test_passive_and_group() -> void:
	var c := creature()
	eq(RulesChecks.passive_score(c, "cha", "persuasion"), 15, "passive 10+3+2")
	c.add_modifier({"id": "x", "key": "skill.persuasion", "mode": "adv"})
	eq(RulesChecks.passive_score(c, "cha", "persuasion"), 20, "passive adv +5")
	var d := Dice.new(1)
	d.forced_d20 = [20, 1]
	var g := RulesChecks.group_check([creature(), creature()], "str", "athletics", 10, d)
	ok(g.success, "half succeed = group success")


func test_death_and_damage() -> void:
	var c := creature()
	c.take_damage(10)
	ok(c.has_condition("unconscious") and not c.dead, "pc at 0 unconscious")
	c.take_damage(1, true)
	eq(c.death_failures, 2, "crit at 0 = 2 failures")
	c.take_damage(1)
	ok(c.dead, "3 failures = dead")
	var c2 := creature()
	c2.take_damage(25)
	ok(c2.dead, "massive damage kills instantly")
	var m := creature({"kind": "monster"})
	m.faction = "hostile"
	m.take_damage(10)
	ok(m.dead, "monster dies at 0")


func test_pack_wiki_categories_are_zh() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern"))
	ok(r.pack != null, "ch01 pack loads")
	if r.pack == null:
		return
	var w := RulesWiki.load_default(r.pack)
	eq(w.entry("ch01_modifiers").get("category", ""), "本作规则", "house -> 本作规则")
	eq(w.entry("ch01_cover").get("category", ""), "核心规则", "srd -> 核心规则")
	ok(not "house" in w.categories and not "srd" in w.categories, "no raw category ids listed")
	eq(r.pack.rules_entries["ch01_modifiers"].category, "house", "pack data itself untouched")
