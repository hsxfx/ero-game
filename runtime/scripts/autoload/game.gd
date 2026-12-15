extends Node
## Global session: loaded pack, run state, dice, narrative runner, rules wiki, sync client.

signal pack_loaded(pack: ContentPack)
signal game_started
signal toast(text: String)

const AUTOSAVE_SLOT := "autosave"
const RISK_SLOT := "autosave_risk"

var pack: ContentPack
var pack_path := ""
## Pack the session first booted (the campaign start); continuing or loading moves `pack` on.
var start_pack_path := ""
var pack_warnings: Array = []
var load_errors: Array = []
var state: GameState
var dice: Dice
var runner: SceneRunner
var wiki: RulesWiki
var sync: SyncClient


func _ready() -> void:
	sync = SyncClient.new()
	sync.name = "SyncClient"
	add_child(sync)
	sync.load_config()


func _process(delta: float) -> void:
	if state != null:
		state.playtime_s += delta


func boot_pack(path: String = "") -> bool:
	var r := PackLoader.load_pack(path) if path != "" else PackLoader.load_first_available()
	if r.pack == null:
		load_errors = r.errors
		for t in r.get("tried", []):
			load_errors.append(t)
		push_error("Pack load failed: %s" % "; ".join(load_errors))
		return false
	pack = r.pack
	pack_path = r.get("path", path)
	pack_warnings = r.warnings
	if start_pack_path == "":
		start_pack_path = pack_path
	wiki = RulesWiki.load_default(pack)
	pack_loaded.emit(pack)
	return true


## Switches back to the campaign start pack (no-op when it is already loaded), for a new game.
func boot_start_pack() -> bool:
	if pack != null and pack_path == start_pack_path:
		return true
	return boot_pack(start_pack_path)


## Title campaign switch: boots this pack and records it as the campaign start.
func select_campaign(path: String) -> bool:
	if path == pack_path and pack != null:
		start_pack_path = pack_path
		return true
	if not boot_pack(path):
		return false
	start_pack_path = pack_path
	state = null
	runner = null
	return true


## Title default: the installed `role: main` campaign (暗红王座). Headless smoke still
## uses load_first_available so `--campaign-smoke` can chain 银枝.
func prefer_main_campaign() -> bool:
	var camps := PackLoader.list_campaigns(pack_path)
	if camps.is_empty() or str(camps[0].get("role", "")) != "main":
		return pack != null
	return select_campaign(str(camps[0].path))


func new_game(seed_value: int = -1) -> void:
	state = GameState.new(pack)
	state.new_game()
	var st := _settings()
	if st != null:
		state.difficulty = Difficulty.valid(st.difficulty)
	dice = Dice.new(seed_value)
	state.rng_seed = seed_value
	_make_runner()
	game_started.emit()


var _scene_snapshot := {}


## State at the start of each scene is kept in memory and written to RISK_SLOT the first time
## that scene reaches a risky node; loading it replays the whole scene from before it began.
func _watch_risk(r: SceneRunner) -> void:
	r.started.connect(func(_nid):
		_scene_snapshot = {} if state.flags.get("_game_over", false) else JSON.parse_string(JSON.stringify(SaveManager.make_envelope(state, RISK_SLOT, 0))))
	r.node_changed.connect(func(_view):
		if not _scene_snapshot.is_empty() and SceneRunner.is_risky(r.node):
			_write_risk_save())


func _write_risk_save() -> void:
	var env := _scene_snapshot
	_scene_snapshot = {}
	var prev := SaveManager.read_envelope(RISK_SLOT)
	env.header.revision = int(prev.get("header", {}).get("revision", 0)) + 1 if prev.get("ok", false) else 1
	if SaveManager.write_envelope(RISK_SLOT, env):
		toast.emit("已在危险前自动存档")


## The runner shares the global read log so skip-read-text works across runs.
func _make_runner() -> void:
	runner = SceneRunner.new(state, dice)
	_watch_risk(runner)
	var st := _settings()
	if st == null:
		return
	var pid: String = pack.id
	runner.read_log = st.read_set(pid)
	runner.node_changed.connect(func(v): st.mark_read(pid, str(v.get("id", ""))))
	runner.ended.connect(func(_r): st.save_read_log())


func _settings() -> Node:
	return get_node_or_null("/root/Settings") if is_inside_tree() else null  # zh-ok: autoload path


## Changes the current run's difficulty (settings screen); takes effect from the next check or fight.
func set_difficulty(id: String) -> void:
	if state != null:
		state.difficulty = Difficulty.valid(id)
		state.changed.emit()


