extends SceneTree
## Headless check of a Studio-exported pack against the Godot runtime (runtime PR #3 APIs).
## Loads the pack through PackLoader + PackValidator, then random-walks the story with the real
## SceneRunner, fighting every combat node with the runtime Combat engine (PC attacks the weakest foe).
## Usage (from runtime/): godot --headless --path . -s <this file> -- --pack=<pack dir> [--walks=400] [--ending-flag=chapter1_ending]
## Exit code 1 on validator errors, stuck nodes or unreachable endings.

var walks := 400
var pack_path := ""
var ending_flag := "chapter1_ending"


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack_path = a.substr(7)
		elif a.begins_with("--walks="):
			walks = int(a.substr(8))
		elif a.begins_with("--ending-flag="):
			ending_flag = a.substr(14)
	var r := PackLoader.load_pack(pack_path)
	print("pack %s: %d errors, %d warnings" % [pack_path, r.errors.size(), r.warnings.size()])
	for e in r.errors:
		print("  ERROR ", e)
	for w in r.warnings:
		print("  warn  ", w)
	if r.pack == null:
		quit(1)
		return
	var pack: ContentPack = r.pack
	var visited := {}
	var endings := {}
	var intimate := {}
	var fights := {}
	var stuck: Array[String] = []
	var branches := {"heroic": 0, "grey": 0, "evil": 0}
	for seed_value in walks:
		var s := GameState.new(pack)
		s.new_game()
		var d := Dice.new(seed_value + 1)
		var runner := SceneRunner.new(s, d)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value * 7919 + 13
		runner.start(str(pack.chapter(s.chapter_id).get("entry_node", "")))
		var steps := 0
		while runner.active and steps < 600:
			steps += 1
			var n: Dictionary = runner.node
			visited[n.id] = true
			var t: String = str(n.get("type", "dialogue"))
			if t == "intimate":
				intimate[n.id] = true
			if t == "combat":
				var cb := runner.make_combat()
				cb.start()
				var guard := 0
				while cb.outcome == "" and guard < 200:
					guard += 1
					cb.run_until_player()
					if cb.is_player_turn():
						var me := cb.current()
						if me.hp * 2 <= me.max_hp and me.can_use_feature("second_wind"):
							cb.act_feature(me, "second_wind", me.id)
						var foes := cb.opponents_of(me)
						foes.sort_custom(func(a, b): return a.hp < b.hp)
						if not foes.is_empty():
							cb.act_attack(cb.current(), foes[0].id)
						cb.end_turn()
				var key := "%s|%s" % [n.encounter, ",".join(s.party_ids)]
				var f: Dictionary = fights.get(key, {"won": 0, "lost": 0})
				var won: bool = cb.outcome in ["victory", "surrender"]
				f["won" if won else "lost"] += 1
				fights[key] = f
				for c in s.party():
					var cc := cb.by_id(c.id)
					if cc != null:
						c.hp = maxi(cc.hp, 0)
				runner.resolve_combat(cb.outcome if won else "defeat")
				continue
			var v := runner.view()
			var enabled: Array = []
			for i in v.choices.size():
				if v.choices[i].enabled:
					enabled.append(i)
			if enabled.is_empty():
				stuck.append("%s (seed %d)" % [n.id, seed_value])
				break
			var res := runner.choose(enabled[rng.randi_range(0, enabled.size() - 1)])
			if res.has("error"):
				stuck.append("%s: %s" % [n.id, res.error])
				break
			var m: Dictionary = res.get("check", {}).get("moral", {})
			if not m.is_empty():
				branches[m.branch] += 1
		var ending: String = str(s.flags.get(ending_flag, ""))
		endings[ending if ending != "" else "(none)"] = int(endings.get(ending if ending != "" else "(none)", 0)) + 1
	print("walks: %d, nodes visited %d/%d, intimate nodes visited %d" % [walks, visited.size(), pack.nodes.size(), intimate.size()])
	print("endings: ", endings)
	print("moral die branches: ", branches)
	for k in fights:
		var f: Dictionary = fights[k]
		print("fight %s: won %d / %d (%.0f%%)" % [k, f.won, f.won + f.lost, 100.0 * f.won / maxf(1, f.won + f.lost)])
	var unvisited: Array = pack.nodes.keys().filter(func(id): return not visited.has(id))
	if not unvisited.is_empty():
		print("unvisited (%d): %s" % [unvisited.size(), ", ".join(unvisited.slice(0, 40))])
	for x in stuck.slice(0, 20):
		print("  STUCK ", x)
	var bad: bool = r.errors.size() > 0 or not stuck.is_empty() or endings.has("(none)")
	print("RESULT ", "FAIL" if bad else "OK")
	quit(1 if bad else 0)
