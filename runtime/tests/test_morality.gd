extends "res://tests/test_base.gd"


func _pick(runner: SceneRunner, contains: String) -> int:
	var v := runner.view()
	for i in v.choices.size():
		if str(v.choices[i].text).contains(contains):
			return i
	fail("no choice containing '%s' in %s" % [contains, str(v.choices.map(func(c): return c.text))])
	return -1


func test_alignment_names_and_tiers() -> void:
	eq(Morality.alignment_name(0, 0), "绝对中立", "neutral")
	eq(Morality.alignment_name(30, 30), "守序善良", "LG")
	eq(Morality.alignment_name(-60, -40), "混乱邪恶", "CE")
	eq(Morality.alignment_name(-30, 0), "中立邪恶", "NE")
	eq(Morality.rep_tier(-70), "仇视", "hated")
	eq(Morality.rep_tier(0), "中立", "neutral rep")
	eq(Morality.rep_tier(65), "崇敬", "revered")
	eq(Morality.rep_bonus(45), 2, "rep bonus")
	eq(Morality.rep_bonus(-100), -3, "rep cap")
	eq(Morality.values_bonus({"good_evil": -60}, {"good_evil": 1}), -1, "good npc dislikes evil pc")
	eq(Morality.values_bonus({"good_evil": -100, "law_chaos": -100}, {"good_evil": -1, "law_chaos": -1}), 2, "evil npc loves CE pc (capped)")


func test_initial_reputation_from_pack() -> void:
	var s: GameState = new_state()[0]
	eq(s.reputation.get("thornback", 0), -10, "initial faction rep")
	eq(s.alignment_name(), "绝对中立", "start neutral")


func test_mutually_exclusive_branch() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("brawl_start")
	eq(r.view().choices.size(), 3, "three paths open")
	r.choose(_pick(r, "（恶徒）"))
	eq(s.exclusive.storeroom, "join", "path recorded")
	eq(r.node.id, "vessa_deal", "villain branch")
	r.start("brawl_start")
	var v := r.view()
	eq(v.choices.size(), 1, "other paths closed")
	ok(str(v.choices[0].text).contains("（恶徒）"), "only chosen path remains")
	ok(Effects.check(s, {"kind": "exclusive_is", "group": "storeroom", "choice": "join"}), "exclusive_is")
	ok(not Effects.check(s, {"kind": "exclusive_open", "group": "storeroom"}), "exclusive closed")


func test_villain_path_consequences() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	s.recruit("mirelle")
	s.relationships["lyra"] = 3
	r.start("brawl_start")
	r.choose(_pick(r, "（恶徒）"))
	r.choose(_pick(r, "拿上你那份"))
	eq(s.alignment.good_evil, -25, "evil shift")
	eq(s.alignment_name(), "中立邪恶", "alignment label")
	eq(s.reputation.lantern_leaf, -30, "tavern hates you")
	eq(s.reputation.thornback, 15, "bandits like you")
	eq(s.gold, 39, "loot (evil fighter: +20% from 掠夺凶威)")
	eq(s.relationships.lyra, -3, "lyra disapproves (conditional effect)")
	ok(not ("mirelle" in s.party_ids), "lawful warden leaves")
	ok(s.flags.get("robbed_tavern", false), "flag")
	ok(s.used_rules.has("house_reputation"), "rule marked")


func test_reputation_and_values_affect_social_checks() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	s.reputation["lantern_leaf"] = -30
	s.alignment.good_evil = -60
	s.flags["robbed_tavern"] = true
	r.start("faelwen_cold")
	d.forced_d20 = [10]
	var res := r.choose(_pick(r, "撒谎"))
	var labels: Array = res.check.parts.map(func(p): return p.label)
	ok(labels.has("声望（%s）" % s.pack.faction("lantern_leaf").get("name", "")), "rep part present: %s" % str(labels))
	ok(labels.has("%s对你的看法" % s.pack.character("faelwen").get("name", "")), "values part present")
	# CHA 14 (+2) + charm 0 + rep -1 + values -1 ; deception not proficient; story floor +10
	eq(res.check.bonus, RulesChecks.STORY_FLOOR, "net social bonus plus story floor")
	ok(labels.has(RulesChecks.STORY_FLOOR_LABEL), "story floor in parts")


