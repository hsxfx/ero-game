extends Node
## Chapter media for the web build, downloaded on demand (autoload `ResPacks`).
##
## tools/export_web.sh moves every content pack's art/audio out of index.pck into
## `respacks/<pack>.<hash>.pck` next to it and writes the index res://respacks.json. When a pack
## boots (Game.pack_loaded) its resource pack and its parents' (art inherits along
## start.carry.from_pack) download first, then the packs that continue it, in the background.
## Files go to the cache dir, not user:// (IndexedDB would keep every chapter in memory at every
## start); the hashed names let the browser's HTTP cache serve repeat visits.
##
## Without an index (desktop, Android, the editor, tests) every pack counts as ready.

signal progress(done_bytes: int, total_bytes: int)
## A resource pack was mounted; resolvers of the current pack have dropped their placeholder caches.
signal loaded(pack_id: String)

const INDEX := "res://respacks.json"
const RETRIES := 3

var index := {}
var _mounted := {}
var _failed := {}
var _queue: Array[String] = []
var _busy := false
var _http: HTTPRequest
var _current := ""
var _overlay: CanvasLayer
var _bar: ProgressBar
var _label: Label


func _ready() -> void:
	if OS.has_feature("web") and FileAccess.file_exists(INDEX):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		if j is Dictionary and j.get("packs") is Dictionary:
			index = j.packs
	if index.is_empty():
		return
	_http = HTTPRequest.new()
	_http.use_threads = false
	add_child(_http)
	_game().pack_loaded.connect(func(p: ContentPack): request(p.id))


## Pack ids whose media `pack_id` uses: itself, then each parent, oldest last.
func chain(pack_id: String) -> Array[String]:
	var out: Array[String] = []
	var id := pack_id
	while id != "" and not id in out and out.size() < 16:
		if index.has(id):
			out.append(id)
		id = str(index.get(id, {}).get("parent", ""))
	return out


## Packs that continue `pack_id` (the next chapters), depth first.
func followers(pack_id: String, seen: Array[String] = []) -> Array[String]:
	for id in index:
		if str(index[id].get("parent", "")) == pack_id and not id in seen:
			seen.append(id)
			followers(id, seen)
	return seen


func is_ready(pack_id: String) -> bool:
	return chain(pack_id).all(func(id): return _mounted.has(id) or _failed.has(id))


## Queues `pack_id`'s media first, then its followers'.
func request(pack_id: String) -> void:
	var want: Array[String] = chain(pack_id)
	want.reverse()
	for id in followers(pack_id):
		want.append(id)
	var front: Array[String] = []
	for id in want:
		if not _mounted.has(id) and not _failed.has(id) and not id in front:
			front.append(id)
	for id in _queue:
		if not id in front:
			front.append(id)
	_queue = front
	if not _busy:
		_pump()


## Resolves once `pack_id`'s media is mounted (or given up on), with a progress overlay meanwhile.
func ensure(pack_id: String) -> void:
	if is_ready(pack_id):
		return
	request(pack_id)
	_show_overlay(pack_id)
	while not is_ready(pack_id):
		await loaded
	_hide_overlay()


func _pump() -> void:
	_busy = true
	while not _queue.is_empty():
		var id: String = _queue.pop_front()
		if _mounted.has(id) or _failed.has(id):
			continue
		_current = id
		var ok := false
		for attempt in RETRIES:
			ok = await _fetch(id)
			if ok:
				break
			await get_tree().create_timer(1.5 * (attempt + 1)).timeout
		if ok:
			_mounted[id] = true
		else:
			_failed[id] = true
			push_warning("respack %s: download failed, its art stays placeholder" % id)
			_game().toast.emit("章节美术下载失败，暂以占位图显示")
		_current = ""
		_refresh_resolvers()
		loaded.emit(id)
	_busy = false


func _fetch(id: String) -> bool:
	var entry: Dictionary = index[id]
	var file := str(entry.file)
	var dir := OS.get_cache_dir().path_join("respacks")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(file.get_file())
	if not FileAccess.file_exists(path) or FileAccess.get_file_as_bytes(path).size() != int(entry.bytes):
		_http.download_file = path
		var err := _http.request(_url(file))
		if err != OK:
			return false
		var res: Array = await _http.request_completed
		if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
			DirAccess.remove_absolute(path)
			return false
	if not ProjectSettings.load_resource_pack(path, false):
		DirAccess.remove_absolute(path)
		return false
	print("respack %s mounted (%d bytes)%s" % [id, int(entry.bytes), _art_check(id)])
	return true


## " art ok" when a selected art slot of `id` now resolves to a loadable file (the web smoke test
## waits for it), " art missing" when none does.
func _art_check(id: String) -> String:
	var pack: ContentPack = _game().pack
	var art := pack.art if pack != null else null
	while art != null and not art.art_dir.begins_with("res://packs/%s/" % id):
		art = art.parent
	if art == null:
		return ""
	for s in art.slots.values():
		if str(s.get("status", "")) == "selected" and str(s.get("file", "")) != "":
			return " art ok" if ArtResolver.media_exists(art.art_dir.path_join(str(s.file))) else " art missing"  # zh-ok: log for the web smoke test
	return ""


## The Game autoload, looked up at run time so this script also compiles where autoloads are absent (tests).
func _game() -> Node:
	return get_node("/root/Game")  # zh-ok: node path


func _url(file: String) -> String:
	var u: Variant = JavaScriptBridge.eval("new URL(%s, document.baseURI).href" % JSON.stringify(file), true)  # zh-ok: JavaScript
	return str(u) if u != null else file


func _process(_delta: float) -> void:
	if _current == "" or _http == null:
		return
	var total := int(index[_current].bytes)
	var done := _http.get_downloaded_bytes()
	progress.emit(done, total)
	if _bar != null:
		_bar.value = 100.0 * done / maxf(1.0, total)


## Resolvers cache misses (null textures) from before the media was mounted.
func _refresh_resolvers() -> void:
	var pack: ContentPack = _game().pack
	if pack == null:
		return
	var art := pack.art
	while art != null:
		art.clear_cache()
		art = art.parent
	var audio := pack.audio
	while audio != null:
		audio.clear_cache()
		audio = audio.parent


func _show_overlay(pack_id: String) -> void:
	if _overlay != null:
		return
	_overlay = CanvasLayer.new()
	_overlay.layer = 100
	var bg := ColorRect.new()
	bg.color = Color(UiKit.BG, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(bg)
	var box := UiKit.vbox(14)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(360, 0)
	box.position = Vector2(-180, -40)
	bg.add_child(box)
	var mb := 0.0
	for id in chain(pack_id):
		if not _mounted.has(id):
			mb += int(index[id].bytes) / 1048576.0
	_label = UiKit.label("正在下载章节美术（约 %.1f 兆）……" % mb, 20, UiKit.TEXT, true)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(360, 18)
	box.add_child(_bar)
	add_child(_overlay)


func _hide_overlay() -> void:
	if _overlay != null:
		_overlay.queue_free()
	_overlay = null
	_bar = null
	_label = null
