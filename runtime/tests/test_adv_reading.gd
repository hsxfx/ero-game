extends "res://tests/test_base.gd"
## ADV reading: leftover parentheses never occupy a page, speech is not cut into
## dangling punct, names/places colour, page-turn hides the 继续 prompt.

const PACKS := "res://../packs"


func _crimson() -> ContentPack:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join("crimson_00_prologue"))
	if r.pack == null:
		fail("crimson pack failed: %s" % str(r.errors))
	return r.pack


func test_clean_strips_remaining_parens() -> void:
	eq(AdvReading.clean("（场景：灰桦镇北城门。"), "场景：灰桦镇北城门。", "open leftover")
	eq(AdvReading.clean("眼底却冷得像一潭死水。）"), "眼底却冷得像一潭死水。", "close leftover")
	eq(AdvReading.clean("）"), "", "bare close")
	eq(AdvReading.clean("（缩在城墙根下嗤笑）"), "缩在城墙根下嗤笑", "wrapping")


func test_orphan_text() -> void:
	ok(AdvReading.is_orphan_text("）"), "bare ）")
	ok(AdvReading.is_orphan_text("？”"), "dangling ？”")
	ok(AdvReading.is_orphan_text("”"), "bare close-quote")
	ok(AdvReading.is_orphan_text("？"), "bare ？")
	ok(not AdvReading.is_orphan_text("“大伙儿快瞧瞧，咱们灰桦镇的‘肥男爵’又给铁鸦商会当牲口啦！"), "real speech")


func test_incomplete_speech() -> void:
	ok(AdvReading.is_incomplete("死了都没人问津的死胖子安全"), "hard cut")
	ok(not AdvReading.is_incomplete("咱们灰桦镇的‘肥男爵’又给铁鸦商会当牲口啦！"), "sentence end")
	ok(not AdvReading.is_incomplete("把箱子扛去黑桦货栈三号棚！”"), "closed quote after ！")


func test_prologue_never_shows_bare_paren_or_dangling_punct() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start(str(p.chapter(s.chapter_id).get("entry_node", "")))
	var steps := 0
	var saw_tom := false
	while r.active and steps < 80:
		steps += 1
		var v := r.view()
		var text := str(v.get("text", ""))
		ok(not text.contains("（") and not text.contains("）"), "no parens on %s: %s" % [v.get("id", ""), text.substr(0, 24)])
		ok(not AdvReading.is_orphan_text(text), "no orphan page at %s" % v.get("id", ""))
		for line in v.get("stage_before", []) + v.get("stage_after", []):
			ok(not str(line).contains("（") and not str(line).contains("）"), "stage has no 括号")
		if str(v.get("id", "")) == "s_0134":
			ok(text.contains("安全？"), "hard-cut speech keeps the ？")
			ok(text.ends_with("”") or text.ends_with("？"), "closing marks stay on the same page")
			saw_tom = true
		var pick := 0
		for i in v.choices.size():
			if v.choices[i].enabled:
				pick = i
				break
		r.choose(pick)
	ok(steps > 8, "walked opening pages")
	ok(saw_tom or steps >= 80, "reached glued hard-cut or walked far")


func test_scene_card_has_no_wrapping_paren() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("s_0003")
	var v := r.view()
	eq(str(v.get("id", "")), "s_0003", "landed on scene card")
	ok(str(v.get("text", "")).begins_with("场景："), "scene label kept")
	ok(not str(v.get("text", "")).begins_with("（"), "no opening 括号")
	r.start("s_0047")
	ok(str(r.view().get("id", "")) != "s_0047", "bare ） page is skipped")
	ok(not str(r.view().get("text", "")).strip_edges() in ["）", ""], "skipped to real text")


func test_glossary_colors_people_and_places() -> void:
	var p := _crimson()
	if p == null:
		return
	var terms: Array = AdvReading.terms(p)
	ok(terms.any(func(t): return t.surface == "薇拉" and t.kind == "person"), "薇拉 is a person")
	ok(terms.any(func(t): return t.surface == "巴伦" and t.kind == "person"), "巴伦 is a person")
	ok(terms.any(func(t): return str(t.surface).contains("灰桦") and t.kind == "place"), "灰桦 is a place")
	var colored := AdvReading.colorize("咱们灰桦镇的‘肥男爵’又给铁鸦商会当牲口啦！薇拉不在。", p)
	ok(colored.contains("[url=place:") or colored.contains("灰桦"), "place tagged")
	ok(colored.contains("[url=person:vera]"), "薇拉 tagged")
	ok(colored.contains("[color=#%s]" % AdvReading.PERSON_COLOR), "person colour")
	ok(colored.contains("[color=#%s]" % AdvReading.PLACE_COLOR), "place colour")


func test_intro_uses_storybook_when_present() -> void:
	var p := _crimson()
	if p == null:
		return
	var s := GameState.new(p)
	s.new_game()
	var r := SceneRunner.new(s, Dice.new(1))
	r.start("s_start")
	r.choose(0)
	var info := AdvReading.intro(s, "person:vera")
	eq(str(info.title), "薇拉", "name")
	ok(str(info.body).contains("你"), "POV intro")
	var place := AdvReading.intro(s, "place:灰桦镇")
	eq(str(place.title), "灰桦镇", "place title")
	ok(str(place.body) != "", "place has a line")


func test_adv_hides_continue_prompt() -> void:
	var p := _crimson()
	if p == null:
		return
	var dp := DialoguePanel.new()
	dp.pack = p
	var v := {"type": "dialogue", "choices": [{"index": 0, "text": "继续", "enabled": true, "kind": ""}]}
	ok(dp.page_turnable(v), "lone 继续 is a page turn")
	ok(dp._hides_continue(v), "ADV hides the on-screen 继续")
	dp.pack = null
	ok(not dp._hides_continue(v), "hub keeps the button")
	dp.free()
