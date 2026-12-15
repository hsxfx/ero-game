class_name AudioResolver
extends RefCounted
## Resolves audio slot ids and scene hooks through a pack's `audio/audio_slots.json`
## (contract: docs/audio-slots.md, schema "ero-game.audio_slots/1"). Game data never names files.
##
## Slot id: <subject>.<type>[.<variant>], type in scene_bgm | combat_bgm | ui_sfx | intimate_ambience.
## Slot fallback: exact id -> bare id -> any usable slot of that subject and type -> the declared slot
## played as a procedural placeholder (AudioSynth). A slot that is declared nowhere resolves to "".
## Hooks map runtime moments (title, chapter map, node, background, combat, intimate, ui event) to
## slot ids. A pack that continues another (`start.carry.from_pack`) gets that pack's audio as
## `parent`: slots and hooks this pack can't satisfy resolve there. Never fails hard.

const SCHEMA := "ero-game.audio_slots/1"
const TYPES := ["scene_bgm", "combat_bgm", "ui_sfx", "intimate_ambience"]
const STATUSES := ["needed", "candidate", "selected"]
const HOOKS := ["title", "map", "node", "background", "combat", "intimate", "ui"]
const UI_EVENTS := ["click", "dice", "victory", "defeat", "advance", "intermission", "shop", "coin", "hit", "miss", "transition"]
## Licenses a shipped file may carry. Anything else (including "unknown") is rejected:
## the pack never ships tracks it has no right to redistribute.
const LICENSES := ["CC0-1.0", "CC-BY-4.0", "CC-BY-3.0", "OGA-BY-3.0", "original"]
const ATTRIBUTION_LICENSES := ["CC-BY-4.0", "CC-BY-3.0", "OGA-BY-3.0"]
const FILE_EXTS := ["ogg", "mp3"]
## Placeholder recipe per type when a slot declares none.
const DEFAULT_PLACEHOLDER := {
	"scene_bgm": {"preset": "pad", "root_hz": 196.0, "mode": "major", "seconds": 8.0},
	"combat_bgm": {"preset": "pulse", "root_hz": 110.0, "mode": "minor", "bpm": 120, "seconds": 8.0},
	"intimate_ambience": {"preset": "warm_bed", "root_hz": 130.81, "seconds": 8.0},
	"ui_sfx": {"preset": "blip", "root_hz": 880.0},
}

var audio_dir := ""
var manifest := {}
var slots := {}
var hooks: Array = []
var errors: Array[String] = []
var warnings: Array[String] = []
var parent: AudioResolver = null
var _stream_cache := {}


static func load_dir(pack_dir: String) -> AudioResolver:
	var r := AudioResolver.new()
	r.audio_dir = pack_dir.path_join("audio")
	var p := r.audio_dir.path_join("audio_slots.json")
	if not FileAccess.file_exists(p):
		return r
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if typeof(j) != TYPE_DICTIONARY:
		r.errors.append("audio_slots.json: invalid JSON")
		return r
	r.load_manifest(j)
	return r


static func parse_id(slot_id: String) -> Dictionary:
	var parts := slot_id.split(".")
	if parts.size() < 2:
		return {}
	return {"subject": parts[0], "type": parts[1], "variant": ".".join(parts.slice(2)) if parts.size() > 2 else ""}


func load_manifest(m: Dictionary) -> void:
	manifest = m
	if str(m.get("schema", "")) != SCHEMA:
		errors.append("audio_slots.json: schema must be %s" % SCHEMA)
	for s in m.get("slots", []):
		var sid := str(s.get("id", ""))
		if sid == "":
			errors.append("audio_slots.json: slot without id")
			continue
		if slots.has(sid):
			errors.append("audio_slots.json: duplicate slot %s" % sid)
		var t := str(s.get("type", ""))
		if not t in TYPES:
			errors.append("audio_slots.json: %s type %s not in %s" % [sid, t, TYPES])
		elif parse_id(sid).get("type", "") != t:
			errors.append("audio_slots.json: %s id does not match type %s" % [sid, t])
		var st := str(s.get("status", "needed"))
		if not st in STATUSES:
			errors.append("audio_slots.json: %s bad status %s" % [sid, st])
		var file := str(s.get("file", ""))
		if st == "selected" and file == "":
			errors.append("audio_slots.json: %s selected without file" % sid)
		if file != "":
			if not file.get_extension().to_lower() in FILE_EXTS:
				errors.append("audio_slots.json: %s file must be one of %s" % [sid, FILE_EXTS])
			_check_license(sid, s.get("license", {}))
		slots[sid] = s
	for h in m.get("hooks", []):
		var on := str(h.get("on", ""))
		if not on in HOOKS:
			errors.append("audio_slots.json: hook on %s not in %s" % [on, HOOKS])
			continue
		if on == "ui" and not str(h.get("event", "")) in UI_EVENTS:
			errors.append("audio_slots.json: ui hook event %s not in %s" % [h.get("event", ""), UI_EVENTS])
		if str(h.get("slot", "")) == "":
			errors.append("audio_slots.json: %s hook without slot" % on)
		hooks.append(h)


