extends "res://tests/test_base.gd"
## Choice overlay: full wrapping text, outcome blurbs, cancel does not commit.


func _tiny(extra_nodes: Array):
	var m := {"schema_version": "0.1.0", "id": "choice_ui", "version": "1", "title": "选", "adult_only": true,
		"entry": {"chapter": "c"}}
	var docs := [{
		"characters": [{"id": "p", "kind": "pc", "name": "巴伦", "age": 22, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8},
			{"id": "vera", "kind": "companion", "name": "薇拉", "age": 22, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 12}, "hp": 8}],
		"chapters": [{"id": "c", "title": "C", "entry_node": "branch"}],
		"nodes": extra_nodes,
	}]
	var r := PackLoader.from_documents(m, docs)
	if r.pack == null:
		fail("tiny pack: %s" % str(r.errors))
		return null
	return r.pack


func test_authored_hint_wins() -> void:
	var p = _tiny([
		{"id": "branch", "type": "dialogue", "text": "选。", "choices": [
			{"id": "a", "text": "往东走很远很远很远很远很远很远很远很远很远很远很远很远。", "hint": "会遇见她。", "next": "end"},
			{"id": "b", "text": "往西。", "next": "end"}]},
		{"id": "end", "type": "end", "text": "完。",
			"wrap": {"recap": "收束。", "closed": [{"id": "q", "status": "resolved", "summary": "了结。"}],
				"continuing": [{"id": "road", "summary": "还在前头。"}], "handoff": "接下章。"}},
	])
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("branch")
	var v := r.view()
	ok(v.needs_confirm, "two options need confirm")
	eq(str(v.choices[0].blurb), "会遇见她。", "authored hint")
	ok(str(v.choices[0].text).contains("往东走很远"), "full option text in view")


func test_derived_from_option_tag_and_check_dest() -> void:
	var p = _tiny([
		{"id": "branch", "type": "dialogue", "text": "【分支】", "choices": [
			{"id": "a", "text": "选项 A（隐忍观察）：压下眼底翻涌的杀意，低头默不作声地抹去脸上的泥浆。", "next": "chk"},
			{"id": "b", "text": "选项 B（市井反唇）：抹掉嘴角泥浆，不紧不慢地站起身。", "next": "end"}]},
		{"id": "chk", "type": "check", "text": "检定。", "check": {"skill": "insight", "dc": 13},
			"on_success": {"next": "end"}, "on_failure": {"next": "end"}},
		{"id": "end", "type": "end", "text": "完。",
			"wrap": {"recap": "收束。", "closed": [{"id": "q", "status": "resolved", "summary": "了结。"}],
				"continuing": [{"id": "road", "summary": "还在前头。"}], "handoff": "接下章。"}},
	])
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("branch")
	var v := r.view()
	ok(str(v.choices[0].blurb).contains("隐忍观察"), "Drive parenthetical")
	ok(str(v.choices[0].blurb).contains("洞悉"), "dest check skill")
	ok(str(v.choices[1].blurb).contains("市井反唇"), "second tag")
	ok(str(v.choices[0].text).contains("压下眼底翻涌的杀意"), "full wrapping source text kept")


