extends "res://tests/test_base.gd"


func _pack_state(dir: String) -> GameState:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs").path_join(dir))
	if r.pack == null:
		fail("%s failed: %s" % [dir, str(r.errors)])
		return null
	var s := GameState.new(r.pack)
	s.new_game()
	return s


func _quest(s: GameState, id: String) -> Dictionary:
	for q in Journal.quests(s):
		if q.id == id:
			return q
	return {}


func _bond(s: GameState, cid: String) -> Dictionary:
	for b in Journal.bonds(s):
		if b.id == cid:
			return b
	return {}


func _titles(lines: Array) -> Array:
	return lines.map(func(l): return l.title)


func test_quest_status_follows_flags() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	ok(_quest(s, "q_keeper").is_empty(), "hero quest hidden before the path is picked")
	ok(_quest(s, "q_dawn_oath").is_empty(), "aldina quest hidden before meeting her")
	s.flags["path"] = "hero"
	s.flags["met_aldina"] = true
	eq(_quest(s, "q_keeper").status, "active", "hero quest open")
	s.flags["aldina_met_dawn"] = true
	var oath := _quest(s, "q_dawn_oath")
	eq(oath.status, "active", "oath still open")
	eq(oath.steps.map(func(x): return x.done), [true, false], "first step done")
	s.flags["aldina_sworn"] = true
	eq(_quest(s, "q_dawn_oath").status, "done", "oath done")
	s.flags["aldina_left"] = true
	eq(_quest(s, "q_dawn_oath").status, "failed", "failed wins over done")
	s.flags["chapter1_ending"] = "hero_pyrrhic"
	eq(_quest(s, "q_keeper").status, "failed", "pyrrhic ending fails the keeper quest")
	var qs := Journal.quests(s)
	eq(qs[0].status, "active", "active quests sort first")
	eq(qs[-1].status, "failed", "failed quests sort last")


func test_bond_lines_in_voice() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	var wren := _bond(s, "wren")
	eq(_titles(wren.lines), ["侍从约"], "wren's base bond line")
	ok(wren.in_party and wren.companion, "wren travels with the party")
	ok(_bond(s, "aldina").get("lines", []).is_empty(), "no aldina lines before meeting")
	s.flags["met_aldina"] = true
	eq(_titles(_bond(s, "aldina").lines), ["初见"], "first meeting")
	s.flags["aldina_sworn"] = true
	s.flags["aldina_lover"] = true
	s.flags["wren_lover"] = true
	s.relationships["aldina"] = 12
	var ald := _bond(s, "aldina")
	eq(_titles(ald.lines), ["晨曦誓约", "守夜之后"], "oath and romance replace the first meeting")
	eq(ald.lines[1].kind_name, "情缘", "romance kind label")
	eq(ald.tier, "亲近", "affinity tier")
	eq(Journal.affinity_tier(0), "冷淡", "neutral")
	eq(Journal.affinity_tier(-30), "疏远", "estranged")
	eq(Journal.affinity_tier(45), "交心", "top tier")
	ok(_titles(_bond(s, "wren").lines).has("越过侍从约的那一夜"), "wren romance beat")


func test_factions_listed_with_tiers() -> void:
	var s := _pack_state("ch02_ashen_ford")
	if s == null:
		return
	var fs := Journal.factions(s)
	ok(not fs.is_empty(), "factions listed")
	for f in fs:
		eq(f.tier, Morality.rep_tier(f.value), "tier of " + str(f.id))


func test_deeds_recorded_and_saved() -> void:
	var s: GameState = new_state()[0]
	s.add_deed("", 3)
	s.add_deed("放走了他", 0)
	eq(s.deeds.size(), 0, "empty text or zero delta ignored")
	for i in GameState.MAX_DEEDS + 5:
		s.add_deed("第%d件事" % i, 1 if i % 2 == 0 else -1)
	eq(s.deeds.size(), GameState.MAX_DEEDS, "deeds capped")
	eq(s.deeds[-1].text, "第%d件事" % (GameState.MAX_DEEDS + 4), "newest kept")
	var m := Journal.moral(s)
	eq(m.deeds.size(), Journal.RECENT_DEEDS, "recent deeds window")
	eq(m.deeds[0].text, s.deeds[-1].text, "newest first")
	var t := GameState.new(s.pack)
	t.load_save(s.to_save())
	eq(t.deeds, s.deeds, "deeds survive a save round-trip")


