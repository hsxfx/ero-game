extends "res://tests/test_base.gd"


func _align(s: GameState, delta: int, d: Dice) -> void:
	Effects.apply(s, {"kind": "alignment", "axis": "good_evil", "delta": delta}, d)


func _choice(v: Dictionary, contains: String) -> Dictionary:
	for c in v.choices:
		if str(c.text).contains(contains):
			return c
	return {}


func _skip_continues(runner: SceneRunner) -> Dictionary:
	var v := runner.view()
	while v.choices.size() == 1 and str(v.choices[0].text) == "继续":
		runner.choose(0)
		v = runner.view()
	return v


func test_class_skills_scale_gold_and_xp_gains() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var g0 := s.gold
	eq(Effects.apply(s, {"kind": "gold", "delta": 10}, d), "金币 +10", "neutral fighter: no reward bonus")
	eq(s.gold, g0 + 10, "plain gold")
	_align(s, 12, d)
	var xp0 := s.xp
	var line := Effects.apply(s, {"kind": "xp", "amount": 100}, d)
	eq(s.xp, xp0 + 110, "oath ward: +10% XP")
	ok(line.contains("+110") and line.contains("庇护誓言 +10"), "XP line explains the bonus: %s" % line)
	g0 = s.gold
	Effects.apply(s, {"kind": "gold", "delta": 25}, d)
	eq(s.gold, g0 + 25, "good fighter has no gold bonus")
	_align(s, -40, d)
	g0 = s.gold
	line = Effects.apply(s, {"kind": "gold", "delta": 25}, d)
	eq(s.gold, g0 + 30, "reaver menace: +20% gold")
	ok(line.contains("掠夺凶威 +5"), "gold line explains the bonus: %s" % line)
	g0 = s.gold
	Effects.apply(s, {"kind": "gold", "delta": -10}, d)
	eq(s.gold, g0 - 10, "losses are never scaled")


func test_effect_bonuses_gate_on_class_and_track() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var e := {"kind": "gold", "delta": 10, "bonuses": [
		{"requires": [{"kind": "class", "class": "rogue"}], "delta": 7, "label": "贼眼识货"},
		{"requires": [{"kind": "track", "track": "neutral"}], "delta": 1, "label": "中立"}]}
	var g0 := s.gold
	var line := Effects.apply(s, e, d)
	eq(s.gold, g0 + 11, "only the passing bonus applies")
	ok(line.contains("中立 +1") and not line.contains("贼眼识货"), "line lists passing bonuses: %s" % line)
	ClassSystem.change_class(s, s.pc(), "rogue", "change")
	g0 = s.gold
	Effects.apply(s, e, d)
	eq(s.gold, g0 + 18, "rogue bonus opens after changing class")


func test_price_discount_and_purchase() -> void:
	var ctx := new_state()
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var runner: SceneRunner = ctx[2]
	s.pack.nodes["shop_t"] = {"id": "shop_t", "type": "dialogue", "text": "柜台。", "choices": [
		{"id": "buy", "text": "买药。", "price": 8,
			"discounts": [{"requires": [{"kind": "track", "track": "good"}], "delta": 3}],
			"effects": [{"kind": "flag", "flag": "bought", "value": true}], "next": "shop_t"},
		{"id": "evil_buy", "text": "黑货。", "price": 5, "requires": [{"kind": "track", "track": "evil"}], "next": "shop_t"}]}
	s.gold = 6
	runner.start("shop_t")
	var v := runner.view()
	var buy := _choice(v, "买药")
	ok(not buy.enabled and str(buy.reason).contains("需要 8 金币"), "too poor: %s" % str(buy))
	ok(str(buy.text).contains("[8 金]"), "price label: %s" % buy.text)
	var black := _choice(v, "黑货")
	ok(not black.enabled and str(black.reason).contains("恶途"), "track gate wins over the price reason: %s" % str(black))
	_align(s, 12, d)
	v = runner.view()
	buy = _choice(v, "买药")
	ok(buy.enabled and str(buy.text).contains("[5 金，原价 8]"), "good discount: %s" % buy.text)
	var r := runner.choose(v.choices.find(buy))
	eq(s.gold, 1, "price spent")
	ok(s.flags.get("bought", false), "purchase effects applied")
	ok(str(r.lines).contains("花费 5 金币"), "spend line: %s" % str(r.lines))


