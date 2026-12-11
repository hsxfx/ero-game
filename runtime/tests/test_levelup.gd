extends "res://tests/test_base.gd"


func _align(s: GameState, delta: int) -> void:
	s.change_alignment("good_evil", delta)


func _ch01() -> ContentPack:
	var dir := ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern")
	var r := PackLoader.load_pack(dir)
	if r.pack == null:
		fail("ch01 failed: %s" % str(r.errors))
	return r.pack


func test_catalog_has_nine_classes_with_tracks() -> void:
	var s: GameState = new_state()[0]
	for cid in ["fighter", "rogue", "wizard", "cleric", "warlock", "paladin", "ranger", "bard", "sorcerer"]:
		var cdef := s.pack.class_def(cid)
		ok(not cdef.is_empty(), "catalog has %s" % cid)
		eq(ClassSystem.pick_set_problems(cdef), [], "%s pick sets offer 2-3 options on every accepted tendency" % cid)
		ok(cdef.has("start") and int(cdef.start.get("hit_die", 0)) >= 6, "%s has a creation start block" % cid)
		for lv in [2, 3, 5]:
			ok(not ClassSystem.pick_options(s, cid, lv).is_empty(), "%s has a level %d choice" % [cid, lv])
		for sk in cdef.skills:
			ok(str(sk.get("description", "")) != "", "%s has a description" % sk.id)
			for sp in sk.get("grants", {}).get("spells", []):
				ok(not SpellBook.get_spell(str(sp)).is_empty(), "%s: spell %s exists" % [sk.id, sp])
	for cid in ["paladin", "ranger", "bard", "sorcerer"]:
		var tracks := {"common": 0, "good": 0, "evil": 0}
		for sk in s.pack.class_def(cid).skills:
			tracks[str(sk.track)] += 1
		ok(tracks.common > 0 and tracks.good > 0 and tracks.evil > 0, "%s has common/good/evil skills: %s" % [cid, tracks])
		ok(s.pack.class_def(cid).tracks.has("good") and s.pack.class_def(cid).tracks.has("evil"), "%s names both tracks" % cid)
	eq(s.pack.class_def("paladin").tracks.good.name, "奉献誓言", "paladin good line is the oath of devotion")
	eq(s.pack.class_def("paladin").tracks.evil.name, "暴君誓言", "paladin evil line is the tyrant oath")
	ok(ClassSystem.feats().size() >= 5, "feat pool")
	eq(s.pack.class_skill("feat_tough").get("feat", false), true, "feats are in the skill index")


func test_level_up_offers_a_real_choice() -> void:
	var s: GameState = new_state()[0]
	var pc := s.pc()
	eq(ClassSystem.pending_count(s, pc), 0, "nothing pending at level 1")
	s.gain_xp(300)
	eq(pc.level, 2, "level 2")
	var picks := ClassSystem.pending_picks(s, pc)
	eq(picks.size(), 1, "one choose-one set")
	eq(picks[0].key, "fighter:2", "fighter level 2 set")
	eq(picks[0].available.size(), 2, "neutral sees the two common options")
	eq(picks[0].options.size(), 4, "all four options are listed for the preview")
	ok(ClassSystem.option_lock_reason(s, pc, s.pack.class_skill("fighter_brutal")).contains("恶途"), "evil option locked with a reason")
	ok(ClassSystem.choose_pick(s, pc, "fighter:2", "fighter_brutal") != "", "a locked option is refused")
	_align(s, 15)
	eq(ClassSystem.pending_picks(s, pc)[0].available.size(), 3, "good tendency adds the good-track option")
	eq(ClassSystem.choose_pick(s, pc, "fighter:2", "fighter_rally"), "", "choose the good option")
	ok("fighter_rally" in pc.learned_skills and not pc.feature("rally").is_empty(), "choice learned with its feature")
	eq(ClassSystem.pending_count(s, pc), 0, "set answered")
	ok(not ("fighter_style_dueling" in pc.learned_skills), "other options are not learned")
	ok(ClassSystem.skill_lock_reason(s, pc, s.pack.class_skill("fighter_style_dueling")).contains("已选"), "unpicked option explains the earlier choice")
	_align(s, -60)
	ok("fighter_rally" in pc.learned_skills, "choice kept after turning evil")
	ok(s.journal.any(func(j): return str(j).contains("振奋号令")), "journal records the choice")


