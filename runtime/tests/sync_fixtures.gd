extends SceneTree
## Writes the Godot-side fixtures the sync server tests check its checksum port against:
## real save envelopes (as SaveManager writes them) from a short random walk of each pack,
## and Godot's canonical JSON for a spread of floats.
##
## Usage (from runtime/): godot --headless --path . -s res://tests/sync_fixtures.gd -- --out=../server/test/fixtures/godot.json


func _init() -> void:
	var out := "../server/test/fixtures/godot.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var envelopes: Array = []
	for p in ["res://packs/placeholder", "../packs/ch01_elven_border_tavern", "../packs/ch02_ashen_ford", "../packs/ch03_saltmist_harbor"]:
		var r := PackLoader.load_pack(p)
		if r.pack == null:
			continue
		var s := _walk(r.pack, 7, 60)
		s.playtime_s = 4321.123456789
		envelopes.append({"pack": r.pack.id, "text": JSON.stringify(SaveManager.make_envelope(s, "slot1", 3), "  ")})

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	var nums: Array = [0.0, 1.0, -1.0, 0.5, -2.75, 1.0 / 3.0, -1.0 / 3.0, 0.1 + 0.2, 1e-20, 2.5e-7, 0.000015, 1e14,
		99999999999999.9, 100000000000000.5, 123.456789012345678, 9007199254740993.0, 1e21, 12345678.9, 4321.123456789]
	for i in 600:
		var mag := rng.randi_range(-12, 18)
		nums.append(rng.randf_range(-1.0, 1.0) * pow(10.0, mag))
	var wire := JSON.stringify(nums)
	var data := {"envelopes": envelopes, "numbers": {"wire": wire, "canonical": JSON.stringify(JSON.parse_string(wire), "", true)}}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "  ") + "\n")
	f.close()
	print("wrote %s: %d envelopes, %d numbers" % [out, envelopes.size(), nums.size()])
	quit()


func _walk(pack: ContentPack, seed_value: int, steps: int) -> GameState:
	var s := GameState.new(pack)
	s.new_game()
	var runner := SceneRunner.new(s, Dice.new(seed_value))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	runner.start(str(pack.chapter(s.chapter_id).get("entry_node", "")))
	for i in steps:
		if not runner.active:
			var spots: Array = pack.chapter(s.chapter_id).get("map", {}).get("hotspots", []).filter(func(h): return Effects.check_all(s, h.get("requires", [])))
			if spots.is_empty():
				break
			runner.start(str(spots[rng.randi_range(0, spots.size() - 1)].node))
			continue
		if str(runner.node.get("type", "dialogue")) == "combat":
			runner.resolve_combat("victory")
			continue
		var choices: Array = runner.view().choices
		var enabled: Array = range(choices.size()).filter(func(i): return choices[i].enabled)
		if enabled.is_empty():
			break
		runner.choose(enabled[rng.randi_range(0, enabled.size() - 1)])
	return s
