extends Node
## Global session: loaded pack, run state, dice, narrative runner, rules wiki, sync client.

signal pack_loaded(pack: ContentPack)
signal game_started
signal toast(text: String)

const AUTOSAVE_SLOT := "autosave"

var pack: ContentPack
var pack_path := ""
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
	wiki = RulesWiki.load_default(pack)
	pack_loaded.emit(pack)
	return true


func new_game(seed_value: int = -1) -> void:
	state = GameState.new(pack)
	state.new_game()
	dice = Dice.new(seed_value)
	state.rng_seed = seed_value
	runner = SceneRunner.new(state, dice)
	game_started.emit()


func save_game(slot: String = AUTOSAVE_SLOT) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "尚未开始游戏"}
	if state.flags.get("_game_over", false):
		return {"ok": false, "error": "游戏已结束，无法存档"}
	var r := SaveManager.save(state, slot)
	toast.emit("已保存到%s" % Zh.slot(slot) if r.ok else "保存失败：%s" % r.error)
	return r


func load_game(slot: String = AUTOSAVE_SLOT) -> Dictionary:
	var s := GameState.new(pack)
	var r := SaveManager.load_into(s, slot)
	if not r.ok:
		toast.emit("读取失败：%s" % r.error)
		return r
	state = s
	dice = Dice.new(-1)
	runner = SceneRunner.new(state, dice)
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