func save_game(slot: String = AUTOSAVE_SLOT) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "尚未开始游戏"}
	if state.flags.get("_game_over", false):
		return {"ok": false, "error": "游戏已结束，无法存档"}
	var r := SaveManager.save(state, slot)
	toast.emit("已保存到%s" % Zh.slot(slot) if r.ok else "保存失败：%s" % r.error)
	return r


## Directories of the chapters that continue the current pack (empty at the end of the campaign).
func next_pack_paths() -> Array[String]:
	return PackLoader.next_packs(pack.id, pack_path) if pack != null else [] as Array[String]


## Moves the run into a following chapter's pack (default: the first of next_pack_paths()),
## carrying state over (GameState.carry_from). Returns {"ok", "error"?, "dropped_items",
## "dropped_party"}; the new chapter starts on its map.
func continue_campaign(path: String = "") -> Dictionary:
	if path == "":
		var nexts := next_pack_paths()
		path = nexts[0] if not nexts.is_empty() else ""
	if path == "" or state == null:
		return {"ok": false, "error": "没有下一章的内容包"}
	var prev := state
	if not boot_pack(path):
		return {"ok": false, "error": "下一章内容包载入失败"}
	state = GameState.new(pack)
	state.new_game()
	var r := state.carry_from(prev)
	r.ok = true
	dice = Dice.new(-1)
	_make_runner()
	game_started.emit()
	toast.emit("进入%s" % pack.title)
	return r


## A save from another chapter of the campaign switches to that chapter's pack first.
func _boot_pack_for(slot: String) -> String:
	var env := SaveManager.read_envelope(slot)
	if not env.get("ok", false) or pack == null:
		return ""
	var pid := str(env.header.get("pack_id", ""))
	if pid == pack.id:
		return ""
	var path := PackLoader.find_pack(pid, pack_path)
	if path == "":
		return "该存档属于未安装的内容包（%s）" % pid
	return "" if boot_pack(path) else "内容包 %s 载入失败" % pid


func load_game(slot: String = AUTOSAVE_SLOT) -> Dictionary:
	var err := _boot_pack_for(slot)
	if err != "":
		toast.emit("读取失败：%s" % err)
		return {"ok": false, "error": err}
	var s := GameState.new(pack)
	var r := SaveManager.load_into(s, slot)
	if not r.ok:
		toast.emit("读取失败：%s" % r.error)
		return r
	state = s
	dice = Dice.new(-1)
	_make_runner()
	game_started.emit()
	toast.emit("已读取%s%s" % [Zh.slot(slot), ("（%s）" % r.warning) if r.has("warning") else ""])
	return r


## Returns true when a push is in flight (SyncClient.completed will fire with op "push").
func push_save(slot: String = AUTOSAVE_SLOT) -> bool:
	var env := SaveManager.read_envelope(slot)
	if not env.ok:
		toast.emit("%s中没有可同步的存档" % Zh.slot(slot))
		return false
	if sync.push(slot, env) == ERR_UNCONFIGURED:
		toast.emit("尚未配置同步服务器")
		return false
	return true


## Conflict resolved in favour of this device: rebase the local save on the server revision.
func force_push(slot: String, server_revision: int) -> bool:
	var env := SaveManager.read_envelope(slot)
	if not env.ok:
		return false
	env.erase("ok")
	env.header.revision = maxi(int(env.header.revision), server_revision + 1)
	SaveManager.write_envelope(slot, env)
	sync.known_revisions[slot] = server_revision
	return push_save(slot)


## Downloads a slot from the server into the local slot file. Coroutine: returns {"ok", "error"?}.
func pull_save(slot: String) -> Dictionary:
	if sync.pull(slot) == ERR_UNCONFIGURED:
		return {"ok": false, "error": "尚未配置同步服务器"}
	var r: Array = []
	while r.is_empty() or r[0] != "pull":
		r = await sync.completed
	if not r[1]:
		return {"ok": false, "error": SyncClient.error_text(r[2])}
	var env := SyncClient.accept_pulled(slot, r[3])
	if env.has("error"):
		return {"ok": false, "error": env.error}
	if pack != null and str(env.header.get("pack_id", "")) != pack.id:
		return {"ok": false, "error": "云端存档属于其他内容包（%s）" % env.header.get("pack_id", "?")}
	if not SaveManager.write_envelope(slot, env):
		return {"ok": false, "error": "无法写入%s" % Zh.slot(slot)}
	sync.mark_synced(slot, int(env.header.revision))
	return {"ok": true}
