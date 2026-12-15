extends Node
## Audio mixer (autoload `AudioBus`): Music / Ambience / SFX buses, a cross-fading music pair,
## an ambience bed, a small SFX pool and the player's volume settings (user://audio_settings.cfg).
## Scene code reports moments (title, map, node, combat); the pack's AudioResolver hooks pick
## the slots. UI/combat SFX use `runtime/audio/sfx/` (Kenney CC0) unless a pack selected a file.
## Missing music files play procedural placeholders. Settings UI: SettingsPanel (音频 section).

signal settings_changed
signal track_changed(channel: String, slot_id: String)

const SETTINGS_PATH := "user://audio_settings.cfg"
const BUS_MUSIC := "Music"  # zh-ok: bus / node name
const BUS_AMBIENCE := "Ambience"  # zh-ok: bus / node name
const BUS_SFX := "SFX"  # zh-ok: bus / node name
const FADE := 1.2
## Music drops by this much while an intimate ambience bed plays over it.
const DUCK_DB := -9.0
const SFX_VOICES := 8
const CATALOG_PATH := "res://audio/sfx/catalog.json"
const CATALOG_DIR := "res://audio/sfx"
const CUES_PATH := "res://audio/sfx/cues.json"

var music_volume := 0.8
var sfx_volume := 0.8
var muted := false
var audio: AudioResolver = null
## Currently requested slot per channel ("" = silent).
var current := {"music": "", "ambience": ""}
## Every slot started this session, in order (tests and the smoke run read it).
var history: Array = []
## UI/combat SFX events this session (catalog or pack). Smoke audio ignores these.
var sfx_history: Array = []
var _catalog := {}
var _catalog_streams := {}
var _cues: Array = []
var _cue_skip: Array = []
var _cue_last := {}

var _music: Array[AudioStreamPlayer] = []
var _active := 0
var _ambience: AudioStreamPlayer
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_next := 0
var _scene_music := ""
var _in_combat := false
var _tweens := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	for i in 2:
		var p := _player(BUS_MUSIC, "Music%d" % i)  # zh-ok: bus / node name
		_music.append(p)
	_ambience = _player(BUS_AMBIENCE, "Ambience")  # zh-ok: bus / node name
	for i in SFX_VOICES:
		_sfx.append(_player(BUS_SFX, "Sfx%d" % i))  # zh-ok: bus / node name
	_load_catalog()
	_load_cues()
	load_settings()


func _player(bus: String, node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus
	add_child(p)
	return p


static func ensure_buses() -> void:
	for b in [BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	AudioServer.set_bus_send(AudioServer.get_bus_index(BUS_MUSIC), "Master")  # zh-ok: bus / node name
	AudioServer.set_bus_send(AudioServer.get_bus_index(BUS_AMBIENCE), BUS_MUSIC)
	AudioServer.set_bus_send(AudioServer.get_bus_index(BUS_SFX), "Master")  # zh-ok: bus / node name


# --- settings ----------------------------------------------------------------------------------

func load_settings(path: String = SETTINGS_PATH) -> void:
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		music_volume = clampf(float(cf.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cf.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
		muted = bool(cf.get_value("audio", "muted", muted))
	apply_settings()


func save_settings(path: String = SETTINGS_PATH) -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "muted", muted)
	cf.save(path)


static func to_db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)


func apply_settings() -> void:
	ensure_buses()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS_MUSIC), to_db(music_volume))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS_SFX), to_db(sfx_volume))
	AudioServer.set_bus_mute(0, muted)
	settings_changed.emit()


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	apply_settings()
	save_settings()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	apply_settings()
	save_settings()


func set_muted(m: bool) -> void:
	muted = m
	apply_settings()
	save_settings()


# --- playback ----------------------------------------------------------------------------------

func bind(resolver: AudioResolver) -> void:
	audio = resolver
	stop_all()


func stop_all() -> void:
	for p in _music + [_ambience]:
		p.stop()
	current = {"music": "", "ambience": ""}
	_scene_music = ""
	_in_combat = false


