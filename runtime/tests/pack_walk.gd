extends SceneTree
## Pack-agnostic story graph check, run against every pack in CI.
##
## 1. Static reachability: BFS from the entry chapter's entry node and every map hotspot, following
##    every `next` anywhere inside a node (choices, check outcomes, moral branches, switch cases,
##    combat on_victory / on_defeat / on_yield) and in a combat node's encounter (surrender jumps). Nodes nothing can reach are errors.
## 2. Random walks with the real SceneRunner and Combat engine. When a scene returns to the hub
##    (`next: ""`), the walker takes a visible hotspot like the player would, preferring ones whose
##    node it has not seen this run. Choices leading to globally unvisited nodes are preferred.
##
## 3. Chained packs: when the manifest declares `start.carry.from_pack` and that pack sits next to
##    this one, every other walk first plays the parent pack to its end and starts this pack with
##    the carried flags (and affinity of carried characters), the way a save import will.
##
## Usage (from runtime/): godot --headless --path . -s res://tests/pack_walk.gd -- --pack=<dir>
##   [--walks=200] [--min-coverage=0.0] [--max-steps=1500] [--ending-flag=<flag>]
## Exit code 1 on validator errors, unreachable nodes, stuck nodes, no walk finishing the chapter
## (when the pack has an `end` node), no walk setting --ending-flag, or coverage below --min-coverage.

var walks := 200
var min_coverage := 0.0
var max_steps := 1500
var pack_path := ""
var ending_flag := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack_path = a.substr(7)
		elif a.begins_with("--walks="):
			walks = int(a.substr(8))
		elif a.begins_with("--min-coverage="):
			min_coverage = float(a.substr(15))
		elif a.begins_with("--max-steps="):
			max_steps = int(a.substr(12))
		elif a.begins_with("--ending-flag="):
			ending_flag = a.substr(14)
	var r := PackLoader.load_pack(pack_path)
	print("pack %s: %d errors, %d warnings" % [pack_path, r.errors.size(), r.warnings.size()])
	for e in r.errors:
		print("  ERROR ", e)
	if r.pack == null:
		print("RESULT FAIL")
		quit(1)
		return
	var pack: ContentPack = r.pack
	var problems: Array[String] = []

	var reach := reachable(pack)
	var unreachable: Array = pack.nodes.keys().filter(func(id): return not reach.has(id))
	unreachable.sort()
	for id in unreachable:
		problems.append("unreachable node %s" % id)

	var visited := {}
	var endings := {}
	var reasons := {}
	var fights := {}
	var stuck: Array[String] = []
	var has_end: bool = pack.nodes.values().any(func(n): return str(n.get("type", "")) == "end")
	var finished := 0
	var carry: Dictionary = pack.start.get("carry", {})
	var parent: ContentPack = null
	if str(carry.get("from_pack", "")) != "":
		var pdir := pack_path.trim_suffix("/").get_base_dir().path_join(str(carry.from_pack))
		var pr := PackLoader.load_pack(pdir)
		if pr.pack != null:
			parent = pr.pack
			print("chained: carries %d flags from %s" % [carry.get("flags", []).size(), pdir])
		else:
			print("chained: parent pack %s not found next to this one; walking standalone only" % carry.from_pack)
	var parent_endings := {}
	var flag_endings := {}
	for seed_value in walks:
		var from: GameState = null
		if parent != null and seed_value % 2 == 1:
			var pw := walk(parent, seed_value + 100000, {}, {}, [] as Array[String])
			from = pw.state
			var pe := ",".join(pw.endings) if not pw.endings.is_empty() else "(" + str(pw.reason) + ")"
			parent_endings[pe] = int(parent_endings.get(pe, 0)) + 1
		var w := walk(pack, seed_value, visited, fights, stuck, from, carry)
		if ending_flag != "":
			var ev := str(w.state.flags.get(ending_flag, ""))
			flag_endings[ev if ev != "" else "(none)"] = int(flag_endings.get(ev if ev != "" else "(none)", 0)) + 1
		reasons[w.reason] = int(reasons.get(w.reason, 0)) + 1
		if w.reason == "chapter_end":
			finished += 1
		for k in w.endings:
			endings[k] = int(endings.get(k, 0)) + 1

	var coverage := visited.size() / maxf(1.0, pack.nodes.size())
	print("walks: %d, nodes visited %d/%d (%.0f%%), statically reachable %d/%d" % [walks, visited.size(), pack.nodes.size(), coverage * 100.0, reach.size(), pack.nodes.size()])
	print("walk ends: ", reasons)
	if parent != null:
		print("parent endings carried in: ", parent_endings)
	if ending_flag != "":
		print("%s: %s" % [ending_flag, flag_endings])
	if not endings.is_empty():
		print("ending flags: ", endings)
	for k in fights:
		var f: Dictionary = fights[k]
		print("fight %s: %s" % [k, f])
	var unvisited: Array = pack.nodes.keys().filter(func(id): return not visited.has(id) and reach.has(id))
	if not unvisited.is_empty():
		unvisited.sort()
		print("reachable but never visited (%d): %s" % [unvisited.size(), ", ".join(unvisited.slice(0, 40))])
	for x in stuck.slice(0, 20):
		problems.append("stuck: " + x)
	if has_end and finished == 0:
		problems.append("no walk reached a chapter end")
	if ending_flag != "" and flag_endings.keys().all(func(k): return k == "(none)"):
		problems.append("no walk set %s" % ending_flag)
	if coverage < min_coverage:
		problems.append("coverage %.0f%% below --min-coverage %.0f%%" % [coverage * 100.0, min_coverage * 100.0])
	for p in problems:
		print("  PROBLEM ", p)
	var bad: bool = r.errors.size() > 0 or not problems.is_empty()
	print("RESULT ", "FAIL" if bad else "OK")
	quit(1 if bad else 0)


