extends "res://tests/test_base.gd"


func _ch01() -> ContentPack:
	var dir := ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern")
	if not FileAccess.file_exists(dir.path_join("manifest.json")):
		return null
	return PackLoader.load_pack(dir).pack


func test_point_buy_follows_srd() -> void:
	var s: GameState = new_state()[0]
	eq(CharacterBuilder.cost(8), 0, "8 is free")
	eq(CharacterBuilder.cost(13), 5, "13 costs 5")
	eq(CharacterBuilder.cost(15), 9, "15 costs 9")
	for cid in ["fighter", "rogue", "wizard", "cleric", "warlock"]:
		eq(CharacterBuilder.points_spent(CharacterBuilder.suggested(s.pack, cid)), 27, "%s suggestion spends exactly 27" % cid)
	var base := {"str": 15, "dex": 15, "con": 15, "int": 8, "wis": 8, "cha": 8}
	eq(CharacterBuilder.points_left(base), 0, "three 15s = 27")
	ok(not CharacterBuilder.can_raise(base, "int"), "no points left")
	ok(not CharacterBuilder.can_raise({"str": 15, "dex": 8, "con": 8, "int": 8, "wis": 8, "cha": 8}, "str"), "15 is the purchase cap")
	ok(not CharacterBuilder.can_lower(base, "int"), "8 is the floor")
	var ch := CharacterBuilder.default_choices(s.pack, s.pc_id())
	ok(CharacterBuilder.problems(s.pack, ch).is_empty(), "defaults are valid: %s" % str(CharacterBuilder.problems(s.pack, ch)))
	ch.abilities = {"str": 8, "dex": 8, "con": 8, "int": 8, "wis": 8, "cha": 8}
	ch.name = "   "
	var p := " ".join(CharacterBuilder.problems(s.pack, ch))
	ok(p.contains("还有 27 点") and p.contains("名字"), "unspent points and empty name reported: %s" % p)
	ch.abilities = {"str": 15, "dex": 15, "con": 15, "int": 15, "wis": 8, "cha": 8}
	ch.name = "一二三四五六七八九十一二三"
	p = " ".join(CharacterBuilder.problems(s.pack, ch))
	ok(p.contains("超支 9 点") and p.contains("最多 12"), "overspend and long name reported: %s" % p)


func test_human_fighter_build() -> void:
	var s: GameState = new_state()[0]
	var ch := CharacterBuilder.default_choices(s.pack, s.pc_id())
	ch.merge({"name": "艾德", "origin": "human", "class": "fighter", "extra_skill": "stealth"}, true)
	ch.abilities = CharacterBuilder.suggested(s.pack, "fighter")
	s.apply_build(CharacterBuilder.build(s.pack, s.pc_id(), ch), CharacterBuilder.flags_for(s.pack, s.pc_id(), ch))
	var pc := s.pc()
	eq(pc.name, "艾德", "name")
	eq(pc.abilities, {"str": 16, "dex": 14, "con": 15, "int": 9, "wis": 11, "cha": 13}, "SRD human +1 to every score")
	eq(pc.max_hp, 12, "d10 + CON +2")
	eq(pc.ac(), 13 + 2 + 2 + 1, "chain shirt + DEX (cap 2) + shield + defense style")
	ok("stealth" in pc.skill_profs and "athletics" in pc.skill_profs, "class skills plus the 多才多艺 pick")
	ok("str" in pc.save_profs and "con" in pc.save_profs, "fighter saves")
	eq(pc.class_levels, {"fighter": 1}, "class levels")
	ok("fighter_second_wind" in pc.learned_skills, "level-1 class skills learned")
	eq(pc.resistances, [], "humans have no resistance")
	eq(s.pack.character(s.pc_id()).get("name", ""), "艾德", "pack lookups see the build")


