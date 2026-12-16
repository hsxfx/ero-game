extends "res://tests/test_base.gd"
## Story constructs Studio compiles to: switch nodes, contests, conditional advantage,
## check crits, stat_bonus, moral-die shifts, numeric flag compares and flag add.


func _check_node(r: SceneRunner, check: Dictionary, extra: Dictionary = {}) -> void:
	var n := {"id": "t_check", "type": "dialogue", "text": "...", "choices": [
		{"text": "Try", "check": check, "on_success": {"next": "t_ok"}, "on_failure": {"next": "t_fail"}}]}
	n.choices[0].merge(extra)
	for nid in ["t_ok", "t_fail", "t_crit_ok", "t_crit_fail"]:
		r.state.pack.nodes[nid] = {"id": nid, "type": "dialogue", "text": nid}
	r.state.pack.nodes["t_check"] = n
	r.start("t_check")


func test_check_choice_shows_bonus_before_rolling() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	s.flags["knows_secret"] = true
	var check := {"skill": "athletics", "dc": 30, "advantage_if": [{"kind": "flag", "flag": "knows_secret"}], "advantage_label": "秘辛", "stat_bonus": ["charm"]}
	_check_node(r, check)
	var ch: Dictionary = r.view().choices[0]
	var info: Dictionary = ch.check_info
	d.forced_d20 = [3, 17]
	var res := r.choose(0)
	eq(info.bonus, res.check.bonus, "shown bonus equals the rolled bonus")
	eq(info.advantage, res.check.advantage_sources, "shown advantage sources equal the rolled ones")
	ok(str(ch.text).contains("补正 %s" % Srd.fmt_mod(res.check.bonus)), "choice text carries the bonus: " + str(ch.text))
	ok(str(ch.text).contains("优势（秘辛）"), "choice text carries the advantage source")


func test_check_breakdown_has_no_side_effects() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	_check_node(r, {"skill": "persuasion", "dc": 10, "stat_bonus": ["charm"]})
	var rules := s.used_rules.keys()
	var mods := JSON.stringify(s.pc().modifiers.map(func(m): return m.uses if "uses" in m else 0))
	for i in 5:
		r.view()
	eq(s.used_rules.keys(), rules, "rendering the choices records no rule use")
	eq(JSON.stringify(s.pc().modifiers.map(func(m): return m.uses if "uses" in m else 0)), mods, "rendering spends no effect uses")


func test_flag_add_and_numeric_compare() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	Effects.apply(s, {"kind": "flag", "flag": "favours", "add": 2}, d)
	Effects.apply(s, {"kind": "flag", "flag": "favours", "add": 1}, d)
	eq(s.flags.favours, 3, "flag add accumulates from 0")
	ok(Effects.check(s, {"kind": "flag", "flag": "favours", "op": ">=", "value": 3}), ">= 3")
	ok(not Effects.check(s, {"kind": "flag", "flag": "favours", "op": ">", "value": 3}), "not > 3")
	ok(Effects.check(s, {"kind": "flag", "flag": "unset", "op": "==", "value": 0}), "unset flag reads 0")
	s.flags["name"] = "x"
	ok(not Effects.check(s, {"kind": "flag", "flag": "name", "op": ">=", "value": 0}), "string flags never compare")
	eq(Effects.apply(s, {"kind": "flag", "flag": "favours", "add": 1}, d), "", "unlabeled counters stay silent")
	eq(Effects.apply(s, {"kind": "flag", "flag": "standing_notoriety", "add": 1, "label": "艳名"}, d), "艳名 +1（现为 1）", "labeled counter prints for the outcome log")
	eq(Effects.apply(s, {"kind": "flag", "flag": "standing_notoriety", "add": -1, "label": "艳名"}, d), "艳名 -1（现为 0）", "labeled counter going down")


func test_switch_node_routes_without_ui() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.pack.nodes["sw"] = {"id": "sw", "type": "switch", "cases": [
		{"requires": [{"kind": "flag", "flag": "n", "op": ">=", "value": 2}], "next": "a"},
		{"requires": [{"kind": "flag", "flag": "n", "op": ">=", "value": 1}], "next": "b"}], "next": "c"}
	for nid in ["a", "b", "c"]:
		s.pack.nodes[nid] = {"id": nid, "type": "dialogue", "text": nid}
	r.start("sw")
	eq(r.node.id, "c", "default branch")
	s.flags["n"] = 1
	r.start("sw")
	eq(r.node.id, "b", "first matching case")
	s.flags["n"] = 5
	r.start("sw")
	eq(r.node.id, "a", "earlier case wins")
	s.pack.nodes["loop"] = {"id": "loop", "type": "switch", "cases": [], "next": "loop"}
	r.start("loop")
	ok(not r.active, "switch loops end the scene instead of hanging")


