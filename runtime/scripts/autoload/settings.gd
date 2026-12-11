extends Node
## Player preferences (autoload `Settings`), stored on this device in user://settings.cfg and
## independent of save slots: default difficulty for new games, text speed, auto-advance,
## font size and skip-read-text. Also keeps the global read log (user://read_log.json,
## node ids per pack) that skip-read-text uses across runs. UI: SettingsPanel.

signal changed

const PATH := "user://settings.cfg"
const READ_LOG_PATH := "user://read_log.json"

## Characters per second; 0 = show at once.
const TEXT_SPEEDS := {"slow": 22.0, "normal": 45.0, "fast": 90.0, "instant": 0.0}
const TEXT_SPEED_IDS := ["slow", "normal", "fast", "instant"]
const TEXT_SPEED_NAMES := {"slow": "慢", "normal": "中", "fast": "快", "instant": "瞬间"}
## Seconds to wait after the text is fully shown before auto-advancing.
const AUTO_DELAYS := {"short": 0.8, "normal": 1.6, "long": 3.0}
const AUTO_DELAY_IDS := ["short", "normal", "long"]
const AUTO_DELAY_NAMES := {"short": "短", "normal": "中", "long": "长"}
const FONT_SCALES := {"small": 0.9, "normal": 1.0, "large": 1.15, "xlarge": 1.3}
const FONT_SCALE_IDS := ["small", "normal", "large", "xlarge"]
const FONT_SCALE_NAMES := {"small": "小", "normal": "中", "large": "大", "xlarge": "特大"}
const DEFAULTS := {"difficulty": "standard", "text_speed": "normal", "auto_advance": false,
	"auto_delay": "normal", "font_size": "normal", "skip_read": false}

var difficulty := "standard"
var text_speed := "normal"
var auto_advance := false
var auto_delay := "normal"
var font_size := "normal"
var skip_read := false
var path := PATH
var read_log_path := READ_LOG_PATH
## pack id -> {node id: true}
var _read := {}
var _read_dirty := false


func _ready() -> void:
	load_settings()
	load_read_log()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save_read_log()


func values() -> Dictionary:
	return {"difficulty": difficulty, "text_speed": text_speed, "auto_advance": auto_advance,
		"auto_delay": auto_delay, "font_size": font_size, "skip_read": skip_read}


## Sets one preference by key, validates it, saves and emits `changed`.
func set_value(key: String, v: Variant) -> void:
	_assign(key, v)
	save_settings()
	changed.emit()


func reset() -> void:
	for k in DEFAULTS:
		_assign(k, DEFAULTS[k])
	save_settings()
	changed.emit()


func _assign(key: String, v: Variant) -> void:
	match key:
		"difficulty":
			difficulty = Difficulty.valid(str(v))
		"text_speed":
			text_speed = str(v) if str(v) in TEXT_SPEED_IDS else "normal"
		"auto_advance":
			auto_advance = bool(v)
		"auto_delay":
			auto_delay = str(v) if str(v) in AUTO_DELAY_IDS else "normal"
		"font_size":
			font_size = str(v) if str(v) in FONT_SCALE_IDS else "normal"
		"skip_read":
			skip_read = bool(v)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	for k in DEFAULTS:
		_assign(k, cf.get_value("settings", k, DEFAULTS[k]))


func save_settings() -> void:
	var cf := ConfigFile.new()
	var v := values()
	for k in v:
		cf.set_value("settings", k, v[k])
	cf.save(path)


func chars_per_second() -> float:
	return float(TEXT_SPEEDS[text_speed])


func auto_seconds() -> float:
	return float(AUTO_DELAYS[auto_delay])


func font_scale() -> float:
	return float(FONT_SCALES[font_size])


# --- read log ----------------------------------------------------------------------------------

func read_set(pack_id: String) -> Dictionary:
	if not _read.has(pack_id):
		_read[pack_id] = {}
	return _read[pack_id]


func mark_read(pack_id: String, node_id: String) -> void:
	if node_id == "":
		return
	var s := read_set(pack_id)
	if not s.has(node_id):
		s[node_id] = true
		_read_dirty = true


func load_read_log() -> void:
	if not FileAccess.file_exists(read_log_path):
		return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(read_log_path))
	if typeof(j) != TYPE_DICTIONARY:
		return
	for pid in j:
		var s := read_set(str(pid))
		for n in j[pid]:
			s[str(n)] = true


func save_read_log() -> void:
	if not _read_dirty:
		return
	var out := {}
	for pid in _read:
		out[pid] = _read[pid].keys()
	var f := FileAccess.open(read_log_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out))
		_read_dirty = false
