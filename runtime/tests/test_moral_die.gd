extends "res://tests/test_base.gd"


func _pick(runner: SceneRunner, contains: String) -> int:
	var v := runner.view()
	for i in v.choices.size():
		if str(v.choices[i].text).contains(contains):
			return i
	fail("no choice containing '%s'" % contains)
	return -1


func test_signed_die_is_symmetric() -> void:
	eq([1, 2, 3, 4, 5, 6].map(func(x): return MoralDie.signed(x, 6)), [-2, -1, 0, 0, 1, 2], "d6")
	eq([1, 2, 3, 4].map(func(x): return MoralDie.signed(x, 4)), [-1, 0, 0, 1], "d4")
	eq(MoralDie.signed(1, 10), -4, "d10 low")
	eq(MoralDie.signed(10, 10), 4, "d10 high")


func test_default_table_bands() -> void:
	var t := MoralDie.DEFAULT_TABLE
	eq(MoralDie.pick_branch(t, -3), "evil", "-3 evil")
	eq(MoralDie.pick_branch(t, -2), "grey", "-2 grey")
	eq(MoralDie.pick_branch(t, 2), "grey", "2 grey")
	eq(MoralDie.pick_branch(t, 3), "heroic", "3 heroic")
	eq(MoralDie.pick_branch(t, 99), "heroic", "open top")


func test_roll_sums_all_moral_terms() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	s.alignment.good_evil = 55
	s.recruit("lyra")
	s.relationships["lyra"] = 6
	s.pc().add_modifier({"id": "corrupt", "key": "moral.good_evil", "value": -1, "duration": "long_rest", "label": "Corrupted"})
	d.rng.seed = 1
	var m := MoralDie.roll(s, {"axis": "good_evil", "lean": 1}, d)
	var labels: Array = m.parts.map(func(p): return p.label)
	ok(labels.has("阵营（中立善良）"), "alignment part %s" % str(labels))
	ok(labels.has("选择倾向"), "lean part")
	ok(labels.has("Corrupted"), "modifier part")
	ok(labels.has("同伴（%s）" % s.pack.character("lyra").get("name", "")), "companion pull")
	eq(m.total, m.die_value + 2 + 1 - 1 + 1, "sum")
	ok(s.used_rules.has("house_moral_die"), "wiki ref")


func test_moral_die_uses_pack_table_and_die() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var m := MoralDie.roll(s, {"table": "merciful", "lean": 2, "companions": false}, d)
	var expected := MoralDie.pick_branch(s.pack.manifest.moral_tables.merciful, m.total)
	eq(m.branch, expected, "named pack table used")
	eq(m.sides, 6, "pack moral_die d6")
	var m2 := MoralDie.roll(s, {"die": "1d10", "table": [{"branch": "evil"}]}, d)
	eq(m2.sides, 10, "inline die override")
	eq(m2.branch, "evil", "inline table")


func _force_moral(d: Dice, sides: int, want_signed: int) -> void:
	# Seed search: find an RNG state whose next dN roll maps to the wanted signed value.
	for seed_value in 500:
		d.rng.seed = seed_value
		var st := d.rng.state
		if MoralDie.signed(d.rng.randi_range(1, sides), sides) == want_signed:
			d.rng.state = st
			return
	fail("no seed for moral value %d" % want_signed)


func test_dialogue_choice_branches_on_moral_total() -> void:
	# heroic: spare (+2 lean) with high die on merciful table
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	r.start("survivor_fate")
	_force_moral(d, 6, 0)
	var res := r.choose(_pick(r, "饶了她"))
	eq(res.check.moral.branch, "heroic", "lean 2 + die 0 on merciful -> heroic")
	eq(s.reputation.wardens, 10, "heroic effects applied")
	eq(r.node.id, "after_brawl", "next")
	# evil: an evil PC trying to be merciful can still slip
	ctx = new_state(1)
	s = ctx[0]
	d = ctx[1]
	r = ctx[2]
	s.alignment.good_evil = -100
	r.start("survivor_fate")
	_force_moral(d, 6, -2)
	res = r.choose(_pick(r, "饶了她"))
	# -2 die -4 alignment +2 lean = -4 -> evil on merciful table
	eq(res.check.moral.total, -4, "total")
	eq(res.check.moral.branch, "evil", "nature overrides intent")
	eq(s.gold, 21, "robbed her anyway (evil fighter: +20% loot from 掠夺凶威)")


func test_check_with_moral_branch() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	s.alignment.good_evil = 100
	r.start("brawl_start")
	d.forced_d20 = [20]
	_force_moral(d, 6, 0)
	var res := r.choose(_pick(r, "谁都不用流血"))
	ok(res.check.success, "d20 success")
	eq(res.check.moral.branch, "heroic", "align 100 -> +4 -> heroic")
	ok(s.flags.get("brawl_done", false), "heroic branch resolves without a fight")
	eq(r.node.id, "after_brawl", "branch next overrides base next")
	ok(not s.pc().modifiers.any(func(m): return m.id == "cowed"), "branch can undo base effects")
	ok(res.lines.any(func(l): return str(l).begins_with("道德骰：")), "moral line logged")


func test_grey_falls_back_to_base_outcome() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	r.start("brawl_start")
	d.forced_d20 = [20]
	_force_moral(d, 6, 0)
	var res := r.choose(_pick(r, "谁都不用流血"))
	eq(res.check.moral.branch, "grey", "neutral -> grey")
	eq(r.node.id, "brawl", "base next kept")
	ok(s.pc().modifiers.any(func(m): return m.id == "cowed"), "base effects kept")


func test_moral_node_type_and_validation() -> void:
	var m := {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true, "entry": {"chapter": "c"},
		"moral_tables": {"strict": [{"max": 0, "branch": "evil"}, {"min": 1, "branch": "heroic"}]}}
	var base := {
		"characters": [{"id": "p", "kind": "pc", "age": 20, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8}],
		"chapters": [{"id": "c", "entry_node": "n"}],
		"nodes": [{"id": "n", "type": "moral", "moral": {"table": "strict"},
			"moral_branches": {"heroic": {"effects": [{"kind": "gold", "delta": 1}]}, "evil": {"effects": [{"kind": "gold", "delta": -1}]}}}],
	}
	var r := PackLoader.from_documents(m, [base])
	ok(r.pack != null, "moral node valid: %s" % str(r.errors))
	var s := GameState.new(r.pack)
	s.new_game()
	s.gold = 5
	var runner := SceneRunner.new(s, Dice.new(3))
	runner.start("n")
	eq(runner.view().choices.size(), 1, "single roll choice")
	var res := runner.choose(0)
	eq(s.gold, 6 if res.check.moral.branch == "heroic" else 4, "branch applied")
	var bad := base.duplicate(true)
	bad.nodes[0].moral = {"table": "nope", "axis": "up"}
	bad.nodes[0].moral_branches["saintly"] = {}
	var joined := " ".join(PackLoader.from_documents(m, [bad]).errors)
	ok(joined.contains("unknown moral table nope"), "table ref checked")
	ok(joined.contains("moral axis up unknown"), "axis checked")
	ok(joined.contains("saintly"), "branch names checked")
