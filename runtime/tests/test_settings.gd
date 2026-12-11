extends "res://tests/test_base.gd"

const SettingsScript := preload("res://scripts/autoload/settings.gd")


func test_difficulty_presets() -> void:
	eq(Difficulty.valid("nope"), "standard", "unknown preset falls back")
	eq(Difficulty.scaled_hp(20, "story"), 12, "story hp x0.6")
	eq(Difficulty.scaled_hp(20, "hard"), 27, "hard hp x1.35")
	eq(Difficulty.scaled_hp(1, "story"), 1, "hp never below 1")
	eq(Difficulty.dc(12, "story"), 9, "story dc -3")
	eq(Difficulty.dc(12, "hard"), 14, "hard dc +2")
	eq(Difficulty.dc(2, "story"), 1, "dc never below 1")
	eq(Difficulty.gold(10, "story"), 15, "story gold x1.5")
	eq(Difficulty.gold(10, "hard"), 8, "hard gold x0.75 rounds")
	eq(Difficulty.gold(-10, "story"), -10, "losses unchanged")
	for id in Difficulty.IDS:
		ok(Difficulty.NAMES.has(id) and Difficulty.BLURBS.has(id), "%s has zh name and blurb" % id)


func _fight_state(difficulty: String) -> Array:
	var ctx := new_state(5)
	var s: GameState = ctx[0]
	s.difficulty = difficulty
	s.pack.encounters["diff_test"] = {"id": "diff_test", "name": "测试", "monsters": [{"ref": "bandit"}], "xp": 10,
		"staged": {"monsters": [{"ref": "bandit", "count": 1}, {"ref": "wolf", "count": 1, "arrives_round": 2}]}}
	s.pack.nodes["diff_fight"] = {"id": "diff_fight", "type": "combat", "encounter": "diff_test",
		"on_victory": {"next": "chapter_end"}, "on_defeat": {}}
	ctx[2].start("diff_fight")
	return ctx


func test_enemy_hp_scales_with_difficulty() -> void:
	var base := {}
	for c in _fight_state("standard")[2].make_combat().combatants:
		base[c.id] = c.max_hp
	ok(base.has("bandit"), "bandit in the fight")
	for id in ["story", "hard"]:
		var cb: Combat = _fight_state(id)[2].make_combat()
		var bandit := cb.by_id("bandit")
		eq(bandit.max_hp, Difficulty.scaled_hp(base.bandit, id), "%s bandit max hp" % id)
		eq(bandit.hp, bandit.max_hp, "%s bandit starts at full hp" % id)
		eq(cb.pc().max_hp, cb.pc().hp, "party untouched")
		ok(cb.reinforcements.size() == 1, "reinforcement kept")
	var pc_std: int = _fight_state("standard")[2].make_combat().pc().max_hp
	eq(_fight_state("story")[2].make_combat().pc().max_hp, pc_std, "pc hp unchanged by difficulty")


func test_check_dc_and_label_follow_difficulty() -> void:
	var ctx := new_state(3)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	r.start("faelwen_hello")
	var c := {"skill": "persuasion", "dc": 12}
	d.forced_d20 = [10]
	eq(int(r.roll_check(c).dc), 12, "standard dc")
	ok(r.check_label(c).contains("12"), "standard label")
	s.difficulty = "story"
	d.forced_d20 = [10]
	eq(int(r.roll_check(c).dc), 9, "story dc")
	ok(r.check_label(c).contains("9"), "story label shows adjusted dc")
	s.difficulty = "hard"
	d.forced_d20 = [10]
	eq(int(r.roll_check(c).dc), 14, "hard dc")


