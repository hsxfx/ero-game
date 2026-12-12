extends "res://tests/test_base.gd"
## Party screen: lists the party, switches modes, talks (post-join follow-up), and can ask
## an ordinary companion to leave. The starting retainer has no leave path.


func _pack_state(dir: String) -> GameState:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs").path_join(dir))
	if r.pack == null:
		fail("%s failed: %s" % [dir, str(r.errors)])
		return null
	var s := GameState.new(r.pack)
	s.new_game()
	return s


func _panel(s: GameState) -> PartyPanel:
	var p := PartyPanel.new()
	p.open(s)
	return p


func _texts(node: Node) -> Array:
	var out: Array = []
	if node is Label or node is Button:
		out.append(str(node.text))
	for c in node.get_children():
		out.append_array(_texts(c))
	return out


func test_lists_party_and_retainer_stays() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	s.recruit("lyria")
	var p := _panel(s)
	var texts := _texts(p)
	ok(texts.has(s.pc().name), "PC listed")
	ok(texts.has("葳恩"), "retainer listed")
	ok(texts.has("莉瑞娅"), "companion listed")
	ok(texts.any(func(t): return str(t).contains("不会离开")), "retainer note")
	ok(not texts.has("请离") or texts.count("请离") == 1, "only the ordinary companion can be asked to leave")
	ok(texts.count("交谈") == 2, "each companion can be talked to")
	p.free()


func test_mode_and_leave() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	s.recruit("lyria")
	var p := _panel(s)
	p._set_mode("lyria", "defend")
	eq(str(s.companion_modes.lyria), "defend", "mode switched")
	p._ask_leave("lyria")
	eq(p.pending_leave, "lyria", "asks first")
	p._confirm_leave("lyria")
	ok(not "lyria" in s.party_ids, "ordinary companion left")
	ok(not s.dismiss("wren"), "retainer dismiss refused")
	ok("wren" in s.party_ids, "retainer still here")
	p.free()


func test_talk_is_post_join_followup() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	var before := s.journal.size()
	var p := _panel(s)
	p._talk("wren")
	ok(p._msg.text.begins_with("葳恩：「"), "spoken line: " + p._msg.text)
	ok(p._msg.text.length() > 8, "follow-up has words")
	eq(s.journal.size(), before + 1, "journal records the talk")
	ok(str(s.journal[-1]).contains("葳恩"), "journal names her")
	p.free()