func test_tiefling_wizard_in_ch01() -> void:
	var pack := _ch01()
	if pack == null:
		return
	var s := GameState.new(pack)
	s.new_game()
	var pid := s.pc_id()
	eq(s.flags.get("bloodline_hidden_infernal", null), false, "default PC: bloodline dormant")
	var ch := CharacterBuilder.default_choices(pack, pid)
	ch.merge({"name": "薇拉", "origin": "tiefling_bloodline", "class": "wizard"}, true)
	ch.abilities = CharacterBuilder.suggested(pack, "wizard")
	s.apply_build(CharacterBuilder.build(pack, pid, ch), CharacterBuilder.flags_for(pack, pid, ch))
	var pc := s.pc()
	eq(int(pc.abilities.int), 16, "INT 15 + 1")
	eq(int(pc.abilities.cha), 12, "CHA 10 + 2")
	ok("fire" in pc.resistances, "炼狱余烬: fire resistance")
	eq(pc.adjust_damage(10, "fire"), 5, "fire damage halved")
	eq(s.flags.get("bloodline_hidden_infernal", false), true, "bloodline flag set by the origin")
	ok("fire_bolt" in pc.spells and int(pc.spell_slots.get("1", 0)) == 2, "wizard spells from class skills")
	eq(pc.combat_role, "control", "wizard combat role")
	var runner := SceneRunner.new(s, Dice.new(2))
	runner.start(str(pack.chapter(s.chapter_id).get("entry_node", "")))
	ok(not runner.fmt("{%s}" % pid).contains("旅人"), "text placeholders use the chosen name: %s" % runner.fmt("{%s}" % pid))
	s.new_game()
	eq(s.pc().name, pack.characters[pid].name, "a new game drops the previous build")


func test_build_survives_save_and_load() -> void:
	var s: GameState = new_state()[0]
	var ch := CharacterBuilder.default_choices(s.pack, s.pc_id())
	ch.merge({"name": "洛", "origin": "tiefling_bloodline", "class": "rogue"}, true)
	ch.abilities = CharacterBuilder.suggested(s.pack, "rogue")
	s.apply_build(CharacterBuilder.build(s.pack, s.pc_id(), ch))
	var ac := s.pc().ac()
	var save := s.to_save()
	var s2 := GameState.new(s.pack)
	s2.new_game()
	eq(s2.pc().name, s.pack.characters[s2.pc_id()].name, "fresh game uses the pack PC")
	s2.load_save(JSON.parse_string(JSON.stringify(save)))
	eq(s2.pc().name, "洛", "name restored")
	eq(s2.pc().current_class, "rogue", "class restored")
	eq(s2.pc().ac(), ac, "AC restored")
	ok("fire" in s2.pc().resistances, "resistance restored")


func test_creation_panel_flow() -> void:
	var s: GameState = new_state()[0]
	var panel := CreationPanel.new()
	panel.scale_override = 1.7
	panel.open(s.pack, s.pc_id())
	eq(panel.step_key(), "origin", "starts at origin")
	panel.select_origin("tiefling_bloodline")
	panel._go_next()
	panel.select_class("rogue")
	eq(panel.choices.abilities, CharacterBuilder.suggested(s.pack, "rogue"), "untouched spread follows the class suggestion")
	ok(panel.class_text("cleric").contains("不接纳"), "cleric tendency hint names the closed track")
	ok(panel.class_text("rogue").contains("义贼") and panel.class_text("rogue").contains("割喉者"), "both tracks hinted")
	panel._go_next()
	panel.lower("dex")
	eq(panel.step_block(), "还有 2 点没有分配。", "unspent points block the step")
	panel._go_next()
	eq(panel.step_key(), "abilities", "blocked step does not advance")
	panel.raise("dex")
	panel._go_next()
	panel.choices.name = ""
	ok(panel.step_block().contains("名字"), "empty name blocks")
	panel.choices.name = "洛"
	panel._go_next()
	eq(panel.step_key(), "confirm", "confirm step")
	ok(panel.summary_text().contains("洛") and panel.summary_text().contains("游荡者"), "summary shows the build")
	var got := {}
	panel.finished.connect(func(c): got.merge(c))
	panel._go_next()
	eq(str(got.get("class", "")), "rogue", "finished emits the choices")
	ok(not panel.visible, "panel closes")
	panel.free()
