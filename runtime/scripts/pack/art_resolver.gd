class_name ArtResolver
extends RefCounted
## Resolves art slot ids through a pack's `art/art_slots.json` (contract: docs/art-slots.md,
## schema "ero-game.art_slots/1"). Game data references slot ids, never file paths.
##
## Slot id: <subject>.<type>[.<variant>], type in portrait | bust | full | scene_bg | cg | ui | token | icon.
## A bare id (no variant) means the subject's default for that slot.
## Fallback order: exact variant -> slot default variant -> (token only) the subject's portrait ->
## `full` of the same subject cropped (bust/portrait/token) -> procedural color-block placeholder.
## A pack that continues another (manifest `start.carry.from_pack`) gets that pack's art as `parent`:
## ids this pack can't satisfy resolve there, so inherited characters keep their art.
## Never fails hard.

const SCHEMA := "ero-game.art_slots/1"
const TYPES := ["portrait", "bust", "full", "scene_bg", "cg", "ui", "token", "icon"]
## Types that depict characters and so must be adult_verified before selection.
const CHARACTER_TYPES := ["portrait", "bust", "full", "cg", "token"]
const CG_RATINGS := ["sfw", "suggestive", "explicit"]
## Which variant name counts as "default" per slot type when no bare-id slot exists.
const DEFAULT_VARIANTS := {"portrait": ["neutral", "default"], "bust": ["default", "neutral"], "full": ["default"], "scene_bg": ["default"], "cg": ["default"], "ui": ["default"], "token": ["default"], "icon": ["default"]}
## Normalized crop rects inside a 3:4 `full` image used as a stand-in.
## Textures kept in memory, most recently used last. A 2048 px background is ~16 MB once
## uploaded, so an unbounded cache grows past what low-end phones allow over a chapter.
const CACHE_MAX := 24
static var THREADED := not OS.has_feature("web")
const CROPS := {"portrait": Rect2(0.25, 0.02, 0.5, 0.375), "bust": Rect2(0.1, 0.0, 0.8, 0.6), "token": Rect2(0.3, 0.03, 0.4, 0.3)}

var art_dir := ""
var manifest := {}
var slots := {}
var errors: Array[String] = []
var warnings: Array[String] = []
var _tex_cache := {}
var _tex_order: Array[String] = []
var _pending := {}
var _queue: Array[String] = []
var parent: ArtResolver = null


static func load_dir(pack_dir: String) -> ArtResolver:
	var r := ArtResolver.new()
	r.art_dir = pack_dir.path_join("art")
	var p := r.art_dir.path_join("art_slots.json")
	if not FileAccess.file_exists(p):
		return r
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if typeof(j) != TYPE_DICTIONARY:
		r.errors.append("art_slots.json: invalid JSON")
		return r
	r.load_manifest(j)
	return r


func load_manifest(m: Dictionary) -> void:
	manifest = m
	if str(m.get("schema", "")) != SCHEMA:
		errors.append("art_slots.json: schema must be %s" % SCHEMA)
	for s in m.get("slots", []):
		var sid := str(s.get("id", ""))
		if sid == "":
			errors.append("art_slots.json: slot without id")
			continue
		if slots.has(sid):
			errors.append("art_slots.json: duplicate slot %s" % sid)
		var t := str(s.get("type", ""))
		if not t in TYPES:
			errors.append("art_slots.json: %s type %s not in %s" % [sid, t, TYPES])
		var st := str(s.get("status", "needed"))
		if not st in ["needed", "candidate", "selected"]:
			errors.append("art_slots.json: %s bad status %s" % [sid, st])
		if t in CHARACTER_TYPES and st == "selected" and s.get("adult_verified", false) != true:
			errors.append("art_slots.json: %s is selected but not adult_verified" % sid)
		if st == "selected" and str(s.get("file", "")) == "":
			errors.append("art_slots.json: %s selected without file" % sid)
		if t == "cg":
			var rating := str(s.get("rating", "sfw"))
			if not rating in CG_RATINGS:
				errors.append("art_slots.json: %s bad rating %s" % [sid, rating])
			elif rating != "sfw" and s.get("consent", false) != true:
				errors.append("art_slots.json: %s is %s but not consent: true" % [sid, rating])
		slots[sid] = s


func has_manifest() -> bool:
	return not manifest.is_empty()


static func parse_id(slot_id: String) -> Dictionary:
	var parts := slot_id.split(".")
	if parts.size() < 2:
		return {}
	return {"subject": parts[0], "type": parts[1], "variant": ".".join(parts.slice(2)) if parts.size() > 2 else ""}