## Players only run inside the scene tree; out of it (unit tests) cues are still tracked.
## Headless CI has no audible device; skip the mixer so smoke tests stay quiet.
func _play(p: AudioStreamPlayer) -> void:
	if p.is_inside_tree() and DisplayServer.get_name() != "headless":
		p.play()


func _load_catalog() -> void:
	_catalog.clear()
	_catalog_streams.clear()
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if typeof(j) != TYPE_DICTIONARY:
		return
	var events: Variant = j.get("events", {})
	if typeof(events) == TYPE_DICTIONARY:
		_catalog = events


func catalog_events() -> Array:
	return _catalog.keys()


func catalog_stream(event: String) -> AudioStream:
	if _catalog_streams.has(event):
		return _catalog_streams[event]
	var rec: Variant = _catalog.get(event, {})
	if typeof(rec) != TYPE_DICTIONARY:
		return null
	var st: AudioStream = null
	var file := str(rec.get("file", ""))
	if file != "":
		st = AudioResolver._load_file(CATALOG_DIR.path_join(file))
	if st == null and rec.has("synth"):
		st = AudioSynth.render(rec.synth, "catalog|" + event)
		if st is AudioStreamWAV:
			(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	_catalog_streams[event] = st
	return st


func _load_cues() -> void:
	_cues.clear()
	_cue_skip.clear()
	_cue_last.clear()
	if not FileAccess.file_exists(CUES_PATH):
		return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(CUES_PATH))
	if typeof(j) != TYPE_DICTIONARY:
		return
	_cue_skip = j.get("skip_if", [])
	_cues = j.get("cues", [])


## Play catalog SFX named in 《暗红王座》 stage directions / 音效提示. Appendix dumps skipped.
func scan_script_cues(text: String) -> void:
	if text == "" or _cues.is_empty():
		return
	for skip in _cue_skip:
		if text.contains(str(skip)):
			return
	var now := Time.get_ticks_msec() * 0.001
	for cue in _cues:
		if typeof(cue) != TYPE_DICTIONARY:
			continue
		var event := str(cue.get("event", ""))
		if event == "":
			continue
		var hit := false
		for needle in cue.get("need", []):
			if text.contains(str(needle)):
				hit = true
				break
		if not hit:
			continue
		var cd := float(cue.get("cooldown_s", 6.0))
		if now - float(_cue_last.get(event, -1.0e9)) < cd:
			continue
		_cue_last[event] = now
		sfx(event)


