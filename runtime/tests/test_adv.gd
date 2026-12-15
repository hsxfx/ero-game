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
	while r.active and steps < 2000:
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
	var resume := str(r.node.get("next", ""))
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
	eq(seen, [resume], "resume is the next ADV line")
	eq(str(r.node.get("id", "")), "s_inn", "runner waits on the gate")
	ok(Intermission.is_open(s), "P1 幕间 open flag")
	r.leave_intermission()
	eq(str(r.node.get("id", "")), resume, "leave 幕间 continues the script")
	ok(not Intermission.is_open(s), "closed")


func test_skipping_intermission_does_not_set_plot_flags() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("s_inn")
	var resume := str(r.node.get("next", ""))
	var pick := 0
	for i in r.view().choices.size():
		if r.view().choices[i].kind != "intermission":
			pick = i
			break
	r.choose(pick)
	eq(str(r.node.get("id", "")), resume, "继续 skips 幕间")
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
	ok(not Effects.check(s, {"kind": "flag", "flag": "crimson_00_ending", "value": "done"}), "unset string flag")
	s.flags["crimson_00_ending"] = "done"
	ok(Effects.check(s, {"kind": "flag", "flag": "crimson_00_ending", "value": "done"}), "string ending matches")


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


func test_crimson_keeps_drive_prose() -> void:
	var p := _crimson()
	if p == null:
		return
	var blob := JSON.stringify(p.nodes)
	ok(blob.contains("肥男爵"), "序章台词 still has 肥男爵")
	ok(blob.contains("薇拉"), "薇拉 is in the script")
	ok(not blob.contains("完整分幕台词尚未填入"), "framework stub is gone")


func test_crimson_chain_is_eighteen() -> void:
	var dir := ProjectSettings.globalize_path(PACKS)
	var id := "crimson_00_prologue"
	var seen: Array = [id]
	while true:
		var nxt: Array = PackLoader.next_packs(id, dir.path_join(id))
		if nxt.is_empty():
			break
		id = str(PackLoader.manifest_at(nxt[0]).get("id", ""))
		seen.append(id)
		if seen.size() > 20:
			break
	eq(seen.size(), 18, "18 Drive acts chained: %s" % str(seen))
	eq(str(seen[-1]), "crimson_06b", "chain ends at 终局下")


func test_crimson_01a_is_adv_not_main_root() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join("crimson_01a"))
	if r.pack == null:
		fail("01a failed: %s" % str(r.errors))
		return
	eq(r.pack.flow(), "adv", "第一幕上 is ADV")
	eq(str(r.pack.manifest.get("start", {}).get("carry", {}).get("from_pack", "")), "crimson_00_prologue", "carries 序章")
	ok(str(r.pack.manifest.get("campaign", {}).get("role", "")) != "main", "only 序章 is the campaign root")


func test_crimson_01c_has_lite_fight() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join("crimson_01c"))
	if r.pack == null:
		fail("01c failed: %s" % str(r.errors))
		return
	eq(r.pack.combat_profile(), Combat.PROFILE_LITE, "lite")
	ok(not r.pack.encounters.is_empty(), "伏击 encounter")
	var fight := false
	for nid in r.pack.nodes:
		if str(r.pack.nodes[nid].get("type", "")) == "combat":
			fight = true
			break
	ok(fight, "ADV combat node")


func test_crimson_06b_ending_hub() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join("crimson_06b"))
	if r.pack == null:
		fail("06b failed: %s" % str(r.errors))
		return
	eq(r.pack.flow(), "adv", "终局下 is ADV")
	var hub := {}
	for nid in r.pack.nodes:
		var n: Dictionary = r.pack.nodes[nid]
		if str(n.get("text", "")).begins_with("终局分叉"):
			hub = n
			break
	ok(not hub.is_empty(), "ending hub")
	eq(hub.get("choices", []).size(), 4, "B + three BEs")
	var blob := JSON.stringify(hub.get("choices", []))
	ok(blob.contains("无冕阴影"), "真结局 B")
	ok(blob.contains("棋盘清算"), "BE 1")
	ok(blob.contains("王座反噬"), "BE 2")
	ok(blob.contains("灰桦镇之鬼"), "BE 3")