func test_contest_check_against_npc() -> void:
	var ctx := new_state(1)
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	_check_node(r, {"skill": "deception", "dc": 10, "contest": {"opponent": "vessa", "skill": "insight"}})
	ok(r.view().choices[0].text.contains("对抗 " + r.state.pack.character("vessa").get("name", "")) and r.view().choices[0].text.contains("洞悉"), "label names the opponent: %s" % r.view().choices[0].text)
	d.forced_d20 = [15, 2]
	var res := r.choose(0)
	eq(res.check.type, "contest", "contest result")
	ok(res.check.success, "higher total wins")
	eq(r.node.id, "t_ok", "success path")
	_check_node(r, {"skill": "deception", "dc": 10, "contest": {"opponent": "vessa", "skill": "insight"}})
	var pc := r.state.pc()
	var mine: int = RulesChecks.check_bonus(pc, "cha", "deception").total
	var theirs: int = RulesChecks.check_bonus(Creature.from_dict(r.state.pack.character("vessa")), "wis", "insight").total
	var a_nat := 4
	var d_nat := a_nat + mine + RulesChecks.STORY_FLOOR - theirs
	ok(d_nat >= 1 and d_nat <= 20, "tie dice in 1..20 (actor %d defender %d, mine %d theirs %d)" % [a_nat, d_nat, mine, theirs])
	d.forced_d20 = [a_nat, d_nat]
	res = r.choose(0)
	ok(not res.check.success, "tie goes to the defender (%s)" % res.check.opponent)
	ok(r.state.used_rules.has("contests"), "contests rule marked")


func test_conditional_advantage_and_stat_bonus() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	s.flags["knows_secret"] = true
	_check_node(r, {"skill": "athletics", "dc": 30, "advantage_if": [{"kind": "flag", "flag": "knows_secret"}], "advantage_label": "Knows the secret", "stat_bonus": ["charm"]})
	d.forced_d20 = [3, 17]
	var res := r.choose(0)
	eq(res.check.adv, Dice.Adv.ADVANTAGE, "advantage_if grants advantage")
	ok("Knows the secret" in res.check.advantage_sources, "labelled source")
	var cb := s.pc().charm_bonus()
	if cb > 0:
		ok(res.check.parts.any(func(p): return p.label == "Charm" and p.value == cb), "charm stat_bonus on a STR check")
	_check_node(r, {"skill": "persuasion", "dc": 10, "stat_bonus": ["charm"]})
	d.forced_d20 = [10]
	res = r.choose(0)
	eq(res.check.parts.filter(func(p): return p.label == "Charm").size(), 1 if cb > 0 else 0, "charm not double counted on CHA")


func test_check_crits_use_crit_outcomes() -> void:
	var ctx := new_state(1)
	var d: Dice = ctx[1]
	var r: SceneRunner = ctx[2]
	var crits := {"on_crit_success": {"text": "Brilliant!", "next": "t_crit_ok"}, "on_crit_failure": {"next": "t_crit_fail"}}
	_check_node(r, {"skill": "persuasion", "dc": 10}, crits)
	d.forced_d20 = [20]
	var res := r.choose(0)
	eq(res.check.crit, "success", "natural 20 flagged")
	eq(r.node.id, "t_crit_ok", "crit success outcome")
	_check_node(r, {"skill": "persuasion", "dc": 10}, crits)
	d.forced_d20 = [1]
	r.choose(0)
	eq(r.node.id, "t_crit_fail", "crit failure outcome")
	_check_node(r, {"skill": "persuasion", "dc": 30}, crits)
	d.forced_d20 = [20]
	r.choose(0)
	eq(r.node.id, "t_crit_ok", "a story natural 20 always crit-succeeds")
	_check_node(r, {"skill": "persuasion", "dc": 10})
	d.forced_d20 = [20]
	r.choose(0)
	eq(r.node.id, "t_ok", "no crit outcome -> normal success")


func test_moral_die_shifts_and_alignment_bias() -> void:
	var ctx := new_state(1)
	var s: GameState = ctx[0]
	var d: Dice = ctx[1]
	s.alignment["good_evil"] = 100
	s.flags["betrayed"] = true
	var cfg := {"shifts": [{"requires": [{"kind": "flag", "flag": "betrayed"}], "shift": -3, "label": "Betrayal"},
		{"requires": [{"kind": "flag", "flag": "nope"}], "shift": 5}], "companions": false}
	var m := MoralDie.roll(s, cfg, d)
	ok(m.parts.any(func(p): return p.label == "Betrayal" and p.value == -3), "matching shift applied")
	ok(not m.parts.any(func(p): return p.value == 5), "non-matching shift skipped")
	ok(m.parts.any(func(p): return str(p.label).begins_with("阵营")), "alignment applied by default")
	cfg.alignment_bias = false
	m = MoralDie.roll(s, cfg, d)
	ok(not m.parts.any(func(p): return str(p.label).begins_with("阵营")), "alignment_bias false skips alignment")


