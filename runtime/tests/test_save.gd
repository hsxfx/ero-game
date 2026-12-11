extends "res://tests/test_base.gd"


func _with_tmp_dir(f: Callable) -> void:
	var old := SaveManager.save_dir
	SaveManager.save_dir = "user://test_saves_%d" % Time.get_ticks_usec()
	f.call()
	if DirAccess.dir_exists_absolute(SaveManager.save_dir):
		for file in DirAccess.get_files_at(SaveManager.save_dir):
			DirAccess.remove_absolute(SaveManager.save_dir.path_join(file))
		DirAccess.remove_absolute(SaveManager.save_dir)
	SaveManager.save_dir = old


func test_round_trip() -> void:
	_with_tmp_dir(func():
		var ctx := new_state(1)
		var s: GameState = ctx[0]
		s.recruit("lyra")
		s.set_mode("lyra", "defend")
		s.pc().charm = 33
		s.pc().stamina = 4
		s.pc().add_modifier({"id": "afterglow", "key": "skill.persuasion", "value": 2, "duration": "long_rest"})
		s.flags["met_faelwen"] = true
		s.relationships["lyra"] = 7
		s.map_position = Vector2(100, 200)
		var r := SaveManager.save(s, "slot1")
		ok(r.ok, "saved")
		eq(r.envelope.header.revision, 1, "rev 1")
		eq(SaveManager.save(s, "slot1").envelope.header.revision, 2, "rev increments")
		var s2 := GameState.new(s.pack)
		var lr := SaveManager.load_into(s2, "slot1")
		ok(lr.ok, "loaded: %s" % str(lr))
		eq(s2.party_ids, ["pc_rowan", "lyra"], "party")
		eq(s2.companion_modes.lyra, "defend", "mode")
		eq(s2.pc().charm, 33, "charm")
		eq(s2.pc().stamina, 4, "stamina")
		eq(RulesChecks.check_bonus(s2.pc(), "cha", "persuasion").total, 2 + 2 + 1 + 2, "modifier restored")
		eq(s2.creature("lyra").faction, "party", "companion faction restored")
		eq(s2.map_position, Vector2(100, 200), "position")
		eq(SaveManager.list_slots().size(), 1, "one slot listed"))


func test_tamper_detected() -> void:
	_with_tmp_dir(func():
		var ctx := new_state(1)
		var s: GameState = ctx[0]
		SaveManager.save(s, "t")
		var env := SaveManager.read_envelope("t")
		env.data.gold = 99999
		SaveManager.write_envelope("t", env)
		var r := SaveManager.load_into(GameState.new(s.pack), "t")
		ok(not r.ok and r.error == "存档校验失败（文件被改动）", "tamper detected"))


func test_wrong_pack_rejected() -> void:
	_with_tmp_dir(func():
		var ctx := new_state(1)
		var s: GameState = ctx[0]
		var env := SaveManager.make_envelope(s, "x", 1)
		env.header.pack_id = "other"
		ok(not SaveManager.apply_envelope(GameState.new(s.pack), env).ok, "other pack rejected"))


func test_sync_reconcile() -> void:
	eq(SyncClient.reconcile({"revision": 3}, {}, 0), "push", "no server copy")
	eq(SyncClient.reconcile({}, {"revision": 2}, 0), "pull", "no local copy")
	eq(SyncClient.reconcile({"revision": 4}, {"revision": 3}, 3), "push", "local ahead")
	eq(SyncClient.reconcile({"revision": 3}, {"revision": 5}, 3), "pull", "server ahead")
	eq(SyncClient.reconcile({"revision": 4}, {"revision": 5}, 3), "conflict", "both moved")
	eq(SyncClient.reconcile({"revision": 3}, {"revision": 3}, 3), "noop", "in sync")


func test_sync_unconfigured() -> void:
	var c := SyncClient.new()
	var got := []
	c.completed.connect(func(op, okk, _code, _b): got.append([op, okk]))
	eq(c.push("s", {}), ERR_UNCONFIGURED, "unconfigured push")
	eq(got, [["push", false]], "completed emitted")
	c.configure("http://localhost:8787/", "tok", "dev1")
	eq(c.url("/saves/a"), "http://localhost:8787/v1/saves/a", "url join")
	ok(c.headers().has("Authorization: Bearer tok"), "auth header")
	c.free()