func _check_license(sid: String, lic: Variant) -> void:
	if typeof(lic) != TYPE_DICTIONARY or lic.is_empty():
		errors.append("audio_slots.json: %s has a file but no license" % sid)
		return
	var spdx := str(lic.get("spdx", ""))
	if not spdx in LICENSES:
		errors.append("audio_slots.json: %s license %s not in %s" % [sid, spdx, LICENSES])
	if str(lic.get("author", "")) == "":
		errors.append("audio_slots.json: %s license needs author" % sid)
	if spdx != "original" and str(lic.get("source_url", "")) == "":
		errors.append("audio_slots.json: %s license %s needs source_url" % [sid, spdx])


func has_manifest() -> bool:
	return not manifest.is_empty() or (parent != null and parent.has_manifest())


func _usable(s: Dictionary) -> bool:
	return str(s.get("status", "needed")) != "needed" and str(s.get("file", "")) != "" and ArtResolver.media_exists(audio_dir.path_join(str(s.file)))


func _own_slot(slot_id: String) -> Dictionary:
	var exact: Dictionary = slots.get(slot_id, {})
	if not exact.is_empty() and _usable(exact):
		return exact
	var id := parse_id(slot_id)
	if id.is_empty():
		return exact
	var bare: Dictionary = slots.get("%s.%s" % [id.subject, id.type], {})
	if not bare.is_empty() and _usable(bare):
		return bare
	var same: Array = slots.values().filter(func(s): return str(s.get("subject", "")) == id.subject and str(s.get("type", "")) == id.type)
	same.sort_custom(func(a, b): return str(a.id) < str(b.id))
	for s in same:
		if _usable(s):
			return s
	if not exact.is_empty():
		return exact
	if not bare.is_empty():
		return bare
	return same[0] if not same.is_empty() else {}


## Returns {"id", "slot", "path" ("" when it plays as a placeholder), "source": "file" | "placeholder" | ""}.
## A real file anywhere in the chain beats a placeholder; an undeclared id gives source "".
func resolve(slot_id: String) -> Dictionary:
	var out := {"id": slot_id, "slot": {}, "path": "", "source": "", "owner": self}
	var s := _own_slot(slot_id)
	if not s.is_empty() and _usable(s):
		out.slot = s
		out.path = audio_dir.path_join(str(s.file))
		out.source = "file"
		return out
	if parent != null:
		var inherited := parent.resolve(slot_id)
		if inherited.source == "file" or (s.is_empty() and inherited.source != ""):
			return inherited
	if not s.is_empty():
		out.slot = s
		out.source = "placeholder"
	return out


func declares(slot_id: String) -> bool:
	return not _own_slot(slot_id).is_empty() or (parent != null and parent.declares(slot_id))


## Player-visible zh-CN name of the slot that would play ("" when undeclared).
func label(slot_id: String) -> String:
	return str(resolve(slot_id).slot.get("label", ""))


# --- hooks -------------------------------------------------------------------------------------

func _first(pred: Callable) -> String:
	for h in hooks:
		if pred.call(h):
			return str(h.slot)
	return ""


func title_music() -> String:
	var own := _first(func(h): return h.on == "title")
	return own if own != "" or parent == null else parent.title_music()