func test_gold_rewards_scale() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	s.gold = 0
	s.difficulty = "story"
	var lines := Effects.apply_all(s, [{"kind": "gold", "delta": 10}], d)
	eq(s.gold, 15, "story gold gain")
	ok(str(lines[0]).contains("+15"), "line shows scaled gold")
	Effects.apply_all(s, [{"kind": "gold", "delta": -4}], d)
	eq(s.gold, 11, "spending unchanged")
	s.difficulty = "hard"
	Effects.apply_all(s, [{"kind": "gold", "delta": 10}], d)
	eq(s.gold, 19, "hard gold gain")
	s.difficulty = "story"
	s.gold = 0
	var line := Effects.reward(s, {"gold": 10})
	eq(s.gold, 15, "reward bundle gold scales too")
	ok(line.contains("剧情难度"), "reward line names the difficulty bonus")


func test_difficulty_saved_with_run() -> void:
	var s: GameState = new_state(1)[0]
	s.difficulty = "hard"
	var t := GameState.new(s.pack)
	t.load_save(s.to_save())
	eq(t.difficulty, "hard", "round trip")
	var old := s.to_save()
	old.erase("difficulty")
	t.load_save(old)
	eq(t.difficulty, "standard", "old saves read as standard")
	var next := GameState.new(s.pack)
	next.new_game()
	next.carry_from(s)
	eq(next.difficulty, "hard", "carried into the next chapter")


func test_view_read_flag() -> void:
	var ctx := new_state(1)
	var r: SceneRunner = ctx[2]
	r.start("faelwen_hello")
	eq(r.view().read, false, "first visit unread")
	r.start("faelwen_hello")
	eq(r.view().read, true, "seen this run")
	var r2: SceneRunner = new_state(1)[2]
	r2.read_log = {"faelwen_hello": true}
	r2.start("faelwen_hello")
	eq(r2.view().read, true, "read in an earlier run")


func _settings(dir: String) -> Node:
	var st: Node = SettingsScript.new()
	st.path = dir.path_join("settings.cfg")
	st.read_log_path = dir.path_join("read_log.json")
	return st


func test_settings_persist_and_validate() -> void:
	var dir := OS.get_user_data_dir().path_join("test_settings")
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["settings.cfg", "read_log.json"]:
		DirAccess.remove_absolute(dir.path_join(f))
	var st := _settings(dir)
	st.set_value("difficulty", "story")
	st.set_value("text_speed", "fast")
	st.set_value("auto_advance", true)
	st.set_value("font_size", "xlarge")
	st.set_value("skip_read", true)
	st.set_value("auto_delay", "bogus")
	eq(st.auto_delay, "normal", "invalid value falls back")
	st.mark_read("p1", "n1")
	st.save_read_log()
	st.free()
	var st2 := _settings(dir)
	st2.load_settings()
	st2.load_read_log()
	eq(st2.values(), {"difficulty": "story", "text_speed": "fast", "auto_advance": true,
		"auto_delay": "normal", "font_size": "xlarge", "skip_read": true}, "reloaded")
	eq(st2.font_scale(), 1.3, "font scale")
	eq(st2.chars_per_second(), 90.0, "fast cps")
	ok(st2.read_set("p1").has("n1"), "read log reloaded")
	eq(st2.read_set("p2"), {}, "other pack empty")
	st2.reset()
	eq(st2.values(), SettingsScript.DEFAULTS, "reset to defaults")
	st2.free()


func test_auto_advance_only_takes_plain_continue() -> void:
	var dp := DialoguePanel.new()
	var cont := {"index": 0, "text": "继续", "enabled": true, "kind": ""}
	ok(dp.auto_eligible({"type": "dialogue", "choices": [cont]}), "lone 继续 on dialogue")
	ok(not dp.auto_eligible({"type": "intimate", "choices": [cont]}), "never intimate")
	ok(not dp.auto_eligible({"type": "end", "choices": [cont]}), "never endings")
	ok(not dp.auto_eligible({"type": "dialogue", "choices": [cont, cont]}), "never with two choices")
	var check := cont.duplicate()
	check.kind = "check"
	ok(not dp.auto_eligible({"type": "dialogue", "choices": [check]}), "never a check")
	var off := cont.duplicate()
	off.enabled = false
	ok(not dp.auto_eligible({"type": "dialogue", "choices": [off]}), "never a disabled choice")
	dp.free()