static func successors(n) -> Array:
	var out: Array = []
	if n is Dictionary:
		for k in n:
			if k == "next" and n[k] is String:
				out.append(n[k])
			else:
				out.append_array(successors(n[k]))
	elif n is Array:
		for v in n:
			out.append_array(successors(v))
	return out


static func reachable(pack: ContentPack) -> Dictionary:
	var todo: Array = []
	for cid in pack.chapters:
		var ch: Dictionary = pack.chapters[cid]
		todo.append(str(ch.get("entry_node", "")))
		todo.append_array(Intermission.catalog_node_ids(ch))
		for h in ch.get("map", {}).get("hotspots", []):
			todo.append(str(h.get("node", "")))
	var seen := {}
	while not todo.is_empty():
		var id := str(todo.pop_back())
		if id == "" or seen.has(id) or not pack.nodes.has(id):
			continue
		seen[id] = true
		var n: Dictionary = pack.nodes[id]
		todo.append_array(successors(n))
		if str(n.get("encounter", "")) != "":
			todo.append_array(successors(pack.encounter(str(n.encounter))))
	return seen


func walk(pack: ContentPack, seed_value: int, visited: Dictionary, fights: Dictionary, stuck: Array[String], from: GameState = null, carry: Dictionary = {}) -> Dictionary:
	var s := GameState.new(pack)
	s.new_game()
	if from != null:
		for f in carry.get("flags", []):
			if from.flags.has(f):
				s.flags[f] = from.flags[f]
		for cid in carry.get("characters", []):
			if from.relationships.has(cid) and pack.characters.has(cid):
				s.relationships[cid] = from.relationships[cid]
	var d := Dice.new(seed_value + 1)
	var runner := SceneRunner.new(s, d)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var last := {"reason": ""}
	runner.ended.connect(func(reason): last.reason = reason)
	runner.start(str(pack.chapter(s.chapter_id).get("entry_node", "")))
	var steps := 0
	var idle_map := 0
	var result := "step_limit"
	while steps < max_steps:
		steps += 1
		if not runner.active:
			if last.reason in ["chapter_end", "game_over"]:
				result = last.reason
				break
			var spot := _pick_hotspot(s, rng)
			if spot.is_empty():
				result = "map_exhausted"
				break
			idle_map = 0 if not s.seen_nodes.has(str(spot.node)) else idle_map + 1
			if idle_map > 25:
				result = "map_exhausted"
				break
			last.reason = ""
			runner.start(str(spot.node))
			continue
		var n: Dictionary = runner.node
		visited[n.id] = true
		if str(n.get("type", "dialogue")) == "combat":
			_fight(runner, s, n, fights)
			continue
		var v := runner.view()
		var enabled: Array = []
		var fresh: Array = []
		var raw: Array = runner._choices_raw()
		for i in v.choices.size():
			# Trading never moves the story; a shop node always offers a way on.
			# 幕间 is optional and must not trap a walk on the rest gate.
			if not v.choices[i].enabled or v.choices[i].kind in ["shop", "intermission"]:
				continue
			enabled.append(i)
			var ch: Dictionary = raw[v.choices[i].index]
			if successors(ch).any(func(id): return id != "" and not visited.has(id)):
				fresh.append(i)
		if enabled.is_empty():
			stuck.append("%s (seed %d)" % [n.id, seed_value])
			result = "stuck"
			break
		var pool: Array = fresh if not fresh.is_empty() and rng.randf() < 0.75 else enabled
		var res := runner.choose(pool[rng.randi_range(0, pool.size() - 1)])
		if res.has("error"):
			stuck.append("%s: %s (seed %d)" % [n.id, res.error, seed_value])
			result = "stuck"
			break
	if runner.active and runner.node.has("id"):
		visited[runner.node.id] = true
	var endings: Array = []
	for k in s.flags:
		if str(k).begins_with("chapter_complete:") or (str(k).ends_with("_ending") and str(s.flags[k]) != ""):
			endings.append("%s=%s" % [k, s.flags[k]])
	return {"reason": result, "endings": endings, "state": s}


