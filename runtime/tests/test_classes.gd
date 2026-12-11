extends "res://tests/test_base.gd"


func _align(s: GameState, delta: int, d: Dice) -> String:
	return Effects.apply(s, {"kind": "alignment", "axis": "good_evil", "delta": delta}, d)


func test_catalog_and_starting_skills() -> void:
	var s: GameState = new_state()[0]
	for cid in ["fighter", "rogue", "wizard", "cleric", "warlock"]:
		ok(s.pack.classes.has(cid), "catalog has %s" % cid)
	eq(s.pack.class_skill("fighter_oath_ward").get("class", ""), "fighter", "skill index knows its class")
	var pc := s.pc()
	eq(pc.class_levels, {"fighter": 1}, "class levels from pack class + level")
	eq(pc.current_class, "fighter", "current class")
	eq(s.tendency(), "neutral", "start neutral")
	ok("fighter_second_wind" in pc.learned_skills and "fighter_style_defense" in pc.learned_skills, "common level-1 skills learned")
	ok(not ("fighter_oath_ward" in pc.learned_skills or "fighter_reaver_menace" in pc.learned_skills), "no track skill while neutral")
	eq(pc.ac(), pc.base_ac + 1, "defense style +1 AC")


func test_good_and_evil_tracks_differ_and_persist() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var pc := s.pc()
	var before_persuasion: int = RulesChecks.check_bonus(pc, "cha", "persuasion").total
	var line := _align(s, ClassSystem.TRACK_THRESHOLD, d)
	eq(s.tendency(), "good", "good tendency at threshold")
	ok(line.contains("倾向转为善途") and line.contains("庇护誓言"), "alignment line reports tendency and learned skill: %s" % line)
	ok("fighter_oath_ward" in pc.learned_skills, "good track skill learned")
	ok(not pc.feature("oath_ward").is_empty(), "guard feature granted")
	eq(RulesChecks.check_bonus(pc, "cha", "persuasion").total, before_persuasion + 2, "oath ward persuasion +2")
	ok(not ("fighter_reaver_menace" in pc.learned_skills), "evil track still closed")
	_align(s, -40, d)
	eq(s.tendency(), "evil", "now evil")
	ok("fighter_reaver_menace" in pc.learned_skills, "evil track learned after the swing")
	ok("fighter_oath_ward" in pc.learned_skills and not pc.feature("oath_ward").is_empty(), "good skill kept after turning evil")
	ok("intimidation" in pc.skill_profs, "menace grants intimidation proficiency")
	eq(Combat.new(d).attack_damage_bonus(pc, {"damage_bonus": 0}), 1, "menace +1 damage")


func test_change_class_keeps_learned_skills() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	_align(s, 20, ctx[1])
	var pc := s.pc()
	var r := ClassSystem.change_class(s, pc, "wizard", "change")
	ok(r.ok, "change ok: %s" % r.reason)
	eq(pc.class_levels, {"wizard": 1}, "all levels moved to wizard")
	eq(pc.current_class, "wizard", "current wizard")
	for sid in ["fighter_second_wind", "fighter_style_defense", "fighter_oath_ward", "wizard_cantrips", "wizard_ward"]:
		ok(sid in pc.learned_skills, "%s learned/kept" % sid)
	ok(not ("wizard_scorch" in pc.learned_skills), "evil wizard track closed for a good PC")
	ok("fire_bolt" in pc.spells and not pc.feature("fire_bolt").is_empty(), "wizard spells usable")
	eq(int(pc.spell_slots.get("1", 0)), 2, "slots granted and filled")
	eq(pc.ac(), pc.base_ac + 2, "fighter defense +1 and wizard ward +1 stack")
	var again := ClassSystem.change_class(s, pc, "rogue", "change")
	ok(not again.ok and str(again.reason).contains("长休"), "once per long rest: %s" % again.reason)
	s.long_rest()
	ok(ClassSystem.change_class(s, pc, "fighter", "change").ok, "allowed again after a long rest")
	ok("wizard_cantrips" in pc.learned_skills and "fire_bolt" in pc.spells, "wizard skills survive changing back")


func test_cleric_and_warlock_are_alignment_gated() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	var pc := s.pc()
	_align(s, -30, ctx[1])
	ok(ClassSystem.change_block_reason(s, pc, "cleric", "change").contains("不接纳恶途"), "cleric refuses evil")
	eq(ClassSystem.change_block_reason(s, pc, "warlock", "change"), "", "warlock takes evil")
	ok(ClassSystem.change_class(s, pc, "warlock", "change").ok, "become warlock")
	ok("warlock_pact" in pc.learned_skills and "warlock_allure" in pc.learned_skills, "warlock common + evil track")
	s.long_rest()
	_align(s, 60, ctx[1])
	var sk := s.pack.class_skill("warlock_bind")
	ok(ClassSystem.skill_lock_reason(s, pc, sk).contains("恶途倾向"), "fallen-from-pact lock reason")
	ok(SheetPanel.build_class_text(s).contains("邪术师不接纳善途倾向"), "sheet explains the refused tendency")
	ok("warlock_allure" in pc.learned_skills, "pact skills kept after turning good")