func test_evil_intimate_scene_social_and_numeric() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	r.start("brawl_start")
	r.choose(_pick(r, "（恶徒）"))
	r.choose(_pick(r, "没人的地方"))
	eq(r.node.id, "vessa_tryst", "tryst node")
	s.alignment.good_evil = -60
	eq(r.view().type, "intimate", "intimate")
	var charm := s.pc().charm
	d.forced_d20 = [17]
	var res := r.choose(_pick(r, "夺过主导"))
	ok(res.check.success, "dominate success")
	var labels: Array = res.check.parts.map(func(p): return p.label)
	ok(labels.has("%s对你的看法" % s.pack.character("vessa").get("name", "")), "evil NPC likes evil PC: %s" % str(labels))
	eq(s.pc().charm, charm + 4, "charm")
	eq(s.pc().stamina, 7, "stamina")
	eq(s.reputation.thornback, -10 + 15, "bandit rep up")
	eq(s.reputation.lantern_leaf, -20 - 10, "seen leaving: tavern rep down (afterglow)")
	ok(s.pc().modifiers.any(func(m): return m.id == "accomplice_swagger"), "modifier")
	eq(s.alignment.good_evil, -65, "evil drift from afterglow")


func test_heroic_path_and_redemption() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("brawl_start")
	r.choose(_pick(r, "（英雄）"))
	eq(s.alignment.good_evil, 10, "good shift")
	eq(s.reputation.lantern_leaf, 5, "tavern likes you")
	eq(r.node.id, "brawl", "fight")
	var ctx2 := new_state(1)
	var s2: GameState = ctx2[0]
	var r2: SceneRunner = ctx2[2]
	r2.start("brawl_start")
	r2.choose(_pick(r2, "（恶徒）"))
	r2.choose(_pick(r2, "（回头）"))
	eq(s2.alignment.good_evil, 5, "redeemed back above zero")
	ok(s2.pc().has_mode(["attack"], "adv"), "ambush advantage")
	eq(r2.node.id, "brawl", "fight after betrayal")


func test_morality_round_trips_in_save() -> void:
	var s: GameState = new_state()[0]
	s.change_alignment("good_evil", -40)
	s.change_reputation("thornback", 30)
	s.exclusive["storeroom"] = "join"
	var s2 := GameState.new(s.pack)
	s2.load_save(JSON.parse_string(JSON.stringify(s.to_save())))
	eq(s2.alignment.good_evil, -40, "alignment saved")
	eq(s2.reputation.thornback, 20, "rep saved")
	eq(s2.exclusive.storeroom, "join", "exclusive saved")


func test_validator_morality_refs() -> void:
	var p := load_placeholder()
	ok(p.factions.has("thornback"), "factions loaded")
	var m := {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true, "entry": {"chapter": "c"}}
	var docs := [{
		"characters": [{"id": "p", "kind": "pc", "age": 20, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8}],
		"chapters": [{"id": "c", "entry_node": "n"}],
		"nodes": [{"id": "n", "type": "dialogue", "choices": [
			{"text": "x", "exclusive": "g", "effects": [{"kind": "reputation", "faction": "nobody", "delta": 1}, {"kind": "alignment", "axis": "sideways", "delta": 1}]}]}],
	}]
	var r := PackLoader.from_documents(m, docs)
	var joined := " ".join(r.errors)
	ok(joined.contains("exclusive choices need an id"), "exclusive id required")
	ok(joined.contains("unknown faction nobody"), "faction checked")
	ok(joined.contains("unknown alignment axis sideways"), "axis checked")
