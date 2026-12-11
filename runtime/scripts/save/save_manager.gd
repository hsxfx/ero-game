class_name SaveManager
extends RefCounted
## Local JSON saves under user://saves/. Each save carries a header (for slot lists and
## sync), the GameState payload, a SHA-256 checksum, and a monotonically increasing
## revision used by SyncClient for optimistic concurrency.

const ENVELOPE_FORMAT := 1

static var save_dir := "user://saves"
const MANUAL_SLOTS := ["slot1", "slot2", "slot3", "slot4", "slot5", "slot6"]
## `autosave` after every scene; `autosave_risk` holds the state from just before the last scene
## that reached a check, moral die or fight, so a bad roll or a lost battle can be retried.
const AUTO_SLOTS := ["autosave", "autosave_risk"]
const PLAYER_SLOTS := ["autosave", "autosave_risk", "slot1", "slot2", "slot3", "slot4", "slot5", "slot6"]


static func slot_path(slot: String) -> String:
	return save_dir.path_join("%s.json" % slot.validate_filename())


static func checksum(data: Dictionary) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	# Round-trip first so in-memory ints and parsed floats hash identically.
	var normalized: Variant = JSON.parse_string(JSON.stringify(data))
	ctx.update(JSON.stringify(normalized, "", true).to_utf8_buffer())
	return ctx.finish().hex_encode()


static func make_envelope(state: GameState, slot: String, revision: int) -> Dictionary:
	var data := state.to_save()
	var pc := state.pc()
	return {
		"envelope_format": ENVELOPE_FORMAT,
		"header": {
			"slot": slot, "revision": revision, "saved_at": int(Time.get_unix_time_from_system()),
			"pack_id": state.pack.id, "pack_version": state.pack.version,
			"pc_name": pc.name if pc else "", "pc_level": pc.level if pc else 1,
			"chapter": state.pack.chapter(state.chapter_id).get("title", state.chapter_id),
			"playtime_s": int(state.playtime_s),
		},
		"data": data,
		"checksum": checksum(data),
	}


static func save(state: GameState, slot: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var prev := read_envelope(slot)
	var rev := int(prev.get("header", {}).get("revision", 0)) + 1 if prev.get("ok", false) else 1
	var env := make_envelope(state, slot, rev)
	if not write_envelope(slot, env):
		return {"ok": false, "error": "无法写入%s" % Zh.slot(slot)}
	return {"ok": true, "envelope": env}


static func write_envelope(slot: String, env: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var tmp := slot_path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(env, "  "))
	f.close()
	return DirAccess.rename_absolute(tmp, slot_path(slot)) == OK


static func read_envelope(slot: String) -> Dictionary:
	var p := slot_path(slot)
	if not FileAccess.file_exists(p):
		return {"ok": false, "error": "%s中没有存档" % Zh.slot(slot)}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "%s已损坏" % Zh.slot(slot)}
	var env: Dictionary = j.data
	env.ok = true
	return env


static func verify(env: Dictionary) -> String:
	if not env.has("data") or not env.has("checksum"):
		return "存档格式错误"
	if checksum(env.data) != str(env.checksum):
		return "存档校验失败（文件被改动）"
	return ""


## Loads into `state` (whose pack must already be loaded). Returns {"ok", "error"?, "warning"?}.
static func load_into(state: GameState, slot: String) -> Dictionary:
	var env := read_envelope(slot)
	if not env.ok:
		return env
	return apply_envelope(state, env)


static func apply_envelope(state: GameState, env: Dictionary) -> Dictionary:
	var err := verify(env)
	if err != "":
		return {"ok": false, "error": err}
	var h: Dictionary = env.get("header", {})
	if str(h.get("pack_id", "")) != state.pack.id:
		return {"ok": false, "error": "该存档属于其他内容包，当前内容包为《%s》" % state.pack.title}
	state.load_save(env.data)
	var out := {"ok": true}
	if str(h.get("pack_version", "")) != state.pack.version:
		out.warning = "存档来自内容包版本 %s，当前版本 %s" % [h.get("pack_version", "?"), state.pack.version]
	return out


static func list_slots() -> Array:
	var out: Array = []
	var d := DirAccess.open(save_dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.get_extension() != "json":
			continue
		var env := read_envelope(f.get_basename())
		if env.ok:
			out.append(env.header)
	out.sort_custom(func(a, b): return int(a.get("saved_at", 0)) > int(b.get("saved_at", 0)))
	return out


## Player-facing slot with the newest save ("" when there is none), for 继续.
static func latest_slot() -> String:
	for h in list_slots():
		if str(h.get("slot", "")) in PLAYER_SLOTS:
			return str(h.slot)
	return ""


static func delete(slot: String) -> void:
	DirAccess.remove_absolute(slot_path(slot))