func test_deed_text_strips_tags() -> void:
	eq(SceneRunner.deed_text("【善】把钱还给她"), "把钱还给她", "leading tag")
	eq(SceneRunner.deed_text("收下这笔钱 [恶徒]"), "收下这笔钱", "trailing tag")
	eq(SceneRunner.deed_text("[魅力 DC12] 说服他 【恶】"), "说服他", "both")
	eq(SceneRunner.deed_text("放了他"), "放了他", "untagged")


func test_choice_records_deed() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("brawl_start")
	var before := s.deeds.size()
	var v := r.view()
	for i in v.choices.size():
		if str(v.choices[i].text).contains("（恶徒）"):
			r.choose(i)
			break
	if int(s.alignment.get("good_evil", 0)) != 0:
		eq(s.deeds.size(), before + 1, "alignment shift recorded as a deed")
		ok(s.deeds[-1].delta < 0, "villain choice is an evil deed")


func test_meter_positions() -> void:
	eq(Journal.meter(-Morality.LIMIT), 0.0, "far evil")
	eq(Journal.meter(0), 0.5, "neutral")
	eq(Journal.meter(Morality.LIMIT * 3), 1.0, "clamped")


func test_endings_gallery_spans_chain() -> void:
	var s := _pack_state("ch04_sunken_bell")
	if s == null:
		return
	var rows := Journal.endings(s)
	eq(rows.map(func(r): return r.chapter), ["ch01", "ch02", "ch03", "ch04"], "chapters oldest first")
	for r in rows:
		ok(not r.entries.is_empty(), "authored endings for " + str(r.chapter))
	s.flags["chapter2_ending"] = "hero_stones_secured"
	s.flags["chapter4_ending"] = "something_unlisted"
	rows = Journal.endings(s)
	eq(rows[1].reached_title, "守住了货，放走了人", "carried ending titled")
	eq(rows[1].entries.filter(func(e): return e.reached).size(), 1, "one reached entry")
	eq(rows[3].reached_title, "已达成的结局", "unlisted ending falls back")


func test_fallback_without_authored_journal() -> void:
	var s: GameState = new_state()[0]
	var qs := Journal.quests(s)
	eq(qs.size(), 1, "one derived quest")
	eq(qs[0].id, "_main", "derived main quest")
	eq(Journal.ending_flag({"id": "ch07"}), "chapter7_ending", "derived ending flag")
	eq(Journal.ending_flag({"id": "ch07", "ending_flag": "x"}), "x", "explicit ending flag")


func test_validator_rejects_bad_journal() -> void:
	var p := load_placeholder()
	var ch: Dictionary = p.chapters.values()[0].duplicate(true)
	ch["journal"] = {
		"quests": [{"id": "q", "title": "任务", "done_if": [{"kind": "seen", "node": "no_such_node"}]}, {"id": "q", "title": "重复"}],
		"bonds": {"nobody": [{"kind": "bond", "line": "……"}]},
		"endings": [{"title": "缺值"}],
	}
	var errors: Array[String] = []
	PackValidator._journal(ch.journal, "chapters[0].journal", _ids(p), errors)
	var all := "\n".join(errors)
	ok(all.contains("no_such_node"), "bad seen node: " + all)
	ok(all.contains("duplicate"), "duplicate quest id: " + all)
	ok(all.contains("nobody"), "unknown bond character: " + all)
	ok(all.contains("value"), "ending without value: " + all)


func _ids(p: ContentPack) -> Dictionary:
	return {"nodes": p.nodes, "characters": p.characters, "factions": p.factions, "_classes": {}, "_skills": {}}
