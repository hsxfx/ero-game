extends "res://tests/test_base.gd"
## Intimate-module aftermath on a real pack (packs/ch02_ashen_ford/module-notes.md): the outcome's numbers
## reach the log and journal, the witness speaks on the first hub visit after the module, the
## companions who heard speak on the next one, and neither repeats after that.


func _ch02() -> Array:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch02_ashen_ford"))
	if r.pack == null:
		fail("ch02 pack failed: %s" % str(r.errors))
		return []
	var s := GameState.new(r.pack)
	s.new_game()
	var d := Dice.new(7)
	return [s, d, SceneRunner.new(s, d)]


## Follows the line-routing "继续" steps of a node until a real choice list; returns the texts shown.
func _read(r: SceneRunner) -> Array:
	var texts: Array = [r.view().text]
	for _i in 30:
		var v := r.view()
		var enabled: Array = range(v.choices.size()).filter(func(k): return v.choices[k].enabled)
		if enabled.size() != 1 or v.choices[enabled[0]].text != "继续" or str(r.node.id).find("__hub") == -1:
			break
		r.choose(enabled[0])
		texts.append(r.view().text)
	return texts


func _hub_visit(r: SceneRunner) -> String:
	r.start("s02_ford__hub")
	return "\n".join(_read(r))


func test_ford_cover_aftermath() -> void:
	var ctx := _ch02()
	if ctx.is_empty():
		return
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var shown: Array = []
	r.lines_emitted.connect(func(lines): shown.append_array(lines))
	s.recruit("lyria")
	r.start("s02_ford__cover_close")
	eq(int(s.flags.standing_discretion), 1, "discreet success raises 口风")
	eq(int(s.flags.talk_ford_cover), 1, "aftertalk armed")
	ok(shown.has("口风 +1（现为 1）"), "standing shown in the outcome log: %s" % str(shown))
	ok(s.journal.has("口风 +1（现为 1）"), "standing written to the journal")
	ok(s.journal.any(func(j): return str(j).begins_with("渡口货堆后")), "module journal line written")

	var first := _hub_visit(r)
	ok(first.contains("你欠我一根发绳"), "witness (葳恩) reacts on the first hub visit")
	ok(not first.contains("盐包塌了一寸"), "companions wait for the next hub")
	eq(int(s.flags.talk_ford_cover), 2, "witness line moved aftertalk to 2")

	var second := _hub_visit(r)
	ok(second.contains("盐包塌了一寸"), "莉瑞娅 (in party) reacts on the next hub visit")
	ok(not second.contains("布洛姆"), "absent companions stay quiet")
	ok(not second.contains("你欠我一根发绳"), "witness line does not repeat")
	eq(int(s.flags.talk_ford_cover), 3, "closer moved aftertalk to 3")

	var third := _hub_visit(r)
	ok(not third.contains("盐包塌了一寸") and not third.contains("发绳"), "nothing repeats on later visits")


func test_skipping_the_module_changes_nothing() -> void:
	var ctx := _ch02()
	if ctx.is_empty():
		return
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var text := _hub_visit(r)
	ok(not text.contains("发绳") and not text.contains("盐包塌了一寸"), "no reactions without the module")
	eq(int(s.flags.get("standing_discretion", 0)), 0, "standing untouched")
	ok(r.view().choices.size() > 1, "hub choices still offered")
