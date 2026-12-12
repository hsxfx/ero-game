extends "res://tests/test_base.gd"


func _pick(runner: SceneRunner, contains: String) -> int:
	var v := runner.view()
	for i in v.choices.size():
		if str(v.choices[i].text).contains(contains):
			return i
	fail("no choice containing '%s' in %s" % [contains, str(v.choices.map(func(c): return c.text))])
	return -1


func test_recruit_via_dialogue() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("lyra_intro")
	r.choose(_pick(r, "跟我一起"))
	ok("lyra" in s.party_ids, "lyra recruited")
	eq(s.relationships.get("lyra", 0), 3, "affinity")
	eq(s.companion_modes.lyra, "follow", "default mode")
	eq(r.node.id, "lyra_joined", "next node")


func test_resume_restored_node() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("lyra_intro")
	r.choose(_pick(r, "跟我一起"))
	var saved := JSON.stringify(s.to_save())
	var s2 := GameState.new(s.pack)
	s2.load_save(JSON.parse_string(saved))
	var r2 := SceneRunner.new(s2, ctx[1])
	var shown: Array = []
	r2.node_changed.connect(func(v): shown.append(v.id))
	ok(r2.resume(s2.node_id), "resumed")
	ok(r2.active, "scene active after resume")
	eq(shown, ["lyra_joined"], "restored node shown")
	eq(JSON.stringify(s2.to_save()), saved, "node effects not applied again")
	ok(not SceneRunner.new(s2, ctx[1]).resume("no_such_node"), "unknown node not resumed")


func test_check_choice_branches() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	r.start("faelwen_hello")
	d.forced_d20 = [19]
	var res := r.choose(_pick(r, "两样都有"))
	ok(res.check.success, "persuasion success")
	ok(s.flags.get("heard_rumor", false), "flag set")
	eq(s.pc().charm, 12, "charm +2")
	ok(s.used_rules.has("skills"), "rule usage tracked")


func test_check_node_party_best() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	r.start("board")
	d.forced_d20 = [15]
	r.choose(0)
	ok(s.flags.get("heard_rumor", false), "found rumor")
	ok(s.pc().modifiers.any(func(m): return m.id == "forewarned"), "initiative modifier applied")


func test_intimate_scene_applies_numbers() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	s.relationships["lyra"] = 10
	s.flags["brawl_done"] = true
	r.start("lyra_backroom")
	var v := r.view()
	eq(v.type, "intimate", "intimate node")
	ok(s.used_rules.has("house_intimacy"), "house rule marked")
	var charm_before := s.pc().charm
	d.forced_d20 = [2, 15]
	var res := r.choose(_pick(r, "撩拨"))
	eq(res.check.adv, Dice.Adv.ADVANTAGE, "affinity >= 10 grants advantage")
	ok(res.check.success, "advantage used high die")
	eq(s.pc().stamina, 7, "stamina cost 3")
	eq(s.pc().charm, charm_before + 6, "charm +6")
	eq(s.relationships.lyra, 15, "affinity +4 +1 afterglow")
	var bonus: int = RulesChecks.check_bonus(s.pc(), "cha", "persuasion").total
	# CHA 14 (+2) + prof 2 + charm 16/20=0 + afterglow +2
	eq(bonus, 6, "afterglow modifier applies to later persuasion")
	ok(s.flags.get("lyra_backroom_done", false), "scene flagged done")
	eq(s.flags["_intimacy_tags"].get("playful", 0), 1, "tag variety tracked")


func test_stamina_gates_options() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.recruit("lyra")
	s.pc().stamina = 2
	r.start("lyra_backroom")
	var v := r.view()
	var lead = v.choices.filter(func(c): return str(c.text).contains("让她主导"))[0]
	ok(not lead.enabled and lead.reason.contains("体力"), "insufficient stamina disables option")
	var cuddle = v.choices.filter(func(c): return str(c.text).contains("相拥"))[0]
	ok(cuddle.enabled, "free option still available")


func test_combat_node_flow() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var requested := []
	r.combat_requested.connect(func(eid, _n): requested.append(eid))
	r.start("brawl")
	eq(requested, ["tavern_brawl"], "combat requested")
	var cb := r.make_combat()
	eq(cb.enemies().size(), 2, "2 bandits")
	r.resolve_combat("victory")
	ok(s.flags.get("brawl_done", false), "victory effects")
	eq(s.inventory.potion_healing, 3, "encounter reward")
	eq(s.xp, 50, "xp awarded")
	eq(r.node.id, "survivor_fate", "victory next")


func test_defeat_is_not_game_over() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("brawl")
	s.pc().take_damage(30)
	r.resolve_combat("defeat")
	ok(s.pc().hp >= 1 and not s.pc().dead, "party revived")


func test_rest_and_end() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.pc().hp = 3
	s.pc().stamina = 1
	r.start("rest_room")
	r.choose(_pick(r, "付钱睡觉"))
	eq(s.pc().hp, s.pc().max_hp, "long rest heals")
	eq(s.pc().stamina, s.pc().stamina_max, "long rest restores stamina")
	eq(s.gold, 13, "paid 2 gold")
	var reasons := []
	r.ended.connect(func(why): reasons.append(why))
	r.start("chapter_end")
	var wrap_view := r.view()
	ok(str(wrap_view.text).contains("【本章收束】"), "wrap recap shown")
	ok(str(wrap_view.text).contains("下一程"), "wrap handoff shown")
	r.choose(0)
	eq(reasons, ["chapter_end"], "chapter end")
	ok(s.flags.get("chapter_complete:ch0_tavern", false), "completion flag")


func test_locked_choice_reason() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.gold = 0
	r.start("rest_room")
	var v := r.view()
	ok(not v.choices[0].enabled and v.choices[0].reason == "需要 2 金币", "locked text shown")
	r.start("mirelle_intro")
	eq(r.view().choices.size(), 2, "hidden_if_locked hides choice")


func test_refusing_intimacy_skips_afterglow_and_tags() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var sr: SceneRunner = ctx[2]
	s.recruit("lyra")
	var before := int(s.relationships.get("lyra", 0))
	sr.start("lyra_backroom")
	var v := sr.view()
	var idx := -1
	for i in v.choices.size():
		if str(sr._choices_raw()[v.choices[i].index].get("role", "")) == "refuse":
			idx = i
	ok(idx >= 0, "refuse option offered")
	sr.choose(idx)
	ok(not s.flags.get("_intimacy_tags", {}).has("playful"), "no tag tally on refusal")
	eq(int(s.relationships.get("lyra", 0)), before, "no afterglow affinity on refusal")