func _usable(s: Dictionary) -> bool:
	return str(s.get("status", "needed")) != "needed" and str(s.get("file", "")) != "" and media_exists(art_dir.path_join(str(s.file)))


## Exports ship only the imported copy of an image (FileAccess sees no res:// jpg there), and web
## chapter media appears once its resource pack is mounted (ResPacks).
static func media_exists(path: String) -> bool:
	return FileAccess.file_exists(path) or (path.begins_with("res://") and ResourceLoader.exists(path))


## Drops cached textures, including misses from before a resource pack was mounted.
func clear_cache() -> void:
	_tex_cache.clear()
	_tex_order.clear()


func _default_slot(subject: String, type: String) -> Dictionary:
	var bare: Dictionary = slots.get("%s.%s" % [subject, type], {})
	if not bare.is_empty() and _usable(bare):
		return bare
	var same: Array = slots.values().filter(func(s): return str(s.get("subject", "")) == subject and str(s.get("type", "")) == type and _usable(s))
	for v in DEFAULT_VARIANTS.get(type, ["default"]):
		for s in same:
			if str(s.get("variant", "")) == v:
				return s
	same.sort_custom(func(a, b): return str(a.id) < str(b.id))
	return same[0] if not same.is_empty() else {}


## Returns {"path", "slot", "fallback", "crop" (Rect2, normalized; empty when none), "placeholder_color"}.
## fallback: "exact" | "default" | "portrait" (token only) | "crop_full" | "placeholder".
func resolve(slot_id: String) -> Dictionary:
	var own := _resolve_own(slot_id)
	if own.fallback == "placeholder" and parent != null:
		var inherited := parent.resolve(slot_id)
		if inherited.fallback != "placeholder":
			return inherited
	return own


## True when this pack (or its parent) declares the slot id or any slot of that subject and type.
func declares(slot_id: String) -> bool:
	var id := parse_id(slot_id)
	if slots.has(slot_id) or (not id.is_empty() and slots.values().any(func(s): return str(s.get("subject", "")) == id.subject and str(s.get("type", "")) == id.type)):
		return true
	return parent != null and parent.declares(slot_id)


func _resolve_own(slot_id: String) -> Dictionary:
	var id := parse_id(slot_id)
	var out := {"id": slot_id, "path": "", "slot": {}, "fallback": "placeholder", "crop": Rect2(), "placeholder_color": ""}
	var exact: Dictionary = slots.get(slot_id, {})
	out.placeholder_color = str(exact.get("placeholder_color", ""))
	if not exact.is_empty() and _usable(exact):
		return _hit(out, exact, "exact")
	if id.is_empty():
		return out
	var d := _default_slot(id.subject, id.type)
	if not d.is_empty():
		return _hit(out, d, "default")
	if id.type == "token":
		var p := _default_slot(id.subject, "portrait")
		if not p.is_empty():
			return _hit(out, p, "portrait")
	if id.type in CROPS:
		var f := _default_slot(id.subject, "full")
		if not f.is_empty():
			var r := _hit(out, f, "crop_full")
			r.crop = CROPS[id.type]
			return r
	if id.type == "bust":
		var p := _default_slot(id.subject, "portrait")
		if not p.is_empty():
			return _hit(out, p, "portrait")
	if out.placeholder_color == "":
		for s in slots.values():
			if str(s.get("subject", "")) == id.subject and s.has("placeholder_color"):
				out.placeholder_color = str(s.placeholder_color)
				break
	return out


func _hit(out: Dictionary, s: Dictionary, how: String) -> Dictionary:
	out.path = art_dir.path_join(str(s.file))
	out.slot = s
	out.fallback = how
	return out


## Player-visible zh-CN name of a slot (art-bible hard rule 6: players see the label, never the id).
## Falls back to the slot actually resolved (e.g. the portrait behind a missing token), else "".
func label(slot_id: String) -> String:
	var own := str(slots.get(slot_id, {}).get("label", ""))
	if own != "":
		return own
	return str(resolve(slot_id).slot.get("label", ""))


## Convenience: id for a subject's slot, optional variant.
static func slot_id(subject: String, type: String, variant: String = "") -> String:
	return "%s.%s%s" % [subject, type, ("." + variant) if variant != "" else ""]