func test_multiclass_routes_level_ups() -> void:
	var s: GameState = new_state()[0]
	var pc := s.pc()
	ok(ClassSystem.change_class(s, pc, "rogue", "multiclass").ok, "multiclass ok")
	eq(pc.class_levels, {"fighter": 1, "rogue": 0}, "existing levels stay")
	s.gain_xp(300)
	eq(pc.level, 2, "level 2")
	eq(pc.class_levels, {"fighter": 1, "rogue": 1}, "new level went to rogue")
	ok("rogue_expertise" in pc.learned_skills and "stealth" in pc.expertise, "rogue skills learned on level-up")
	ok("fighter_style_defense" in pc.learned_skills, "fighter skills kept")
	eq(ClassSystem.levels_text(s, pc), "战士 1 / 游荡者 1", "levels text")


func test_requirements_and_lock_reasons() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	ok(Effects.check(s, {"kind": "class", "class": "fighter"}), "has fighter")
	ok(not Effects.check(s, {"kind": "class", "class": "fighter", "level": 2}), "not fighter 2")
	ok(not Effects.check(s, {"kind": "class", "class": "rogue"}), "not rogue")
	ok(Effects.check(s, {"kind": "track", "track": "neutral"}), "neutral track")
	ok(Effects.check(s, {"kind": "learned_skill", "skill": "fighter_second_wind"}), "learned skill")
	eq(Effects.class_lock_reason(s, [{"kind": "track", "track": "evil"}]), "需要恶途倾向（善恶 ≤ -10）", "track lock reason")
	eq(Effects.class_lock_reason(s, [{"kind": "class", "class": "wizard"}]), "需要职业：法师", "class lock reason")
	eq(Effects.class_lock_reason(s, [{"kind": "learned_skill", "skill": "rogue_cutthroat"}]), "需要技能：割喉", "skill lock reason")
	var line := Effects.apply(s, {"kind": "learn_skill", "skill": "rogue_cutthroat"}, ctx[1])
	ok(line.contains("割喉") and "rogue_cutthroat" in s.pc().learned_skills, "story grant learns any skill: %s" % line)
	eq(Effects.apply(s, {"kind": "learn_skill", "skill": "rogue_cutthroat"}, ctx[1]), "", "second grant is a no-op")


func test_companion_tendency_from_values() -> void:
	var s: GameState = new_state()[0]
	s.recruit("lyra")
	var lyra := s.creature("lyra")
	eq(ClassSystem.tendency(s, lyra), "good", "good values -> good tendency")
	ok("cleric_mercy" in lyra.learned_skills, "good cleric track for lyra")
	lyra.track_mode = "pc"
	eq(ClassSystem.tendency(s, lyra), "neutral", "mirror the PC")


func test_save_roundtrip_keeps_class_state() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	_align(s, 20, ctx[1])
	ClassSystem.change_class(s, s.pc(), "wizard", "change")
	_align(s, -40, ctx[1])
	var save := s.to_save()
	var s2 := GameState.new(s.pack)
	s2.load_save(save)
	var pc := s2.pc()
	eq(pc.class_levels, {"wizard": 1}, "class levels restored")
	eq(pc.current_class, "wizard", "current class restored")
	for sid in ["fighter_oath_ward", "wizard_ward", "wizard_scorch", "wizard_cantrips"]:
		ok(sid in pc.learned_skills, "%s restored" % sid)
	ok(not pc.feature("oath_ward").is_empty() and not pc.feature("burning_hands").is_empty(), "granted features restored")
	eq(pc.ac(), s.pc().ac(), "AC identical after load")
	ok(s2.class_change_used, "once-per-rest flag restored")