func test_validator_new_constructs() -> void:
	var p := load_placeholder()
	var good := {"skill": "deception", "dc": 12, "contest": {"opponent": "vessa", "skill": "insight"},
		"advantage_if": [{"kind": "flag", "flag": "f", "op": ">=", "value": 2}], "stat_bonus": ["charm"],
		"moral": {"shifts": [{"requires": [], "shift": 1}], "alignment_bias": false}}
	var docs: Array = [{"nodes": [
		{"id": "v1", "type": "dialogue", "text": "x", "choices": [{"text": "a", "check": good, "on_success": {}, "on_failure": {}, "on_crit_success": {"next": "v2"}}]},
		{"id": "v2", "type": "switch", "cases": [{"requires": [{"kind": "flag", "flag": "f"}], "next": "v1"}], "next": "",
			"effects": [{"kind": "flag", "flag": "f", "add": 1}]}]}]
	var r := PackLoader.from_documents(p.manifest, _with_pack(p, docs))
	ok(r.errors.is_empty(), "new constructs validate: %s" % str(r.errors))
	var bad := {"skill": "deception", "dc": 12, "save": "wis", "contest": {"opponent": "nobody"},
		"advantage_if": {"kind": "flag"}, "stat_bonus": ["luck"], "moral": {"shifts": [{"shift": "x"}], "alignment_bias": "no"}}
	docs = [{"nodes": [
		{"id": "v1", "type": "dialogue", "text": "x", "choices": [{"text": "a", "check": bad}, {"text": "b", "on_crit_failure": {}}]},
		{"id": "v2", "type": "switch", "cases": [{"requires": []}, {"next": "zz"}],
			"effects": [{"kind": "flag", "flag": "f", "add": "1"}]},
		{"id": "v3", "type": "switch"},
		{"id": "v4", "type": "dialogue", "text": "x", "next": "", "effects": [{"kind": "if", "requires": [{"kind": "flag", "flag": "f", "op": "~", "value": "a"}]}]}]}]
	r = PackLoader.from_documents(p.manifest, _with_pack(p, docs))
	var all := " | ".join(r.errors)
	for needle in ["contest opponent nobody unknown", "contest needs the opponent's skill or ability", "contest checks can't also be save",
			"advantage_if must be a requirement list", "stat_bonus: unknown stat luck", "shift needs an integer shift",
			"alignment_bias must be true/false", "on_crit_failure needs a check", "case needs next", "next zz missing",
			"flag add must be a number", "non-empty cases", "flag op ~", "numeric flag compare needs a number"]:
		ok(all.contains(needle), "error '%s' in %s" % [needle, all])


func test_manifest_build_provenance() -> void:
	var p := load_placeholder()
	var m := p.manifest.duplicate(true)
	m["build"] = {"tool": "ero-studio", "tool_version": "0.1.0", "seed": "42", "generators": {"scene": "stub-1"}, "source_sha256": "a".repeat(64)}
	var r := PackLoader.from_documents(m, _with_pack(p, []))
	ok(r.errors.is_empty(), "valid build accepted: %s" % str(r.errors))
	m["build"] = {"tool_version": 1, "seed": 42, "generators": {"scene": 1}, "source_sha256": "XYZ", "extra": true}
	r = PackLoader.from_documents(m, _with_pack(p, []))
	var all := " | ".join(r.errors)
	for needle in ["tool must be a non-empty string", "tool_version must be a string", "seed must be a string",
			"generators.scene must be a string", "source_sha256 must be 64", "unknown field extra"]:
		ok(all.contains(needle), "error '%s' in %s" % [needle, all])
	m["build"] = "studio"
	r = PackLoader.from_documents(m, _with_pack(p, []))
	ok(" ".join(r.errors).contains("manifest.build: must be an object"), "non-object rejected")


## The placeholder's documents plus `extra` documents, for validator tests.
func _with_pack(p: ContentPack, extra: Array) -> Array:
	var base := {}
	for k in PackLoader.COLLECTIONS:
		var coll = p.get(k)
		if typeof(coll) == TYPE_DICTIONARY and not p.manifest.has(k):
			base[k] = coll.values()
	return [base] + extra