func test_validator_checks_prices_and_bonus_requirements() -> void:
	var p := load_placeholder()
	var bad := {"nodes": [{"id": "pv", "type": "dialogue", "text": "x", "choices": [
		{"id": "a", "text": "a", "price": -1, "next": ""},
		{"id": "b", "text": "b", "discounts": [{"requires": [{"kind": "track", "track": "lawful"}], "delta": 1}], "next": ""},
		{"id": "c", "text": "c", "effects": [{"kind": "gold", "delta": 1, "bonuses": [{"requires": [{"kind": "class", "class": "jester"}], "delta": 1}]}], "next": ""}]}]}
	var r := PackLoader.from_documents(p.manifest, _docs(p, [bad]))
	var all := " | ".join(r.errors)
	for needle in ["price must be a number", "discounts need a price", "track must be one of", "unknown class jester"]:
		ok(all.contains(needle), "error '%s' in %s" % [needle, all])


func _docs(p: ContentPack, extra: Array) -> Array:
	var base := {}
	for k in PackLoader.COLLECTIONS:
		var coll = p.get(k)
		if k != "classes" and typeof(coll) == TYPE_DICTIONARY and not p.manifest.has(k):
			base[k] = coll.values()
	return [base] + extra


func test_ch01_shop_gates_by_tendency() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern")
	if not FileAccess.file_exists(dir.path_join("manifest.json")):
		return
	var r := PackLoader.load_pack(dir)
	if r.pack == null:
		ok(false, "ch01 loads: %s" % str(r.get("errors", [])))
		return
	var s := GameState.new(r.pack)
	s.new_game()
	var d := Dice.new(5)
	var runner := SceneRunner.new(s, d)
	s.gold = 30
	runner.start("s04_evening__shop")
	var v := _skip_continues(runner)
	ok(str(_choice(v, "银枝药酒").get("text", "")).contains("[8 金]"), "neutral full price")
	ok(_choice(v, "月银护符").is_empty() and _choice(v, "蝰蛇油").is_empty(), "track goods hidden while neutral")
	_align(s, 15, d)
	runner.start("s04_evening__shop")
	v = _skip_continues(runner)
	ok(str(_choice(v, "银枝药酒").get("text", "")).contains("[5 金，原价 8]"), "good discount at Maelis")
	var charm := _choice(v, "月银护符")
	ok(charm.get("enabled", false) and _choice(v, "蝰蛇油").is_empty(), "good-only charm on offer")
	runner.choose(v.choices.find(charm))
	eq(int(s.inventory.get("moonsilver_charm", 0)), 1, "charm bought")
	eq(s.gold, 18, "12 gold spent")
	ok(not s.pack.items.get("moonsilver_charm", {}).get("use", {}).is_empty(), "charm usable in combat")
	v = runner.view()
	ok(_choice(v, "月银护符").is_empty(), "one charm only")
	_align(s, -50, d)
	runner.start("s04_evening__shop")
	v = _skip_continues(runner)
	ok(_choice(v, "蝰蛇油").get("enabled", false), "evil-only oil on offer")
	runner.start("s06_cellar_fight__gorrick_surrenders")
	v = _skip_continues(runner)
	var g0 := s.gold
	var res := runner.choose(v.choices.find(_choice(v, "恶途·掠夺凶威")))
	eq(s.gold, g0 + 30, "fighter shakedown: 25 + 20% menace")
	ok(str(res.lines).contains("掠夺凶威 +5"), "reward line explains the bonus: %s" % str(res.lines))