func test_ability_bump_or_feat_at_level_four() -> void:
	var s: GameState = new_state()[0]
	var pc := s.pc()
	s.gain_xp(2700)
	eq(pc.level, 4, "level 4")
	eq(ClassSystem.pending_asi(pc), [4], "ability bump pending at 4")
	eq(ClassSystem.pending_picks(s, pc).size(), 2, "levels 2 and 3 choices pending too")
	ok(ClassSystem.asi_problem(pc, {"str": 3}) != "", "+3 refused")
	ok(ClassSystem.asi_problem(pc, {"str": 1}) != "", "unspent point refused")
	var con_before := int(pc.abilities.con)
	var hp_before := pc.max_hp
	eq(ClassSystem.apply_asi(s, pc, 4, {"con": 2}), "", "con +2")
	eq(int(pc.abilities.con), con_before + 2, "con raised")
	eq(pc.max_hp, hp_before + 4, "higher CON modifier adds 1 HP per level already gained")
	eq(ClassSystem.pending_asi(pc), [], "answered")
	ok(ClassSystem.apply_asi(s, pc, 4, {"str": 2}) != "", "no second bump at the same level")

	var s2: GameState = new_state()[0]
	var pc2 := s2.pc()
	s2.gain_xp(2700)
	var hp2 := pc2.max_hp
	eq(ClassSystem.take_feat(s2, pc2, 4, "feat_tough"), "", "feat instead of the bump")
	eq(pc2.max_hp, hp2 + 8, "tough: +2 HP for each of 4 levels")
	ok(ClassSystem.take_feat(s2, pc2, 4, "feat_alert") != "", "only one answer per ASI level")
	ok(ClassSystem.feat_options(s2, pc2).all(func(f): return str(f.id) != "feat_dark_mark"), "evil feat not offered to a neutral PC")
	var before_lv5 := pc2.max_hp
	s2.gain_xp(6500 - 2700)
	eq(pc2.level, 5, "level 5")
	ok(pc2.max_hp - before_lv5 >= 6 + 2, "later levels keep the tough bonus (%d)" % (pc2.max_hp - before_lv5))
	ok(not pc2.feature("extra_attack").is_empty(), "fighter 5 learns extra attack")


func test_previews_show_both_tracks() -> void:
	var s: GameState = new_state()[0]
	var pv := ClassSystem.level_preview(s, "paladin", 2)
	ok(pv.common.size() == 2 and pv.good.size() == 1 and pv.evil.size() == 1, "paladin 2 preview per track: %s" % str(pv.keys()))
	ok(pv.good[0].get("pick", false), "preview marks choose-one options")
	var pv3 := ClassSystem.level_preview(s, "paladin", 3)
	ok(pv3.good.any(func(x): return x.id == "paladin_aura") and pv3.evil.any(func(x): return x.id == "paladin_dread"), "auto track skills previewed")


func test_change_class_opens_new_choices_and_keeps_old() -> void:
	var s: GameState = new_state()[0]
	var pc := s.pc()
	_align(s, 15)
	s.gain_xp(900)
	eq(pc.level, 3, "level 3")
	ClassSystem.auto_resolve(s, pc)
	var kept: Array = pc.learned_skills.duplicate()
	var gain: Array = ClassSystem.change_preview(s, pc, "paladin", "change").map(func(x): return x.id)
	ok("paladin_devotion" in gain and "paladin_aura" in gain and not ("paladin_tyranny" in gain), "preview lists good-track autos only: %s" % str(gain))
	eq(ClassSystem.change_pick_count(s, pc, "paladin", "change"), 2, "paladin 2 and 3 choices would open")
	var r := ClassSystem.change_class(s, pc, "paladin", "change")
	ok(r.ok, "changed: %s" % r.reason)
	for sid in kept:
		ok(sid in pc.learned_skills, "%s kept" % sid)
	eq(ClassSystem.pending_picks(s, pc).map(func(p): return p.key), ["paladin:2", "paladin:3"], "new class choices pending")
	eq(ClassSystem.change_preview(s, pc, "paladin", "multiclass"), [], "nothing more to learn")


func test_companion_tracks_and_fallen_paladin() -> void:
	var pack := _ch01()
	var s := GameState.new(pack)
	s.new_game()
	for cid in ["aldina", "lyria", "nyx", "brom"]:
		s.recruit(cid)
	eq(ClassSystem.tendency(s, s.creature("aldina")), "good", "Aldina keeps her oath")
	eq(ClassSystem.tendency(s, s.creature("lyria")), "good", "Lyria warden")
	eq(ClassSystem.tendency(s, s.creature("nyx")), "evil", "Nyx infernal bloodline")
	eq(ClassSystem.tendency(s, s.creature("brom")), "evil", "Brom reaver")
	var aldina := s.creature("aldina")
	ok("paladin_devotion" in aldina.learned_skills and not ("paladin_tyranny" in aldina.learned_skills), "devotion oath learned")
	ok("sorc_infernal" in s.creature("nyx").learned_skills, "Nyx learns the infernal line")
	s.flags["aldina_fallen"] = true
	eq(ClassSystem.tendency(s, aldina), "evil", "the fall flag turns her onto the tyrant track")
	s.sync_classes()
	ok("paladin_tyranny" in aldina.learned_skills and "paladin_devotion" in aldina.learned_skills, "tyrant oath learned, devotion kept")


