extends "res://tests/test_base.gd"
## Dialogue history (GameState.dialogue_log, filled by SceneRunner) and the storybook view
## (Journal.storybook / archive_page): done deeds, open threads as hints, missed threads, and the
## pages of chapters carried into the next one.


func _pack_state(dir: String) -> Array:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs").path_join(dir))
	if r.pack == null:
		fail("%s failed: %s" % [dir, str(r.errors)])
		return []
	var s := GameState.new(r.pack)
	s.new_game()
	var d := Dice.new(3)
	return [s, d, SceneRunner.new(s, d)]


func _kinds(log: Array) -> Array:
	return log.map(func(e): return str(e.kind))


func test_log_records_lines_choices_and_outcomes() -> void:
	var ctx := new_state(2)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("faelwen_hello")
	ok(not s.dialogue_log.is_empty(), "first line logged")
	eq(s.dialogue_log[0].kind, "line", "line kind")
	eq(s.dialogue_log[0].who, str(r.view().speaker_name), "speaker name logged")
	ok(str(s.dialogue_log[0].text).contains(s.pc().name) and not str(s.dialogue_log[0].text).contains("{pc}"), "line is formatted")
	r.choose(0)
	var kinds := _kinds(s.dialogue_log)
	ok(kinds.has("choice"), "player choice logged: %s" % str(kinds))
	ok(kinds.has("result"), "roll and outcome logged: %s" % str(kinds))
	var choice: Dictionary = s.dialogue_log.filter(func(e): return e.kind == "choice")[0]
	eq(choice.text, "“也许两样都有一点。”（微笑）", "choice text without the roll tag")


func test_log_skips_lone_continue_and_repeats() -> void:
	var ctx := new_state(2)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("intro")
	var n := s.dialogue_log.size()
	eq(n, 1, "intro line logged once")
	s.add_log("line", s.dialogue_log[-1].text, s.dialogue_log[-1].who)
	eq(s.dialogue_log.size(), n, "same entry twice is dropped")
	r.start("lyra_joined")
	eq(s.dialogue_log.size(), 2, "next scene line logged")
	r.choose(0)
	var choices: Array = s.dialogue_log.filter(func(e): return e.kind == "choice")
	eq(choices.size(), 0, "the only choice 继续 is not logged")
	s.add_log("result", "   ")
	ok(s.dialogue_log.filter(func(e): return e.kind == "result").is_empty(), "blank text ignored")


func test_log_is_capped_and_saved() -> void:
	var ctx := new_state(2)
	var s: GameState = ctx[0]
	for i in GameState.MAX_LOG + 25:
		s.add_log("line", "第%d句" % i)
	eq(s.dialogue_log.size(), GameState.MAX_LOG, "log capped")
	eq(s.dialogue_log[-1].text, "第%d句" % (GameState.MAX_LOG + 24), "newest kept")
	s.story_archive.append({"chapter": "ch00", "title": "序章", "ending": "", "done": ["走过。"], "missed": 1, "scenes_seen": 1, "scenes_total": 2})
	var t := GameState.new(s.pack)
	t.load_save(s.to_save())
	eq(t.dialogue_log, s.dialogue_log, "log round trips")
	eq(t.story_archive, s.story_archive, "archive round trips")
	var old := GameState.new(s.pack)
	var save := s.to_save()
	save.erase("dialogue_log")
	save.erase("story_archive")
	old.load_save(save)
	ok(old.dialogue_log.is_empty() and old.story_archive.is_empty(), "saves from before the log load empty")


func test_storybook_tracks_chapter_threads() -> void:
	var ctx := _pack_state("ch01_elven_border_tavern")
	if ctx.is_empty():
		return
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var sb := Journal.storybook(s)
	ok(sb.done.is_empty(), "nothing done before the first scene")
	ok(not sb.open.is_empty(), "the gate thread shows at the start")
	ok(int(sb.hidden) > 0, "later threads are only counted")
	eq(sb.coverage.nodes_seen, 0, "nothing read yet")
	r.start(str(s.pack.chapter(s.chapter_id).get("entry_node", "")))
	var guard := 0
	while r.active and guard < 12:
		guard += 1
		r.choose(r.view().choices.size() - 1)
	sb = Journal.storybook(s)
	var done_texts: Array = sb.done.map(func(d): return str(d.text))
	ok(done_texts.any(func(t): return str(t).contains("边门")), "gate thread done after arriving: %s" % str(done_texts))
	ok(sb.open.any(func(t): return str(t.hint).contains("结界灯")), "lantern hint opens once in the tavern")
	ok(int(sb.coverage.nodes_seen) > 0 and int(sb.coverage.scenes_seen) >= 2, "coverage counts read scenes")
	# Hints invite; they never say how a thread turns out.
	for t in sb.open:
		for word in ["好感", "结局", "加入队伍", "背叛", "死"]:
			ok(not str(t.hint).contains(word), "hint without outcome words: %s" % t.hint)
	s.flags["chapter1_ending"] = "hero_lantern_restored"
	sb = Journal.storybook(s)
	ok(sb.ended, "chapter ended")
	ok(sb.open.is_empty(), "no open threads after the ending")
	ok(not sb.missed.is_empty(), "unreached threads are missed after the ending")


func test_storybook_falls_back_to_quests() -> void:
	var s: GameState = new_state(1)[0]
	var sb := Journal.storybook(s)
	ok(sb.done is Array and sb.open is Array and sb.missed is Array, "storybook shape without authored threads")
	var page := Journal.archive_page(s)
	ok(page.has("title") and page.has("done") and page.has("missed"), "archive page shape")


func test_carry_archives_previous_chapter_page() -> void:
	var ctx := _pack_state("ch01_elven_border_tavern")
	if ctx.is_empty():
		return
	var prev: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start(str(prev.pack.chapter(prev.chapter_id).get("entry_node", "")))
	prev.flags["chapter1_ending"] = "hero_lantern_restored"
	var next := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch02_ashen_ford"))
	if next.pack == null:
		fail("ch02 failed: %s" % str(next.errors))
		return
	var now := GameState.new(next.pack)
	now.new_game()
	now.carry_from(prev)
	eq(now.story_archive.size(), 1, "one page archived")
	eq(now.story_archive[0].title, prev.pack.chapter(prev.chapter_id).title, "page names the finished chapter")
	eq(now.dialogue_log.size(), prev.dialogue_log.size(), "dialogue history carried")
	ok(not prev.dialogue_log.is_empty(), "history is not empty after playing")