func test_intimate_role_and_effects_blurb() -> void:
	var p = _tiny([
		{"id": "branch", "type": "intimate", "consent": true, "speaker": "vera", "participants": ["pc", "vera"],
			"tags": ["consensual", "mod_service"], "text": "门关着。", "choices": [
			{"id": "ok", "role": "accept", "text": "按着她的后脑，让她含到底", "stamina_cost": 2,
				"effects": [{"kind": "stat", "stat": "charm", "delta": 2}, {"kind": "relationship", "npc": "vera", "delta": 1}], "next": "end"},
			{"id": "no", "role": "refuse", "text": "拍拍她的肩，今晚不要",
				"effects": [{"kind": "relationship", "npc": "vera", "delta": -1}], "next": "end"},
			{"id": "alt", "role": "alternate", "text": "只要她按着你的肩，让你躺平睡",
				"effects": [{"kind": "stat", "stat": "stamina", "delta": 1}], "next": "end"}]},
		{"id": "end", "type": "end", "text": "完。",
			"wrap": {"recap": "收束。", "closed": [{"id": "q", "status": "resolved", "summary": "了结。"}],
				"continuing": [{"id": "road", "summary": "还在前头。"}], "handoff": "接下章。"}},
	])
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("branch")
	var v := r.view()
	ok(str(v.choices[0].blurb).contains("答应她"), "accept")
	ok(str(v.choices[0].blurb).contains("体力"), "stamina cost")
	ok(str(v.choices[0].blurb).contains("薇拉"), "affinity")
	ok(str(v.choices[1].blurb).contains("推开"), "refuse")
	ok(str(v.choices[2].blurb).contains("不碰人"), "alternate")


func test_lone_continue_skips_confirm() -> void:
	var ctx := new_state(1)
	var r: SceneRunner = ctx[2]
	r.start("faelwen_hello")
	ok(r.view().choices.size() > 1, "faelwen is a real choice")
	ok(r.view().needs_confirm, "needs confirm")
	var dp := DialoguePanel.new()
	ok(not dp.auto_eligible(r.view()), "auto never on a real choice")
	ok(DialoguePanel.needs_confirm(r.view()), "static")
	var cont := {"type": "dialogue", "choices": [{"index": 0, "text": "继续", "enabled": true, "kind": ""}]}
	ok(not DialoguePanel.needs_confirm(cont), "lone 继续")
	ok(dp.auto_eligible(cont), "auto still takes lone 继续")
	dp.free()


func test_cancel_does_not_commit() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("lyra_intro")
	var v := r.view()
	ok(v.needs_confirm, "lyra is a real fork")
	var sheet := ChoiceSheet.new()
	var committed := [-1]
	sheet.confirmed.connect(func(i):
		committed[0] = i
		r.choose(i))
	sheet.present(v.choices, 18)
	ok(sheet.wraps_fully(), "labels wrap, no ellipsis")
	ok(sheet.has_options(), "options loaded")
	var node := str(r.node.id)
	var gold := s.gold
	sheet.select_option(0)
	eq(sheet.selected, 0, "selected")
	sheet.cancel_selection()
	eq(sheet.selected, -1, "cleared")
	eq(committed[0], -1, "cancel did not emit confirm")
	eq(str(r.node.id), node, "still on the node")
	ok(not ("lyra" in s.party_ids), "not recruited")
	eq(s.gold, gold, "no gold spent")
	sheet.select_option(0)
	sheet.confirm_selection()
	eq(committed[0], 0, "confirm emitted")
	ok("lyra" in s.party_ids, "confirm commits")
	sheet.free()


func test_gate_blurbs() -> void:
	var loaded := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/crimson_00_prologue"))
	var p: ContentPack = loaded.pack
	if p == null:
		fail("crimson pack: %s" % str(loaded.errors))
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("s_0063")
	var v := r.view()
	eq(v.choices.size(), 2, "two Drive options")
	ok(str(v.choices[0].text).contains("暗中死死记住"), "full A text")
	ok(str(v.choices[1].text).contains("滚刀肉刺头"), "full B text")
	ok(str(v.choices[0].blurb).contains("隐忍观察"), "A tag")
	ok(str(v.choices[0].blurb).contains("洞悉"), "A leads to insight")
	ok(str(v.choices[1].blurb).contains("市井反唇"), "B tag")
	ok(str(v.choices[1].blurb).contains("威吓"), "B leads to intimidation")
	r.start("s_inn")
	v = r.view()
	ok(v.needs_confirm, "rest gate is two options")
	var texts: Array = v.choices.map(func(c): return str(c.text))
	ok(texts.any(func(t): return str(t).contains("继续")), "continue")
	ok(v.choices.any(func(c): return str(c.blurb).contains("歇一歇")), "幕间 blurb")