func test_auto_resolve_and_save_roundtrip() -> void:
	var s: GameState = new_state()[0]
	var pc := s.pc()
	_align(s, -20)
	s.gain_xp(2700)
	var n := ClassSystem.auto_resolve(s, pc)
	eq(n, 3, "two picks and one bump")
	eq(ClassSystem.pending_count(s, pc), 0, "nothing left")
	ok("fighter_brutal" in pc.learned_skills and "fighter_killer" in pc.learned_skills, "recommended picks follow the evil track")
	var save := s.to_save()
	var s2 := GameState.new(load_placeholder())
	s2.load_save(save)
	var pc2 := s2.pc()
	eq(pc2.picks_done, pc.picks_done, "picks saved")
	eq(pc2.asi_done, pc.asi_done, "ability bump saved")
	eq(pc2.abilities, pc.abilities, "abilities saved")
	eq(ClassSystem.pending_count(s2, pc2), 0, "nothing re-offered after load")
	eq(pc2.max_hp, pc.max_hp, "max HP saved")


func test_smite_and_spell_dc_hooks() -> void:
	var d := Dice.new(3)
	var cb := Combat.new(d)
	var a := creature({"id": "a", "class": "paladin"})
	var t := creature({"id": "t", "kind": "monster", "ac": 1, "hp": 200})
	a.features.append({"id": "divine_smite", "name": "至圣斩", "type": "buff", "action": "free", "target": "self", "uses": 2, "recharge": "long_rest",
		"modifiers": [{"key": "damage", "die": "2d8", "uses": 1, "label": "至圣斩"}]})
	a.feature_uses["divine_smite"] = 2
	cb.setup([a], [t])
	ok(cb.act_feature(a, "divine_smite", a.id), "smite readied")
	eq(a.modifier_dice(["damage"]).size(), 1, "damage die pending")
	var atk := {"id": "sword", "name": "长剑", "ability": "str", "damage": "1", "damage_type": "slashing", "range": 5}
	d.forced_d20 = [15]
	var res := cb.resolve_attack(a, t, atk)
	ok(res.hit, "hit")
	ok(int(res.damage) >= 1 + 2 + 2, "smite dice added (%d)" % int(res.damage))
	eq(a.modifier_dice(["damage"]).size(), 0, "smite spent on the hit")
	var dc := a.spell_save_dc("cha")
	a.add_modifier({"id": "x", "key": "spell_dc", "value": 1, "duration": "permanent"})
	eq(a.spell_save_dc("cha"), dc + 1, "spell_dc modifier")


func test_levelup_view_builds_for_phones() -> void:
	var s: GameState = new_state()[0]
	s.gain_xp(2700)
	var panel := SheetPanel.new()
	panel.scale_override = 1.7
	panel.open(s, "levelup")
	ok(panel._level_box.visible, "level-up tab visible")
	ok(panel._tab_buttons.levelup.text.contains("（"), "tab shows pending count: %s" % panel._tab_buttons.levelup.text)
	var buttons := _buttons(panel._level, [])
	var choose := buttons.filter(func(b): return b.text.begins_with("选择「"))
	eq(choose.size(), 2, "neutral PC: two selectable options")
	for b in choose:
		ok(b.custom_minimum_size.y >= 64, "touch-sized option button")
	var txt := _texts(panel._level, [])
	ok(txt.any(func(x): return x.contains("需要善途倾向")) and txt.any(func(x): return x.contains("需要恶途倾向")), "both track options shown locked")
	ok(txt.any(func(x): return x.contains("下一级预览")), "next-level preview")
	choose[0].pressed.emit()
	ok(_texts(panel._level, []).any(func(x): return x.contains("习得")), "confirmation note")
	ClassSystem.auto_resolve(s, s.pc())
	panel.refresh()
	ok(_texts(panel._level, []).any(func(x): return x.contains("暂无待选")), "empty state")
	panel.free()


func _buttons(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_buttons(c, out)
	return out


func _texts(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Label:
			out.append((c as Label).text)
		elif c is RichTextLabel:
			out.append((c as RichTextLabel).text)
		_texts(c, out)
	return out