func test_sync_config_persists() -> void:
	var old := SyncClient.config_path
	SyncClient.config_path = "user://test_sync_%d.cfg" % Time.get_ticks_usec()
	var a := SyncClient.new()
	a.configure(" http://10.0.0.2:8787/ ", " secret-token ")
	a.known_revisions = {"slot1": 4}
	a.save_config()
	var b := SyncClient.new()
	b.load_config()
	eq(b.base_url, "http://10.0.0.2:8787", "url trimmed and kept")
	eq(b.token, "secret-token", "token kept")
	eq(b.device_id, a.device_id, "device id stable")
	eq(b.device_id.length(), 16, "random device id")
	eq(int(b.known_revisions.slot1), 4, "revisions kept")
	DirAccess.remove_absolute(SyncClient.config_path)
	SyncClient.config_path = old
	a.free()
	b.free()


func test_sync_accept_pulled() -> void:
	var ctx := new_state(1)
	var env := SaveManager.make_envelope(ctx[0], "slot1", 5)
	var wire: Dictionary = JSON.parse_string(JSON.stringify(env))
	wire.base_revision = 4
	var got := SyncClient.accept_pulled("slot1", wire)
	ok(not got.has("error"), "valid pull accepted: %s" % str(got.get("error", "")))
	ok(not got.has("base_revision"), "base_revision stripped")
	ok(SyncClient.accept_pulled("autosave", wire).has("error"), "slot mismatch rejected")
	wire.data.gold = 4242
	eq(SyncClient.accept_pulled("slot1", wire).get("error", ""), "存档校验失败（文件被改动）", "tampered pull rejected")
	ok(SyncClient.accept_pulled("slot1", "nope").has("error"), "garbage rejected")
	eq(SyncClient.error_text(401), "访问令牌不正确。", "auth error text")


func test_risky_nodes() -> void:
	ok(SceneRunner.is_risky({"type": "check"}), "check")
	ok(SceneRunner.is_risky({"type": "moral"}), "moral die")
	ok(SceneRunner.is_risky({"type": "combat"}), "combat")
	ok(SceneRunner.is_risky({"type": "dialogue", "choices": [{"text": "a"}, {"text": "b", "check": {"skill": "persuasion", "dc": 12}}]}), "dialogue with a checked choice")
	ok(not SceneRunner.is_risky({"type": "dialogue", "choices": [{"text": "a"}]}), "plain dialogue")
	ok(not SceneRunner.is_risky({"type": "rest"}), "rest")


## The risk save holds the state from before the scene started, written only once it turns risky.
func test_autosave_before_risky_beat() -> void:
	_with_tmp_dir(func():
		var ctx := new_state(1)
		var g: Node = load("res://scripts/autoload/game.gd").new()
		g.pack = ctx[0].pack
		g.new_game(1)
		g.state.gold = 777
		var path := SaveManager.slot_path(g.RISK_SLOT)
		g.runner.start("board")
		ok(FileAccess.file_exists(path), "risk save written on reaching the check")
		g.state.gold = 1
		var s2 := GameState.new(g.pack)
		ok(SaveManager.load_into(s2, g.RISK_SLOT).ok, "risk save loads")
		eq(s2.gold, 777, "holds the state from before the scene")
		var rev := int(SaveManager.read_envelope(g.RISK_SLOT).header.revision)
		g.runner.start("board")
		eq(int(SaveManager.read_envelope(g.RISK_SLOT).header.revision), rev + 1, "next risky scene bumps the revision")
		eq(SaveManager.latest_slot(), g.RISK_SLOT, "newest player slot")
		g.free())


func test_latest_slot_ignores_internal_saves() -> void:
	_with_tmp_dir(func():
		eq(SaveManager.latest_slot(), "", "no saves")
		var s: GameState = new_state(1)[0]
		SaveManager.save(s, "slot3")
		SaveManager.save(s, "smoke")
		eq(SaveManager.latest_slot(), "slot3", "manual slot found, smoke slot ignored"))