func map_music(chapter_id: String) -> String:
	var own := _first(func(h): return h.on == "map" and str(h.get("chapter", chapter_id)) == chapter_id)
	return own if own != "" or parent == null else parent.map_music(chapter_id)


## Combat track: a hook naming the encounter wins over the pack's default combat hook.
func combat_music(encounter_id: String) -> String:
	var own := _first(func(h): return h.on == "combat" and str(h.get("encounter", "")) == encounter_id)
	if own == "":
		own = _first(func(h): return h.on == "combat" and not h.has("encounter"))
	return own if own != "" or parent == null else parent.combat_music(encounter_id)


func ui_sfx(event: String) -> String:
	var own := _first(func(h): return h.on == "ui" and str(h.get("event", "")) == event)
	return own if own != "" or parent == null else parent.ui_sfx(event)


## Music for a story node: exact node hook, then the longest matching node `prefix`, then the
## longest `background` hook that prefixes the node background ("" = keep what is playing).
func node_music(node_id: String, background: String) -> String:
	var own := _first(func(h): return h.on == "node" and node_id in h.get("nodes", []))
	if own == "":
		own = _longest("node", "prefix", node_id)
	if own == "" and background != "":
		own = _longest("background", "background", background)
	return own if own != "" or parent == null else parent.node_music(node_id, background)


## Ambience bed for a story node: intimate hooks apply to intimate nodes (a hook may list
## `nodes`; one without is the pack default). Non-intimate nodes only match hooks that list them.
func node_ambience(node_id: String, node_type: String) -> String:
	var own := _first(func(h): return h.on == "intimate" and node_id in h.get("nodes", []))
	if own == "" and node_type == "intimate":
		own = _first(func(h): return h.on == "intimate" and not h.has("nodes"))
	return own if own != "" or parent == null else parent.node_ambience(node_id, node_type)


func _longest(on: String, key: String, value: String) -> String:
	var best := ""
	var best_len := -1
	for h in hooks:
		if h.on != on or not h.has(key):
			continue
		var p := str(h[key])
		if p != "" and value.begins_with(p) and p.length() > best_len:
			best = str(h.slot)
			best_len = p.length()
	return best


## Every slot id referenced by a hook (own hooks only), for validation and tooling.
func hook_slot_ids() -> Array:
	var out: Array = []
	for h in hooks:
		if not str(h.get("slot", "")) in out:
			out.append(str(h.get("slot", "")))
	return out


# --- streams -----------------------------------------------------------------------------------

## Loads (and caches) the stream for a slot id: the file when usable, else a procedural
## placeholder from the slot's `placeholder` recipe. Null when the id is declared nowhere.
func stream(slot_id: String) -> AudioStream:
	var r := resolve(slot_id)
	var owner: AudioResolver = r.owner
	if owner != self:
		return owner.stream(slot_id)
	if _stream_cache.has(slot_id):
		return _stream_cache[slot_id]
	var st: AudioStream = null
	if r.source == "file":
		st = _load_file(str(r.path))
		if st == null:
			warnings.append("audio_slots.json: %s file failed to load, using placeholder" % slot_id)
	if st == null and r.source != "":
		st = AudioSynth.render(placeholder_recipe(r.slot), str(r.slot.get("id", slot_id)))
	if st != null:
		_apply_loop(st, r.slot)
	_stream_cache[slot_id] = st
	return st


## Drops cached streams, including placeholders rendered before a resource pack was mounted.
func clear_cache() -> void:
	_stream_cache.clear()


static func placeholder_recipe(slot: Dictionary) -> Dictionary:
	var rec: Dictionary = DEFAULT_PLACEHOLDER.get(str(slot.get("type", "")), {"preset": "silence"}).duplicate()
	rec.merge(slot.get("placeholder", {}), true)
	return rec


static func loops(slot: Dictionary) -> bool:
	return bool(slot.get("loop", str(slot.get("type", "")) != "ui_sfx"))


func _apply_loop(st: AudioStream, slot: Dictionary) -> void:
	var lp := loops(slot)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = lp
	elif st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = lp
	elif st is AudioStreamWAV and not lp:
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED


static func _load_file(path: String) -> AudioStream:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res = load(path)
		if res is AudioStream:
			return res
	match path.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.is_empty():
				return null
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			return mp3
	return null