func _pick_hotspot(s: GameState, rng: RandomNumberGenerator) -> Dictionary:
	var open: Array = []
	var unseen: Array = []
	for h in s.pack.chapter(s.chapter_id).get("map", {}).get("hotspots", []):
		if Effects.check_all(s, h.get("requires", [])):
			open.append(h)
			if not s.seen_nodes.has(str(h.get("node", ""))):
				unseen.append(h)
	var pool: Array = unseen if not unseen.is_empty() else open
	return {} if pool.is_empty() else pool[rng.randi_range(0, pool.size() - 1)]


func _fight(runner: SceneRunner, s: GameState, n: Dictionary, fights: Dictionary) -> void:
	var cb := runner.make_combat()
	cb.start()
	var guard := 0
	while cb.outcome == "" and guard < 200:
		guard += 1
		cb.run_until_player()
		if cb.outcome != "" or not cb.is_player_turn():
			continue
		var me := cb.current()
		if me.hp * 2 <= me.max_hp and me.can_use_feature("second_wind"):
			cb.act_feature(me, "second_wind", me.id)
		var foes := cb.opponents_of(me)
		foes.sort_custom(func(a, b): return a.hp < b.hp)
		if not foes.is_empty():
			cb.act_attack(me, foes[0].id)
		cb.end_turn()
	var outcome: String = cb.outcome if cb.outcome != "" else "defeat"
	var key := "%s|%s" % [n.get("encounter", "?"), ",".join(s.party_ids)]
	var f: Dictionary = fights.get(key, {})
	f[outcome] = int(f.get(outcome, 0)) + 1
	fights[key] = f
	for c in s.party():
		var cc := cb.by_id(c.id)
		if cc != null:
			c.hp = maxi(cc.hp, 0)
	runner.resolve_combat(outcome)
