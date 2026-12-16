extends "res://tests/test_base.gd"
## Scene / ADV checks use a +10 story floor so teen DCs rarely fail.
## Combat attacks keep plain d20 vs AC.


func _fails_on(bonus: int, dc: int) -> int:
	var n := 0
	for nat in range(1, 21):
		if not RulesChecks.story_succeeds(nat, nat + bonus + RulesChecks.STORY_FLOOR, dc):
			n += 1
	return n


func test_story_fail_faces_are_rare() -> void:
	eq(_fails_on(5, 10), 1, "+5 vs DC10: only nat 1")
	eq(_fails_on(5, 12), 1, "+5 vs DC12: only nat 1")
	eq(_fails_on(5, 15), 1, "+5 vs DC15: only nat 1")
	eq(_fails_on(5, 20), 4, "+5 vs DC20: nat 1-4")
	eq(_fails_on(0, 15), 4, "untrained +0 vs DC15: nat 1-4")
	ok(_fails_on(5, 15) <= 2, "typical ADV check fails at most 10%")
	ok(_fails_on(2, 15) <= 4, "low bonus vs medium still not a coin flip")


func test_story_floor_turns_srd_miss_into_a_hit() -> void:
	var c := creature()
	var d := Dice.new(1)
	d.forced_d20 = [8]
	var srd := RulesChecks.ability_check(c, "", "persuasion", 15, d)
	eq(srd.bonus, 5, "CHA 16 +3 + prof 2")
	ok(not srd.success, "SRD 8+5 misses DC 15")
	ok(not srd.get("story", false), "combat/raw checks are not story")
	d.forced_d20 = [8]
	var story := RulesChecks.ability_check(c, "", "persuasion", 15, d, {"story": true})
	eq(story.bonus, 15, "story floor +10")
	ok(story.success, "8+15 meets DC 15")
	ok(story.parts.any(func(p): return p.label == RulesChecks.STORY_FLOOR_LABEL and int(p.value) == 10), "floor in breakdown")
	ok("house_story_checks" in story.rule_refs, "wiki ref")


func test_story_nat1_fails_nat20_succeeds() -> void:
	var c := creature()
	var d := Dice.new(1)
	d.forced_d20 = [1]
	var r := RulesChecks.ability_check(c, "", "persuasion", 10, d, {"story": true})
	ok(not r.success, "nat 1 fails even with the floor")
	d.forced_d20 = [20]
	r = RulesChecks.ability_check(c, "str", "", 30, d, {"story": true})
	ok(r.success, "nat 20 succeeds even vs DC 30")
	d.forced_d20 = [20]
	r = RulesChecks.ability_check(c, "str", "", 30, d)
	ok(not r.success, "SRD checks still do not auto-succeed on 20")


func test_story_save_and_passive_and_group() -> void:
	var c := creature()
	var d := Dice.new(1)
	d.forced_d20 = [8]
	var sv := RulesChecks.saving_throw(c, "str", 15, d, {"story": true})
	ok(sv.success, "story save 8+4+10 vs 15")
	ok("house_story_checks" in sv.rule_refs, "save wiki")
	d.forced_d20 = [8]
	ok(not RulesChecks.saving_throw(c, "str", 15, d).success, "combat save stays SRD")
	eq(RulesChecks.passive_score(c, "cha", "persuasion"), 15, "SRD passive 10+5")
	eq(RulesChecks.passive_score(c, "cha", "persuasion", true), 25, "story passive +10")
	d.forced_d20 = [2, 2]
	var g := RulesChecks.group_check([creature(), creature()], "cha", "persuasion", 15, d, {"story": true})
	ok(g.success, "story group: low dice still succeed")


func test_story_contest_favours_the_actor() -> void:
	var a := creature()
	var b := creature({"abilities": {"str": 14, "dex": 12, "con": 12, "int": 10, "wis": 16, "cha": 10},
		"proficiencies": {"skills": ["insight"], "saves": ["wis"]}})
	var d := Dice.new(1)
	d.forced_d20 = [9, 18]
	var cr := RulesChecks.contest(a, "cha", "persuasion", b, "wis", "insight", d, {"story": true})
	ok(cr.attacker_wins, "actor floor beats a high defender die")
	ok("house_story_checks" in cr.rule_refs, "contest wiki")
	d.forced_d20 = [1, 2]
	cr = RulesChecks.contest(a, "cha", "persuasion", b, "wis", "insight", d, {"story": true})
	ok(not cr.attacker_wins, "story nat 1 loses a contest")
	d.forced_d20 = [20, 20]
	cr = RulesChecks.contest(a, "cha", "persuasion", b, "wis", "insight", d, {"story": true})
	ok(cr.attacker_wins, "story nat 20 wins a contest")


func test_scene_runner_uses_story_floor_and_shows_it() -> void:
	var ctx := new_state(1)
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	var n := {"id": "t_check", "type": "dialogue", "text": "...", "choices": [
		{"text": "Try", "check": {"skill": "persuasion", "dc": 15},
			"on_success": {"next": "t_ok"}, "on_failure": {"next": "t_fail"}}]}
	r.state.pack.nodes["t_ok"] = {"id": "t_ok", "type": "dialogue", "text": "ok"}
	r.state.pack.nodes["t_fail"] = {"id": "t_fail", "type": "dialogue", "text": "fail"}
	r.state.pack.nodes["t_check"] = n
	r.start("t_check")
	var info: Dictionary = r.view().choices[0].check_info
	ok(info.parts.any(func(p): return p.label == RulesChecks.STORY_FLOOR_LABEL), "preview shows floor")
	d.forced_d20 = [8]
	var res := r.choose(0)
	eq(info.bonus, res.check.bonus, "preview bonus matches the roll")
	ok(res.check.success, "nat 8 vs DC 15 succeeds in the scene")
	ok(r.state.used_rules.has("house_story_checks"), "scene marks the house rule")
	eq(r.node.id, "t_ok", "success path")


func test_moral_die_still_rolls_beside_story_check() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	s.alignment.good_evil = 100
	s.pack.nodes["t_ok"] = {"id": "t_ok", "type": "dialogue", "text": "ok"}
	s.pack.nodes["t_fail"] = {"id": "t_fail", "type": "dialogue", "text": "fail"}
	s.pack.nodes["t_check"] = {"id": "t_check", "type": "dialogue", "text": "...", "choices": [
		{"text": "Try", "check": {"skill": "persuasion", "dc": 15, "moral": {"companions": false, "lean": 2}},
			"on_success": {"next": "t_ok", "moral_branches": {"heroic": {"text": "hero ok"}, "grey": {}, "evil": {}}},
			"on_failure": {"next": "t_fail"}}]}
	r.start("t_check")
	d.forced_d20 = [8]
	var res := r.choose(0)
	ok(res.check.success, "mid die still succeeds")
	ok(res.check.has("moral"), "moral die still rolled")
	eq(res.check.moral.branch, "heroic", "alignment still shifts the moral die")
	ok(res.lines.any(func(l): return str(l).begins_with("道德骰：")), "moral line logged")
	eq(r.node.id, "t_ok", "success path")
