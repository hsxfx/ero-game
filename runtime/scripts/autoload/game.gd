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
		return {"ok": false, "error": "no game"}
	if state.flags.get("_game_over", false):
		return {"ok": false, "error": "game over"}
	var r := SaveManager.save(state, slot)
	toast.emit("Saved to %s" % slot if r.ok else "Save failed: %s" % r.error)
	return r


func load_game(slot: String = AUTOSAVE_SLOT) -> Dictionary:
	var s := GameState.new(pack)
	var r := SaveManager.load_into(s, slot)
	if not r.ok:
		toast.emit("Load failed: %s" % r.error)
		return r
	state = s
	dice = Dice.new(-1)
	runner = SceneRunner.new(state, dice)
	game_started.emit()
	toast.emit("Loaded %s%s" % [slot, (" (%s)" % r.warning) if r.has("warning") else ""])
	return r


func push_save(slot: String = AUTOSAVE_SLOT) -> void:
	var env := SaveManager.read_envelope(slot)
	if not env.ok:
		toast.emit("Nothing to sync in %s" % slot)
		return
	if sync.push(slot, env) == ERR_UNCONFIGURED:
		toast.emit("Sync server not configured (see docs/runtime/save-sync-api.md)")
