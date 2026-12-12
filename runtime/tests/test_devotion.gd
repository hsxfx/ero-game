extends "res://tests/test_base.gd"
## The starting retainer (devotion_floor) swings with every choice but never falls below deep
## love and never leaves; other companions keep ordinary affinity.


func _pack_state(dir: String) -> GameState:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs").path_join(dir))
	if r.pack == null:
		fail("%s failed: %s" % [dir, str(r.errors)])
		return null
	var s := GameState.new(r.pack)
	s.new_game()
	return s


func test_retainer_starts_at_floor() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	ok(s.is_devoted("wren"), "wren is the devoted retainer")
	ok(not s.is_devoted("lyria"), "lyria is an ordinary companion")
	ok("wren" in s.party_ids, "wren starts in the party")
	eq(int(s.relationships.get("wren", 0)), s.devotion_floor("wren"), "starts at the floor")
	eq(Journal.tier_of(s, "wren"), "深爱", "tier")


func test_dips_stop_at_floor_and_set_mood() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	var floor_v := s.devotion_floor("wren")
	var d := Dice.new(1)
	Effects.apply(s, {"kind": "relationship", "npc": "wren", "delta": 6}, d)
	eq(int(s.relationships.wren), floor_v + 6, "raises above the floor")
	var line := Effects.apply(s, {"kind": "relationship", "npc": "wren", "delta": -4}, d)
	eq(int(s.relationships.wren), floor_v + 2, "dips above the floor are real")
	ok(not line.contains("不会再低"), "no floor note above the floor")
	line = Effects.apply(s, {"kind": "relationship", "npc": "wren", "delta": -10}, d)
	eq(int(s.relationships.wren), floor_v, "never below the floor")
	ok(line.contains("深爱"), "log explains the floor: " + line)
	ok(Journal.mood(s, "wren").contains("跟着你"), "angry but still follows: " + Journal.mood(s, "wren"))
	Effects.apply(s, {"kind": "relationship", "npc": "wren", "delta": 2}, d)
	eq(Journal.mood(s, "wren"), "心情不错", "mood follows the last change")


func test_ordinary_companion_can_sour() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	s.recruit("lyria")
	Effects.apply(s, {"kind": "relationship", "npc": "lyria", "delta": -12}, Dice.new(1))
	eq(int(s.relationships.lyria), -12, "no floor for others")
	eq(Journal.tier_of(s, "lyria"), "疏远", "ordinary tier")
	eq(Journal.mood(s, "lyria"), "怒气未消", "ordinary mood")
	Effects.apply(s, {"kind": "dismiss", "companion": "lyria"}, Dice.new(1))
	ok(not "lyria" in s.party_ids, "others can leave")


func test_retainer_never_leaves() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	ok(not s.dismiss("wren"), "dismiss refused")
	var line := Effects.apply(s, {"kind": "dismiss", "companion": "wren"}, Dice.new(1))
	ok("wren" in s.party_ids, "still in the party")
	ok(line.contains("没有走"), "log says she stays: " + line)


func test_old_save_without_retainer_restores_her() -> void:
	var s := _pack_state("ch01_elven_border_tavern")
	if s == null:
		return
	var save := s.to_save()
	save.party_ids = [s.pc_id()]
	save.relationships = {"wren": -30}
	save.erase("moods")
	s.load_save(save)
	ok("wren" in s.party_ids, "restored to the party")
	eq(int(s.relationships.wren), s.devotion_floor("wren"), "lifted to the floor")
	var round_trip := GameState.new(s.pack)
	s.moods["wren"] = -3
	round_trip.load_save(s.to_save())
	eq(int(round_trip.moods.get("wren", 0)), -3, "mood survives save/load")


func test_no_chapter_lets_the_retainer_leave() -> void:
	for dir in ["ch02_ashen_ford", "ch03_saltmist_harbor", "ch04_sunken_bell", "ch05_falcon_city", "ch06_silverbough"]:
		var s := _pack_state(dir)
		if s == null:
			return
		ok(s.is_devoted("wren"), "%s: wren carries her floor" % dir)
		for nid in s.pack.nodes:
			var txt := JSON.stringify(s.pack.nodes[nid])
			ok(not txt.contains("\"kind\":\"dismiss\",\"companion\":\"wren\""), "%s: %s dismisses wren" % [dir, nid])
