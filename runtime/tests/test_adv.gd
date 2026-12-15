extends "res://tests/test_base.gd"
## ADV flow, rest gates, and the 幕间 hook. Hub packs stay on the destination list.

const PACKS := "res://../packs"


func _crimson() -> ContentPack:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join("crimson_00_prologue"))
	if r.pack == null:
		fail("crimson pack failed: %s" % str(r.errors))
	return r.pack


func _ch01() -> ContentPack:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join("ch01_elven_border_tavern"))
	if r.pack == null:
		fail("ch01 failed: %s" % str(r.errors))
	return r.pack


func test_flow_flag_keeps_hub_on_silverbough() -> void:
	var ch01 := _ch01()
	if ch01 == null:
		return
	eq(ch01.flow(), "hub", "银枝 stays hub")
	ok(not ch01.is_adv(), "银枝 is not ADV")
	eq(str(ch01.manifest.get("campaign", {}).get("role", "")), "demo", "银枝 is the demo campaign")


func test_crimson_is_adv_main_campaign() -> void:
	var p := _crimson()
	if p == null:
		return
	eq(p.flow(), "adv", "暗红王座 is ADV")
	ok(p.is_adv(), "is_adv")
	eq(str(p.manifest.get("campaign", {}).get("id", "")), "crimson_throne", "campaign id")
	eq(str(p.manifest.get("campaign", {}).get("role", "")), "main", "new game default")


func test_campaigns_list_main_then_demo() -> void:
	var dir := ProjectSettings.globalize_path(PACKS).path_join("crimson_00_prologue")
	var camps := PackLoader.list_campaigns(dir)
	ok(camps.size() >= 2, "both campaigns listed")
	eq(str(camps[0].role), "main", "main sorts first")
	var ids: Array = camps.map(func(c): return str(c.id))
	ok("crimson_throne" in ids, "暗红王座")
	ok("silverbough" in ids, "银枝")


func test_adv_walks_linear_script_not_hub() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	var last := {"reason": ""}
	r.ended.connect(func(reason): last.reason = reason)
	r.start(str(p.chapter(s.chapter_id).get("entry_node", "")))
	var steps := 0
	while r.active and steps < 20:
		steps += 1
		var v := r.view()
		var pick := -1
		for i in v.choices.size():
			if v.choices[i].enabled and v.choices[i].kind != "intermission":
				pick = i
				break
		ok(pick >= 0, "ADV always has a script choice at %s" % r.node.get("id", "?"))
		if pick < 0:
			return
		r.choose(pick)
	eq(last.reason, "chapter_end", "linear script reaches wrap")
	ok(s.flags.get("crimson_00_ending", "") != "", "ending flag set")
	ok(p.chapter(s.chapter_id).get("map", {}).get("hotspots", []).is_empty(), "no hub hotspots")


func test_rest_gate_opens_intermission_hook() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	var seen: Array = []
	r.intermission_requested.connect(func(nid): seen.append(nid))
	r.start("s_inn")
	var v := r.view()
	var texts: Array = v.choices.map(func(c): return str(c.text))
	ok("继续" in texts, "continue remains")
	ok(texts.any(func(t): return str(t).contains("进入幕间")), "rest gate injects 进入幕间")
	var gate := -1
	for i in v.choices.size():
		if v.choices[i].kind == "intermission":
			gate = i
			break
	eq(gate >= 0, true, "intermission kind")
	var res := r.choose(gate)
	ok(bool(res.get("intermission", false)), "choose returns intermission")
	eq(seen, ["s_ledger"], "resume is the next ADV line")
	eq(str(r.node.get("id", "")), "s_inn", "runner waits on the gate")
	ok(Intermission.is_open(s), "P1 幕间 open flag")
	r.leave_intermission()
	eq(str(r.node.get("id", "")), "s_ledger", "leave 幕间 continues the script")
	ok(not Intermission.is_open(s), "closed")


func test_skipping_intermission_does_not_set_plot_flags() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var before := JSON.stringify(s.flags)
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("s_inn")
	# inn_rested is a node effect, already applied on enter; skipping 幕间 must not add more flags.
	var after_enter := JSON.stringify(s.flags)
	ok(after_enter != before, "gate node may set its own flags")
	var pick := 0
	for i in r.view().choices.size():
		if r.view().choices[i].kind != "intermission":
			pick = i
			break
	r.choose(pick)
	eq(str(r.node.get("id", "")), "s_ledger", "继续 skips 幕间")
	ok(not s.flags.has("_intermission"), "no 幕间 plot flag")


func test_adv_empty_next_is_rejected() -> void:
	var m := {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true, "flow": "adv",
		"entry": {"chapter": "c"}}
	var docs := [{
		"characters": [{"id": "p", "kind": "pc", "name": "P", "age": 20, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8}],
		"chapters": [{"id": "c", "title": "C", "entry_node": "a", "wrap_node": "b"}],
		"nodes": [
			{"id": "a", "type": "dialogue", "text": "x"},
			{"id": "b", "type": "end", "text": "y",
				"wrap": {"recap": "本章收束。", "closed": [{"id": "q", "status": "resolved", "summary": "正事了结。"}],
					"continuing": [{"id": "road", "summary": "下一程还在前头。"}], "handoff": "接下章。"}}],
	}]
	var r := PackLoader.from_documents(m, docs)
	ok(r.pack == null, "ADV dead end rejected")
	ok(" ".join(r.errors).contains("cannot return to a hub"), "hub-return error: %s" % str(r.errors))


func test_adv_storybook_uses_seen_beats_not_hub() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("s_start")
	r.choose(0)
	var sb := Journal.storybook(s)
	ok(sb.done.any(func(it): return it.kind == "beat"), "seen ADV lines become 正剧 beats")
	ok(not sb.clues.any(func(it): return it.kind == "place"), "ADV has no hub-place clues")
	var vera := {}
	for person in sb.people:
		if person.id == "vera":
			vera = person
			break
	ok(not vera.is_empty(), "薇拉 is known")
	eq(str(vera.stage), "party", "starting companion is at party stage")
	ok(str(vera.stage_name) != "", "stage has a zh label")
	ok(str(vera.pov).contains("你"), "POV is second person")


func test_string_ending_flag_check() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	ok(not Effects.check(s, {"kind": "flag", "flag": "crimson_00_ending", "value": "framework"}), "unset string flag")
	s.flags["crimson_00_ending"] = "framework"
	ok(Effects.check(s, {"kind": "flag", "flag": "crimson_00_ending", "value": "framework"}), "string ending matches")


func test_unknown_flow_rejected() -> void:
	var m := {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true, "flow": "walk",
		"entry": {"chapter": "c"}}
	var docs := [{
		"characters": [{"id": "p", "kind": "pc", "name": "P", "age": 20, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8}],
		"chapters": [{"id": "c", "title": "C", "entry_node": "n", "wrap_node": "n"}],
		"nodes": [{"id": "n", "type": "end", "text": "x",
			"wrap": {"recap": "本章收束。", "closed": [{"id": "q", "status": "resolved", "summary": "正事了结。"}],
				"continuing": [{"id": "road", "summary": "下一程还在前头。"}], "handoff": "接下章。"}}],
	}]
	var r := PackLoader.from_documents(m, docs)
	ok(r.pack == null, "bad flow rejected")
	ok(" ".join(r.errors).contains("flow"), "flow error")