## Loads (and caches) the texture for a slot id, applying the crop fallback. Null for placeholder.
func texture(slot_id: String) -> Texture2D:
	if _tex_cache.has(slot_id):
		_tex_order.erase(slot_id)
		_tex_order.append(slot_id)
		return _tex_cache[slot_id]
	var r := resolve(slot_id)
	var tex: Texture2D = _load(r) if r.path != "" else null
	_tex_cache[slot_id] = tex
	_tex_order.append(slot_id)
	while _tex_order.size() > CACHE_MAX:
		_tex_cache.erase(_tex_order.pop_front())
	return tex


## CPU-side RGBA8 copy of a slot. Prefers the source file so Android/Windows
## 立绘 processing never reads a VRAM-compressed GPU texture (花屏). Crops on
## the CPU instead of AtlasTexture.get_image(). Isolated buffer — never the
## texture's own pixels.
func cpu_image(slot_id: String) -> Image:
	var r := resolve(slot_id)
	if r.path == "":
		return null
	var img: Image = null
	if FileAccess.file_exists(r.path):
		img = Image.load_from_file(r.path)
	if img == null and r.path.begins_with("res://") and ResourceLoader.exists(r.path):
		var tex: Texture2D = load(r.path) as Texture2D
		if tex != null:
			img = tex.get_image()
	if img == null:
		return null
	img = rgba8_copy(img)
	if img == null:
		return null
	var crop: Rect2 = r.crop
	if crop.size != Vector2.ZERO:
		var sz := Vector2(img.get_width(), img.get_height())
		var region := Rect2i((crop.position * sz).floor(), (crop.size * sz).floor())
		region = region.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
		if region.size.x < 1 or region.size.y < 1:
			return img
		img = rgba8_copy(img.get_region(region))
	return img


## Deep RGBA8 copy. Decompressed/imported buffers are never mutated in place —
## GLES drivers 花屏 when an ImageTexture is built from the texture's own data.
static func rgba8_copy(src: Image) -> Image:
	if src == null:
		return null
	var img: Image = src.duplicate()
	if img.is_compressed():
		if img.decompress() != OK:
			return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < 1 or h < 1:
		return null
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i.ZERO)
	return out


## GLES-safe upload buffer: RGBA8, no mipmaps, width/height multiples of 4,
## transparent pixels are 0,0,0,0 so linear filter does not fringe/花屏.
static func gpu_safe(src: Image) -> Image:
	var img := rgba8_copy(src)
	if img == null:
		return src
	var w: int = img.get_width()
	var h: int = img.get_height()
	for y in h:
		for x in w:
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.004 and (c.r != 0.0 or c.g != 0.0 or c.b != 0.0):
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var aw: int = (w + 3) & ~3
	var ah: int = (h + 3) & ~3
	if aw == w and ah == h:
		return img
	var padded := Image.create(aw, ah, false, Image.FORMAT_RGBA8)
	padded.fill(Color(0, 0, 0, 0))
	padded.blit_rect(img, Rect2i(0, 0, w, h), Vector2i((aw - w) / 2, (ah - h) / 2))
	return padded


## Crops are AtlasTexture regions of the full image: no CPU copy and no second GPU upload.
func _load(r: Dictionary) -> Texture2D:
	var path: String = r.path
	var base: Texture2D = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		if _pending.has(path):
			_pending.erase(path)
			base = ResourceLoader.load_threaded_get(path) as Texture2D
		if base == null:
			base = load(path) as Texture2D
	if base == null:
		var img := Image.load_from_file(path)
		if img == null:
			return null
		base = ImageTexture.create_from_image(img)
	var crop: Rect2 = r.crop
	if crop.size == Vector2.ZERO:
		return base
	var at := AtlasTexture.new()
	at.atlas = base
	var sz := Vector2(base.get_size())
	at.region = Rect2((crop.position * sz).floor(), (crop.size * sz).floor())
	return at


## Starts loading slots the player is likely to see next (map, next scenes, party portraits) so
## opening them does not hitch. Background threads where the platform has them; the no-thread web
## build and loose dev files load one texture per `pump()` instead.
func prefetch(slot_ids: Array) -> void:
	for sid in slot_ids:
		var id := str(sid)
		if id == "" or _tex_cache.has(id) or id in _queue:
			continue
		var r := resolve(id)
		if r.path == "":
			continue
		var path: String = r.path
		if THREADED and path.begins_with("res://") and ResourceLoader.exists(path):
			if not _pending.has(path) and ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
				_pending[path] = true
		else:
			_queue.append(id)


## Call once per frame; finishes at most one queued (non-threaded) prefetch.
func pump() -> void:
	if not _queue.is_empty():
		texture(_queue.pop_front())


func pending_prefetches() -> int:
	return _queue.size() + _pending.size()