func _play_sfx_stream(st: AudioStream, volume_db: float) -> void:
	if st == null or _sfx.is_empty():
		return
	var p := _sfx[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx.size()
	p.stream = st
	p.volume_db = volume_db
	_play(p)


func _slot_db(slot_id: String) -> float:
	return float(audio.resolve(slot_id).slot.get("volume_db", 0.0)) if audio != null else 0.0


func _fade(p: AudioStreamPlayer, to_db_value: float, secs: float, stop_after: bool = false) -> void:
	if _tweens.has(p) and _tweens[p].is_valid():
		_tweens[p].kill()
	if not is_inside_tree() or secs <= 0.0:
		p.volume_db = to_db_value
		if stop_after:
			p.stop()
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", to_db_value, secs)
	if stop_after:
		tw.tween_callback(p.stop)
	_tweens[p] = tw


func _music_target_db() -> float:
	return _slot_db(current.music) + (DUCK_DB if current.ambience != "" else 0.0)


## Cross-fades to a music slot; the same slot keeps playing. "" fades music out.
func play_music(slot_id: String, fade: float = FADE) -> void:
	if slot_id == current.music:
		return
	var old := _music[_active]
	current.music = slot_id
	_fade(old, -60.0, fade, true)
	if slot_id == "" or audio == null:
		return
	var st := audio.stream(slot_id)
	if st == null:
		push_warning("audio: no stream for music slot %s" % slot_id)
		current.music = ""
		return
	_active = 1 - _active
	var p := _music[_active]
	p.stream = st
	p.volume_db = -60.0
	_play(p)
	_fade(p, _music_target_db(), fade)
	history.append(slot_id)
	track_changed.emit("music", slot_id)


func play_ambience(slot_id: String, fade: float = FADE) -> void:
	if slot_id == current.ambience:
		return
	if slot_id == "" or audio == null:
		stop_ambience(fade)
		return
	var st := audio.stream(slot_id)
	if st == null:
		push_warning("audio: no stream for ambience slot %s" % slot_id)
		return
	current.ambience = slot_id
	_ambience.stream = st
	_ambience.volume_db = -60.0
	_play(_ambience)
	_fade(_ambience, _slot_db(slot_id), fade)
	_fade(_music[_active], _music_target_db(), fade)
	history.append(slot_id)
	track_changed.emit("ambience", slot_id)


func stop_ambience(fade: float = FADE) -> void:
	if current.ambience == "":
		return
	current.ambience = ""
	_fade(_ambience, -60.0, fade, true)
	_fade(_music[_active], _music_target_db(), fade)
	track_changed.emit("ambience", "")


func play_sfx_slot(slot_id: String) -> void:
	if audio == null or slot_id == "":
		return
	var st := audio.stream(slot_id)
	if st == null:
		return
	_play_sfx_stream(st, _slot_db(slot_id))


func play_catalog(event: String) -> bool:
	var rec: Variant = _catalog.get(event, {})
	if typeof(rec) != TYPE_DICTIONARY:
		return false
	var st := catalog_stream(event)
	if st == null:
		return false
	_play_sfx_stream(st, float(rec.get("volume_db", 0.0)))
	return true


## UI/combat sound: pack file (if selected) beats the runtime Kenney catalog, which beats a
## pack placeholder synth. Works with no pack bound (title, crimson ADV). Headless: recorded only.
func sfx(event: String) -> void:
	if event == "":
		return
	sfx_history.append(event)
	var slot_id := audio.ui_sfx(event) if audio != null else ""
	if slot_id != "" and audio.resolve(slot_id).source == "file":
		play_sfx_slot(slot_id)
		return
	if play_catalog(event):
		return
	if slot_id != "":
		play_sfx_slot(slot_id)


# --- scene moments -----------------------------------------------------------------------------

func on_title() -> void:
	if audio == null:
		return
	stop_ambience()
	_in_combat = false
	play_music(audio.title_music())


func on_map(chapter_id: String) -> void:
	if audio == null:
		return
	stop_ambience()
	_in_combat = false
	var m := audio.map_music(chapter_id)
	if m != "":
		_scene_music = m
	play_music(_scene_music)


## A story node was entered (SceneRunner.view()). Combat nodes are handled by on_combat.
func on_node(view: Dictionary) -> void:
	scan_script_cues(str(view.get("text", "")))
	if audio == null or str(view.get("type", "")) == "combat":
		return
	var m := audio.node_music(str(view.get("id", "")), str(view.get("background", "")))
	if m != "":
		_scene_music = m
	if m != "" or _in_combat:
		_in_combat = false
		play_music(_scene_music)
	play_ambience(audio.node_ambience(str(view.get("id", "")), str(view.get("type", ""))))


func on_combat(encounter_id: String) -> void:
	if audio == null:
		return
	stop_ambience(0.3)
	var m := audio.combat_music(encounter_id)
	if m != "":
		_in_combat = true
		play_music(m, 0.4)


func on_combat_end(outcome: String) -> void:
	sfx("victory" if outcome == "victory" else "defeat")


## Player-visible "now playing" line for the settings panel.
func now_playing() -> String:
	if audio == null or (current.music == "" and current.ambience == ""):
		return "当前没有播放"
	var parts: Array = []
	for ch in ["music", "ambience"]:
		var sid: String = current[ch]
		if sid == "":
			continue
		var r := audio.resolve(sid)
		var track := str(r.slot.get("label", "未命名曲目"))
		parts.append("%s：%s%s" % ["音乐" if ch == "music" else "氛围", track, "（占位音）" if r.source == "placeholder" else ""])
	return "　".join(parts)