func test_validator_class_fields() -> void:
	var p := load_placeholder()
	var extra := {"classes": [{"id": "fighter", "name": "剑士", "allowed_tracks": ["good"], "skills": [
		{"id": "pack_blade", "name": "剑舞", "level": 1, "track": "common", "grants": {"modifiers": [{"key": "attack", "value": 1}]}}]}]}
	var r := PackLoader.from_documents(p.manifest, _docs(p, [extra]))
	ok(r.errors.is_empty(), "pack class override validates: %s" % str(r.errors))
	if r.pack != null:
		eq(r.pack.class_def("fighter").get("name", ""), "剑士", "pack overrides default class")
		ok(r.pack.classes.has("wizard"), "defaults still present")
		eq(r.pack.class_skill("pack_blade").get("class", ""), "fighter", "pack skill indexed")
	var bad := {"classes": [{"id": "x", "name": "怪", "allowed_tracks": ["chaotic"], "skills": [{"id": "s1", "name": "甲", "track": "lawful", "grants": {"spells": ["nope"]}}]}],
		"nodes": [{"id": "cv", "type": "dialogue", "text": "x", "next": "", "effects": [{"kind": "learn_skill", "skill": "missing"}],
			"choices": [{"text": "a", "next": "", "requires": [{"kind": "track", "track": "grey"}, {"kind": "learned_skill", "skill": "nope"}, {"kind": "class", "class": "jester"}]}]}]}
	r = PackLoader.from_documents(p.manifest, _docs(p, [bad]))
	var all := " | ".join(r.errors)
	for needle in ["allowed track chaotic", "track must be one of [\"common\"", "unknown spell nope", "unknown class skill missing",
			"track must be one of [\"good\"", "unknown class skill nope", "unknown class jester"]:
		ok(all.contains(needle), "error '%s' in %s" % [needle, all])


func test_sheet_class_tab_builds() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	_align(s, 15, ctx[1])
	var txt := SheetPanel.build_class_text(s)
	ok(txt.contains("已习得技能（永久保留）") and txt.contains("庇护誓言") and txt.contains("守誓者"), "class text: %s" % txt)
	ok(txt.contains("掠夺凶威") and txt.contains("需要恶途倾向"), "opposite track shown locked")
	var panel := SheetPanel.new()
	panel.open(s, "class")
	ok(panel._class_v.get_child_count() > 3, "class rows built")
	panel.free()


func _buttons(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_buttons(c, out)
	return out


func test_sheet_compact_layout_for_phones() -> void:
	var s: GameState = new_state()[0]
	var panel := SheetPanel.new()
	panel.scale_override = 1.7
	panel.open(s, "class")
	eq(panel.offset_left, 10.0, "narrow margins")
	var row_buttons := _buttons(panel._class_v, []).filter(func(b): return b.text in ["转职", "兼修"])
	ok(not row_buttons.is_empty(), "class rows have buttons")
	for b in row_buttons:
		ok(b.custom_minimum_size.y >= 64 and b.size_flags_horizontal == Control.SIZE_EXPAND_FILL, "touch-sized full-width button %s" % str(b.custom_minimum_size))
	ok(panel._body.get_theme_font_size("normal_font_size") >= 30, "stats text scaled")
	panel.free()
	var desk := SheetPanel.new()
	desk.scale_override = 1.0
	desk.open(s, "class")
	eq(desk.offset_left, 60.0, "desktop margins unchanged")
	desk.free()


func _choice(v: Dictionary, contains: String) -> Dictionary:
	for c in v.choices:
		if str(c.text).contains(contains):
			return c
	return {}


func test_ch01_tracks_change_the_surrender_scenes() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern")
	if not FileAccess.file_exists(dir.path_join("manifest.json")):
		return
	var r := PackLoader.load_pack(dir)
	ok(r.pack != null, "ch01 loads: %s" % str(r.get("errors", [])))
	if r.pack == null:
		return
	var s := GameState.new(r.pack)
	s.new_game()
	var d := Dice.new(3)
	var runner := SceneRunner.new(s, d)
	eq(s.creature("wren").track_mode, "pc", "Wren mirrors the PC")
	s.recruit("wren")
	_align(s, 12, d)
	ok("fighter_oath_ward" in s.pc().learned_skills, "good PC fighter learned the oath")
	ok("rogue_robin" in s.creature("wren").learned_skills, "Wren followed into the good rogue track")
	runner.start("s06_cellar_fight__gorrick_surrenders")
	var v := runner.view()
	while v.choices.size() == 1 and str(v.choices[0].text) == "继续":
		runner.choose(0)
		v = runner.view()
	var oath := _choice(v, "善途·以誓担保")
	var shake := _choice(v, "恶途·掠夺凶威")
	ok(oath.get("enabled", false), "good-track option open")
	ok(not shake.get("enabled", true) and str(shake.get("reason", "")).contains("恶途倾向"), "evil-track option locked with reason: %s" % str(shake))
	_align(s, -30, d)
	v = runner.view()
	ok(not _choice(v, "善途·以誓担保").get("enabled", true), "good option locks after turning evil")
	ok(_choice(v, "恶途·掠夺凶威").get("enabled", false), "evil option opens")
	ok("fighter_oath_ward" in s.pc().learned_skills, "oath skill still learned")


func _docs(p: ContentPack, extra: Array) -> Array:
	var base := {}
	for k in PackLoader.COLLECTIONS:
		var coll = p.get(k)
		if k != "classes" and typeof(coll) == TYPE_DICTIONARY and not p.manifest.has(k):
			base[k] = coll.values()
	return [base] + extra
