extends SceneTree
## End-to-end check of SyncClient + Game against a running server/ instance:
## push, list, pull into the local slot, stale push -> 409, keep-local force push, and a pull
## that loads into a fresh GameState. Saves and sync settings go to throwaway user:// paths.
##
## Usage (from runtime/): godot --headless --path . -s res://tests/sync_e2e.gd -- --server=http://127.0.0.1:8787 --token=<token> [--pack=<dir>]

var problems: Array[String] = []


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		problems.append(what)


func _init() -> void:
	_run.call_deferred()


func _op(game: Node, op: String) -> Array:
	var r: Array = []
	while r.is_empty() or r[0] != op:
		r = await game.sync.completed
	return r


func _run() -> void:
	var server := ""
	var token := ""
	var pack_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			server = a.substr(9)
		elif a.begins_with("--token="):
			token = a.substr(8)
		elif a.begins_with("--pack="):
			pack_path = a.substr(7)
	var tag := str(Time.get_ticks_usec())
	SaveManager.save_dir = "user://e2e_saves_" + tag
	SyncClient.config_path = "user://e2e_sync_%s.cfg" % tag
	var game: Node = root.get_node("Game")
	game.sync.known_revisions = {}
	game.sync.configure(server, token, "e2e-" + tag)
	var slot := "e2e" + tag.right(8)
	check(game.boot_pack(pack_path), "pack booted")
	game.new_game(7)
	game.state.gold = 321
	check(game.save_game(slot).ok, "local save r1")

	check(game.push_save(slot), "push started")
	var r := await _op(game, "push")
	check(r[1] and int(r[3].header.revision) == 1, "push accepted (status %d)" % r[2])

	game.sync.list_remote()
	r = await _op(game, "list")
	check(r[1] and r[3].saves.any(func(h): return h.slot == slot), "slot listed on server")

	SaveManager.delete(slot)
	var pulled: Dictionary = await game.pull_save(slot)
	check(pulled.ok, "pull written locally: %s" % str(pulled.get("error", "")))
	var s := GameState.new(game.pack)
	var lr := SaveManager.load_into(s, slot)
	check(lr.ok and s.gold == 321, "pulled save loads with checksum intact")

	# Another device pushes r2; this device's r2 from base 1 must conflict.
	var other := SaveManager.read_envelope(slot)
	other.erase("ok")
	other.header.revision = 2
	game.sync.known_revisions[slot] = 1
	game.sync.push(slot, other)
	r = await _op(game, "push")
	check(r[1], "other device push r2")
	game.sync.known_revisions[slot] = 1
	game.state.gold = 999
	game.save_game(slot)
	var conflicts: Array = []
	game.sync.conflict.connect(func(sl, h): conflicts.append([sl, h]))
	game.push_save(slot)
	r = await _op(game, "push")
	check(r[2] == 409 and conflicts.size() == 1 and int(conflicts[0][1].revision) == 2, "stale push conflicts (status %d)" % r[2])
	check(SyncClient.reconcile(SaveManager.read_envelope(slot).header, conflicts[0][1], 1) == "conflict", "reconcile says conflict")

	check(game.force_push(slot, 2), "keep-local push started")
	r = await _op(game, "push")
	check(r[1] and int(r[3].header.revision) == 3, "keep-local stored as r3 (status %d)" % r[2])
	SaveManager.delete(slot)
	pulled = await game.pull_save(slot)
	var s2 := GameState.new(game.pack)
	check(pulled.ok and SaveManager.load_into(s2, slot).ok and s2.gold == 999, "server now holds the kept local save")

	game.sync.configure(server, "wrong-token-xxxxxxxxxxxx")
	game.sync.list_remote()
	r = await _op(game, "list")
	check(r[2] == 401, "wrong token rejected")
	game.sync.configure(server, token)
	game.sync.delete_remote(slot)
	r = await _op(game, "delete")
	check(r[1], "cleanup delete")

	print("RESULT ", "OK" if problems.is_empty() else "FAIL")
	quit(0 if problems.is_empty() else 1)
