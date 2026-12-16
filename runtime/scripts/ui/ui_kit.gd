class_name UiKit
extends RefCounted
## Small helpers so all UI can be built in code (keeps .tscn files trivial and diff-friendly).

const BG := Color("#1d1426")
const PANEL := Color("#2b1d38")
const ACCENT := Color("#e86a92")
const ACCENT_2 := Color("#8fd3c7")
const TEXT := Color("#f3e9f5")
const MUTED := Color("#b9a7c4")
const HEROIC := Color("#f0d070")
const EVIL := Color("#c04050")
const GREY := Color("#9a9aa8")
const PARTY_RING := Color("#5ac08a")
const FOE_RING := Color("#e05a6a")
const PORTRAIT_RING := Color("#d4b56a")
## Oval paper fill when no scene BG is sampled — never white.
const OVAL_FILL := Color("#1a1220")
## HUD circle leftover sheet (beige or grey plate) is this one paper. Paint RGB stays.
const AVATAR_PAPER := Color("#f5eee8")
## Eye line as a fraction of the HUD square, measured from the top.
const _EYE_Y := 0.42

## Text stand-ins for UI icons when a pack ships no `icon_<name>.ui` art.
const ICON_GLYPHS := {"d20": "d20", "moral_die": "☯", "charm": "♥", "stamina": "⚡", "gold": "◎", "reputation": "★", "hp": "✚", "xp": "▲"}

static var _token_cache := {}
static var _portrait_cache := {}
static var _avatar_cache := {}
static var _bust_cache := {}

## Touch screens get finger-sized controls (Apple HIG 44 pt / Material 48 dp) and drag-to-scroll.
const TAP := 48
static var touch := false
static var _scrollables: Array = []


static func detect_touch() -> bool:
	return "--touch" in OS.get_cmdline_user_args() or OS.has_feature("mobile") or OS.has_feature("web_android") \
		or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()


## Minimum height of anything the player taps.
static func tap_h(desktop: int = 40) -> int:
	return maxi(desktop, TAP) if touch else desktop


## Registers a ScrollContainer / scrolling RichTextLabel / ItemList for finger-drag scrolling.
## Buttons inside a list stop touch events from bubbling, so drags are routed by position in
## `touch_drag` instead of through gui_input.
static func drag_scroll(c: Control) -> void:
	if c.has_meta("drag_scroll"):
		return
	c.set_meta("drag_scroll", true)
	_scrollables.append(weakref(c))
	if c is ScrollContainer:
		# ScrollContainer's own touch drag only sees presses that miss its children and would
		# double the scroll speed on top of touch_drag.
		c.gui_input.connect(func(e: InputEvent):
			if touch and ((e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT) or e is InputEventMouseMotion):
				c.accept_event())


## Scrolls the topmost registered scrollable under `pos` by a drag of `dy`; true if one moved.
## Topmost is last in tree order: a nested list comes after its container, and a panel opened
## over the dialogue comes after the dialogue's text, so the layer underneath never scrolls.
## When the topmost one is already at its end the drag passes to its enclosing scrollables only.
static func touch_drag(pos: Vector2, dy: float) -> bool:
	var hits: Array[Control] = []
	var alive: Array = []
	for w in _scrollables:
		var c: Control = w.get_ref()
		if c == null:
			continue
		alive.append(w)
		if c.is_inside_tree() and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			hits.append(c)
	_scrollables = alive
	var best: Control = null
	for c in hits:
		if best == null or (c.get_viewport() == best.get_viewport() and c.is_greater_than(best)):
			best = c
	while best != null:
		if _scroll_by(best, dy):
			return true
		var outer: Control = null
		for c in hits:
			if c.is_ancestor_of(best) and (outer == null or c.is_greater_than(outer)):
				outer = c
		best = outer
	return false


static func _scroll_by(c: Control, dy: float) -> bool:
	if c is ScrollContainer:
		var sc := c as ScrollContainer
		var before := sc.scroll_vertical
		sc.scroll_vertical = int(before - dy)
		return sc.scroll_vertical != before
	var bar: VScrollBar = c.call("get_v_scroll_bar")
	var was := bar.value
	bar.value = was - dy
	return bar.value != was


static func style(color: Color, radius: int = 10, border: Color = Color.TRANSPARENT, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if border.a > 0:
		s.set_border_width_all(2)
		s.border_color = border
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.75
	s.content_margin_bottom = pad * 0.75
	return s


## Embedded Noto Sans SC subset with symbol fallbacks; web builds have no system CJK font.
static func ui_font() -> Font:
	return load("res://fonts/ui_font.tres")


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = ui_font()
	t.default_font_size = 18
	t.set_stylebox("panel", "PanelContainer", style(PANEL, 14, Color("#4a3560")))
	t.set_stylebox("normal", "Button", style(Color("#3a2850"), 8, Color("#5a4278"), 10))
	t.set_stylebox("hover", "Button", style(Color("#4a3366"), 8, ACCENT, 10))
	t.set_stylebox("pressed", "Button", style(Color("#5a3d7a"), 8, ACCENT, 10))
	t.set_stylebox("disabled", "Button", style(Color("#2a2034"), 8, Color("#3a2f44"), 10))
	t.set_stylebox("focus", "Button", style(Color(0, 0, 0, 0), 8, ACCENT_2, 10))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color("#6f6078"))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("normal", "LineEdit", style(Color("#22182e"), 8, Color("#5a4278"), 16 if touch else 8))
	if touch:
		t.set_constant("v_separation", "PopupMenu", 20)  # zh-ok: theme type name
		t.set_constant("v_separation", "ItemList", 20)
	t.set_stylebox("panel", "ItemList", style(Color("#22182e"), 8))
	t.set_stylebox("background", "ProgressBar", style(Color("#22182e"), 6, Color.TRANSPARENT, 0))
	t.set_stylebox("fill", "ProgressBar", style(Color("#d04a6a"), 6, Color.TRANSPARENT, 0))
	return t


## Wrapping labels report ~0 minimum width, so inside HBox/HFlow rows they collapse
## to one glyph per line; only wrap labels that sit in a width-bounded column.
static func label(text: String, size: int = 18, color: Color = TEXT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func(): ui_sfx("click"))
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_ALL
	if min_w > 0 or touch:
		b.custom_minimum_size.x = maxi(min_w, TAP if touch else 0)
	b.custom_minimum_size.y = tap_h()
	return b


## Wrapping body copy that never ellipsizes. Parent must be a width-bounded column.
static func wrap_label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var l := label(text, size, color, true)
	l.clip_text = false
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Button autowrap does not grow height on its own; measure the wrapped string.
static func fit_wrap_button(b: Button, width: float) -> void:
	b.clip_text = false
	b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var font := b.get_theme_font("font")
	var fs := b.get_theme_font_size("font_size")
	if font == null:
		b.custom_minimum_size.y = tap_h()
		return
	var inner := maxf(width - 32.0, 64.0)
	var sz := font.get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, inner, fs)
	b.custom_minimum_size.y = maxf(tap_h(), sz.y + 18.0)


## Text and touch-target scale for phones and portrait windows. The project stretches with
## aspect "expand", so a portrait screen keeps a 1280-wide viewport and shrinks everything to
## roughly half size; panels that should stay readable multiply their sizes by this.
static func text_scale(node: Node) -> float:
	if "--compact-ui" in OS.get_cmdline_user_args():
		return 1.7
	var size := Vector2(1280, 720)
	if node != null and node.is_inside_tree():
		size = node.get_viewport().get_visible_rect().size
	if size.y > size.x:
		return 1.7
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return 1.3
	return 1.0


static func rich_font_size(r: RichTextLabel, size: int) -> void:
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		r.add_theme_font_size_override(k, size)


## Plays a UI/combat sound through the AudioBus autoload (absent in headless unit tests).
## Pack file, then runtime Kenney catalog, then pack placeholder. Safe with no pack bound.
static func ui_sfx(event: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var bus := tree.root.get_node_or_null("AudioBus") if tree != null else null  # zh-ok: autoload name
	if bus != null:
		bus.sfx(event)


static func rich(min_h: int = 0) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = min_h == 0
	r.scroll_active = min_h > 0
	r.scroll_following = min_h > 0
	r.custom_minimum_size.y = min_h
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.selection_enabled = false
	if min_h > 0:
		drag_scroll(r)
	return r


## "2026-12-11 20:31" in the device's time zone.
static func local_time(unix: int) -> String:
	var t := unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(t, true).substr(0, 16)


static func focus_later(c: Control) -> void:
	(func():
		if is_instance_valid(c) and c.is_inside_tree() and c.visible:
			c.grab_focus()).call_deferred()


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func branch_color(branch: String) -> Color:
	match branch:
		"heroic": return HEROIC
		"evil": return EVIL
	return GREY


## Portrait for a character via the pack's art slots; color-block placeholder when art is missing.
## `slot_id` overrides the character's default portrait (e.g. "lyria.portrait.blush").
## Soft frame: rounded clip, gold ring, edge vignette so square grey art does not sit as a brick.
static func portrait(pack: ContentPack, char_id: String, size: Vector2 = Vector2(150, 150), slot_id: String = "") -> Control:
	var c := pack.character(char_id)
	var sid := slot_id if slot_id != "" else pack.character_art_id(char_id, "portrait")
	var side := mini(int(size.x), int(size.y))
	var radius := clampi(int(side * 0.16), 10, 22)
	var frame := PanelContainer.new()
	frame.name = "portrait_frame"
	frame.set_meta("framed", true)
	frame.custom_minimum_size = size
	var chrome := style(Color("#1a1220"), radius, PORTRAIT_RING, 0)
	chrome.set_border_width_all(2)
	chrome.border_color = PORTRAIT_RING
	chrome.content_margin_left = 4
	chrome.content_margin_right = 4
	chrome.content_margin_top = 4
	chrome.content_margin_bottom = 4
	chrome.shadow_color = Color(0, 0, 0, 0.45)
	chrome.shadow_size = 6
	chrome.shadow_offset = Vector2(0, 3)
	frame.add_theme_stylebox_override("panel", chrome)
	var tex := portrait_texture(pack, char_id, maxi(side - 8, 24), sid)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.tooltip_text = pack.art.label(sid)
		frame.tooltip_text = tr.tooltip_text
		frame.add_child(tr)
		return frame
	var slot := pack.art_slot(sid)
	chrome.bg_color = Color(str(slot.placeholder_color if slot.placeholder_color != "" else "#6a5a7a"))
	frame.add_theme_stylebox_override("panel", chrome)
	var l := label(str(c.get("name", char_id)).substr(0, 1), clampi(int(side * 0.38), 22, 56), Color("#ffffffd0"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.add_child(l)
	return frame


## Masked portrait image (rounded rect + edge fade) for widgets that take a Texture2D icon.
static func portrait_texture(pack: ContentPack, char_id: String, size: int, slot_id: String = "") -> Texture2D:
	if pack == null:
		return null
	var sid := slot_id if slot_id != "" else pack.character_art_id(char_id, "portrait")
	var key := "%s|%s|%d" % [pack.id, sid, size]
	if _portrait_cache.has(key):
		return _portrait_cache[key]
	var src := pack.art.texture(sid)
	var out: Texture2D = null
	if src != null:
		var img := src.get_image()
		if img == null:
			_portrait_cache[key] = null
			return null
		if img.is_compressed():
			img.decompress()
		var side := mini(img.get_width(), img.get_height())
		img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGBA8)
		_soften_portrait(img)
		out = ImageTexture.create_from_image(img)
	_portrait_cache[key] = out
	return out


## Rounded-rect alpha plus a radial vignette so pale-grey corners dissolve into the frame.
static func _soften_portrait(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var r := minf(w, h) * 0.16
	var half := Vector2(w, h) * 0.5
	var box := half - Vector2(r, r)
	var vig := 0.82 if w >= 100 else 0.55
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5) - half
			var q := p.abs() - box
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
			var aa := clampf(0.75 - d, 0.0, 1.0)
			var radial := Vector2(p.x / half.x, p.y / half.y).length()
			var fade := 1.0 - smoothstep(0.62, 1.12, radial) * vig
			var c := img.get_pixel(x, y)
			c.a *= aa * fade
			img.set_pixel(x, y, c)


## HUD / chip face: circular crop of the head, thin gold ring, no square chrome.
static func avatar(pack: ContentPack, char_id: String, size: int = 32) -> Control:
	var side := maxi(size, 16)
	var frame := PanelContainer.new()
	frame.name = "avatar"
	frame.set_meta("avatar", true)
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chrome := style(Color("#1a1220"), side / 2, PORTRAIT_RING, 0)
	chrome.set_corner_radius_all(side / 2)
	chrome.set_border_width_all(2)
	chrome.border_color = PORTRAIT_RING
	chrome.content_margin_left = 1
	chrome.content_margin_right = 1
	chrome.content_margin_top = 1
	chrome.content_margin_bottom = 1
	frame.add_theme_stylebox_override("panel", chrome)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := avatar_texture(pack, char_id, maxi(side - 2, 16))
	var who := pack.character(char_id) if pack != null else {}
	frame.tooltip_text = str(who.get("name", char_id))
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tr)
		return frame
	chrome.bg_color = Color("#5a3a68")
	frame.add_theme_stylebox_override("panel", chrome)
	var l := label(str(who.get("name", char_id)).substr(0, 1), clampi(int(side * 0.42), 11, 22), Color("#ffffffd0"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(l)
	return frame


## Circular headshot: bust (hair-to-collar) when present, else portrait/token.
## Crop/scale only — no 抠图. Nested letterbox does not change oval 立绘.
static func avatar_texture(pack: ContentPack, char_id: String, size: int) -> Texture2D:
	if pack == null or char_id == "":
		return null
	var key := "%s|%s|%d" % [pack.id, char_id, size]
	if _avatar_cache.has(key):
		return _avatar_cache[key]
	var img: Image = null
	var token_id := pack.character_art_id(char_id, "token")
	var token_slot := pack.art_slot(token_id)
	if str(token_slot.get("fallback", "")) in ["exact", "default"]:
		img = pack.art.cpu_image(token_id)
	if img == null:
		img = pack.art.cpu_image(pack.character_art_id(char_id, "bust"))
	if img == null:
		img = pack.art.cpu_image(pack.character_art_id(char_id, "portrait"))
	var out: Texture2D = null
	if img != null:
		img = _face_square(img)
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		_circle_mask(img)
		out = ImageTexture.create_from_image(img)
	_avatar_cache[key] = out
	return out


## Head-and-shoulders square. Same camera on every sheet: hair-to-collar,
## eyes on `_EYE_Y`, face centred. Nested beige + inner-plate letterbox is
## dropped first. Size comes from the dense head core, not the cloak or a
## slice of a standing sheet. Eye row is interior contrast in a face band
## (skin rows win over hats). Horizontal centre is skin in that band, or
## occupancy for masks. Paint RGB is untouched (crop/scale only). Out-of-
## bounds is paper-padded, not clamped, so the pin holds. Leftover sheet
## pixels become `AVATAR_PAPER`.
static func _face_square(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	if w < 4 or h < 4:
		return img
	var step := maxi(1, mini(w, h) / 220)
	var bgs: Array = _sheet_bgs(img)
	var box := _paint_bbox(img, bgs, step, Rect2i(0, 0, w, h))
	if box.size.x < 2 or box.size.y < 2:
		var side0 := mini(w, h)
		return img.get_region(Rect2i((w - side0) / 2, 0, side0, side0))
	box = _trim_inner_plate(img, box, bgs, step)
	box = _primary_cluster(img, box, bgs, step)
	var head: Dictionary = _head_anchor(img, box, bgs, step)
	var pin: Vector2i = _face_pin(img, box, bgs, head)
	var cw: int = box.size.x
	var ch: int = box.size.y
	var fw: int = maxi(int(head["fw"]), 8)
	var fh: int = maxi(int(head["fh"]), 8)
	var pad: int = maxi(2, int(float(maxi(fw, fh)) * 0.06))
	var side: int = maxi(int(float(fw) * 2.12), int(float(fh) * 2.16))
	if ch > int(float(cw) * 1.72):
		side = mini(side, int(float(ch) * 0.34))
		side = mini(side, int(float(fw) * 2.45 + float(fh) * 0.4))
	side = mini(side, cw + pad * 2)
	side = mini(side, ch + pad * 2)
	side = clampi(side, 8, maxi(w, h))
	var x0: int = pin.x - side / 2
	var y0: int = pin.y - int(float(side) * _EYE_Y)
	return _paper_square(img, x0, y0, side, bgs)


## Dense head core inside the hair-to-brow band. Drops a staff/mace sitting
## beside the skull. `fw` is the tight span that holds ~76% of the paint.
## On standing sheets, a thicker occupancy plateau recentres a flying
## ponytail without shrinking a long-hair elf to a sliver.
static func _head_anchor(img: Image, box: Rect2i, bgs: Array, step: int) -> Dictionary:
	var cw: int = box.size.x
	var ch: int = box.size.y
	var tall := ch > int(float(cw) * 1.72)
	var band_h: int = maxi(
		int(float(ch) * (0.16 if tall else 0.36)),
		maxi(int(float(mini(cw, ch)) * 0.18), 16)
	)
	var band := Rect2i(box.position.x, box.position.y, cw, mini(band_h, ch))
	var inner := _paint_bbox(img, bgs, step, band)
	if inner.size.x < 2 or inner.size.y < 2:
		inner = band
	inner = _primary_cluster(img, inner, bgs, step)
	var occ := PackedInt32Array()
	occ.resize(maxi(inner.size.x, 1))
	for y in range(inner.position.y, inner.end.y, maxi(1, step)):
		for x in range(inner.position.x, inner.end.x, maxi(1, step)):
			var c: Color = img.get_pixel(x, y)
			if _is_backdrop(c, bgs):
				continue
			var i: int = x - inner.position.x
			if i >= 0 and i < occ.size():
				occ[i] = occ[i] + 1
	var span := _dense_span(occ, 0.76)
	var cx := inner.position.x + span.x
	var fw: int = maxi(span.y, 8)
	if tall:
		var peak := 0
		for i in occ.size():
			peak = maxi(peak, occ[i])
		var thresh := maxi(1, int(float(peak) * 0.65))
		var best_len := -1
		var best_l := 0
		var best_r: int = occ.size() - 1
		var i := 0
		while i < occ.size():
			if occ[i] < thresh:
				i += 1
				continue
			var j := i
			while j < occ.size() and occ[j] >= thresh:
				j += 1
			if j - i > best_len:
				best_len = j - i
				best_l = i
				best_r = j - 1
			i = j
		var pw: int = best_r - best_l + 1
		if pw >= int(float(fw) * 0.55) and pw <= int(float(fw) * 1.10):
			cx = inner.position.x + (best_l + best_r) / 2
	return {
		"cx": cx,
		"fw": fw,
		"fh": maxi(inner.size.y, 8),
		"miny": inner.position.y,
	}


## Eye row + face centre inside the head. Hats/hair lose to skin rows;
## Lindsay's mask (no skin) falls back to occupancy. Contrast is interior
## paint vs paint, never the paper silhouette.
static func _face_pin(img: Image, box: Rect2i, bgs: Array, head: Dictionary) -> Vector2i:
	var w := img.get_width()
	var h := img.get_height()
	var fw: int = maxi(int(head["fw"]), 8)
	var fh: int = maxi(int(head["fh"]), 8)
	var hy0: int = int(head["miny"])
	var hint_cx: int = int(head["cx"])
	var tall := box.size.y > int(float(box.size.x) * 1.72)
	var fy0: int
	var fy1: int
	if tall:
		fy0 = hy0 + int(float(fh) * 0.48)
		fy1 = mini(h, hy0 + int(float(fh) * 1.42))
	else:
		fy0 = hy0 + int(float(fh) * 0.42)
		fy1 = mini(h, hy0 + fh)
	fy1 = maxi(fy1, fy0 + 8)
	var half: int = maxi(maxi(int(float(fw) * 0.95), int(float(fh) * 0.45)), 24)
	var fx0: int = maxi(maxi(0, box.position.x), hint_cx - half)
	var fx1: int = mini(mini(w, box.end.x), hint_cx + half)
	fx1 = maxi(fx1, fx0 + 8)
	var band_h: int = fy1 - fy0
	var scores := PackedFloat32Array()
	scores.resize(band_h)
	var skin_n := PackedInt32Array()
	skin_n.resize(band_h)
	var skin_sx := PackedInt32Array()
	skin_sx.resize(band_h)
	var occ := PackedInt32Array()
	occ.resize(maxi(fx1 - fx0, 1))
	for y in range(fy0, fy1):
		var i: int = y - fy0
		var n_int := 0
		var acc := 0.0
		var n_skin_c := 0
		var acc_skin := 0.0
		var nsk := 0
		var ssx := 0
		var prev2 := 0.0
		var prev1 := 0.0
		var prev_paint := false
		var prev2_paint := false
		var prev_skin := false
		var prev2_skin := false
		for x in range(fx0, fx1):
			var c: Color = img.get_pixel(x, y)
			var paint := not _is_backdrop(c, bgs)
			var skin: bool = paint and _is_skin(c)
			var lum: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			if paint and prev_paint and prev2_paint and x > fx0 + 1:
				acc += absf(lum - prev2)
				n_int += 1
			if skin and prev_skin and prev2_skin and x > fx0 + 1:
				acc_skin += absf(lum - prev2)
				n_skin_c += 1
			if paint:
				var oi: int = x - fx0
				if oi >= 0 and oi < occ.size():
					occ[oi] = occ[oi] + 1
			if skin:
				nsk += 1
				ssx += x
			prev2 = prev1
			prev2_paint = prev_paint
			prev2_skin = prev_skin
			prev1 = lum
			prev_paint = paint
			prev_skin = skin
		var paint_s: float = acc / float(n_int) if n_int >= 6 else 0.0
		var skin_s: float = acc_skin / float(n_skin_c) if n_skin_c >= 4 else 0.0
		scores[i] = skin_s if skin_s > 0.0 else paint_s
		skin_n[i] = nsk
		skin_sx[i] = ssx
	var skin_total := 0
	for i in band_h:
		skin_total += skin_n[i]
	var use_skin_rows := skin_total >= 8
	var best_s := 0.0
	for i in band_h:
		var s: float = scores[i]
		if use_skin_rows and skin_n[i] < 2:
			s = 0.0
		if s > best_s:
			best_s = s
	var target := int(0.55 * float(maxi(band_h - 1, 1)))
	var ey: int = fy0 + target
	if best_s >= 0.015:
		var floor_s: float = best_s * 0.45
		var best_i := target
		var best_d := 100000
		for i in band_h:
			var s: float = scores[i]
			if use_skin_rows and skin_n[i] < 2:
				s = 0.0
			if s < floor_s:
				continue
			var d: int = absi(i - target)
			if d < best_d:
				best_d = d
				best_i = i
		ey = fy0 + best_i
	var ecx: int
	if skin_total >= 8:
		var sx := 0
		var sn := 0
		for i in band_h:
			sx += skin_sx[i]
			sn += skin_n[i]
		ecx = sx / sn
	else:
		var span := _dense_span(occ, 0.80)
		ecx = fx0 + span.x
	return Vector2i(ecx, ey)


## Blit the source into a cream square. Negative x0/y0 (or a crop past the
## sheet edge) is padded with `AVATAR_PAPER` so the eye pin is not clamped.
static func _paper_square(img: Image, x0: int, y0: int, side: int, bgs: Array) -> Image:
	var crop := Image.create(side, side, false, Image.FORMAT_RGBA8)
	crop.fill(AVATAR_PAPER)
	var w := img.get_width()
	var h := img.get_height()
	var sx := maxi(x0, 0)
	var sy := maxi(y0, 0)
	var dx := sx - x0
	var dy := sy - y0
	var bw := mini(side - dx, w - sx)
	var bh := mini(side - dy, h - sy)
	if bw > 0 and bh > 0:
		crop.blit_rect(img, Rect2i(sx, sy, bw, bh), Vector2i(dx, dy))
	_unify_plate(crop, bgs)
	return crop


## Shortest column span that still holds `frac` of occupancy. Returns
## (centre offset, width) in the occupancy array's index space.
static func _dense_span(occ: PackedInt32Array, frac: float) -> Vector2i:
	var total := 0
	for i in occ.size():
		total += occ[i]
	if total < 1 or occ.is_empty():
		return Vector2i(maxi(occ.size(), 1) / 2, maxi(occ.size(), 8))
	var need := maxi(1, int(float(total) * frac))
	var best_w: int = occ.size()
	var best_l := 0
	var best_r: int = occ.size() - 1
	var acc := 0
	var l := 0
	for r in occ.size():
		acc += occ[r]
		while l < r and acc - occ[l] >= need:
			acc -= occ[l]
			l += 1
		if acc >= need:
			var ww: int = r - l
			if ww < best_w:
				best_w = ww
				best_l = l
				best_r = r
	var sx := 0
	var sn := 0
	for i in range(best_l, best_r + 1):
		sx += i * occ[i]
		sn += occ[i]
	var cx := sx / sn if sn > 0 else (best_l + best_r) / 2
	return Vector2i(cx, maxi(best_r - best_l + 1, 8))


## Recolour leftover beige/grey sheet to `AVATAR_PAPER`. Not 抠图: paint RGB
## is unchanged; only pixels already classified as backdrop are filled.
static func _unify_plate(img: Image, bgs: Array) -> void:
	var fill := AVATAR_PAPER
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if not _is_backdrop(c, bgs):
				continue
			fill.a = c.a
			img.set_pixel(x, y, fill)


static func _sheet_bgs(img: Image) -> Array:
	var w := img.get_width()
	var h := img.get_height()
	var samples: Array = [
		img.get_pixel(0, 0), img.get_pixel(w - 1, 0),
		img.get_pixel(0, h - 1), img.get_pixel(w - 1, h - 1),
		img.get_pixel(w / 2, 0), img.get_pixel(w / 2, h - 1),
		img.get_pixel(0, h / 2), img.get_pixel(w - 1, h / 2),
	]
	var acc := Color(0, 0, 0, 0)
	var n := 0
	for c in samples:
		if c.a > 0.5:
			acc += c
			n += 1
	if n == 0:
		return [Color(0.96, 0.93, 0.86)]
	return [acc / float(n)]


static func _paint_bbox(img: Image, bgs: Array, step: int, region: Rect2i) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := clampi(region.position.x, 0, w)
	var y0 := clampi(region.position.y, 0, h)
	var x1 := clampi(region.position.x + region.size.x, 0, w)
	var y1 := clampi(region.position.y + region.size.y, 0, h)
	var minx := w
	var miny := h
	var maxx := -1
	var maxy := -1
	for y in range(y0, y1, step):
		for x in range(x0, x1, step):
			if not _is_backdrop(img.get_pixel(x, y), bgs):
				minx = mini(minx, x)
				miny = mini(miny, y)
				maxx = maxi(maxx, x)
				maxy = maxi(maxy, y)
	if maxx < minx:
		return Rect2i()
	minx = maxi(0, minx - step)
	miny = maxi(0, miny - step)
	maxx = mini(w - 1, maxx + step)
	maxy = mini(h - 1, maxy + step)
	return Rect2i(minx, miny, maxx - minx + 1, maxy - miny + 1)


## Second pass: character sheets often have beige around a grey/white plate.
static func _trim_inner_plate(img: Image, box: Rect2i, bgs: Array, step: int) -> Rect2i:
	for _i in 2:
		if box.size.x < 8 or box.size.y < 8:
			break
		var ix := maxi(1, box.size.x / 40)
		var iy := maxi(1, box.size.y / 40)
		var corners: Array = [
			img.get_pixel(box.position.x + ix, box.position.y + iy),
			img.get_pixel(box.end.x - 1 - ix, box.position.y + iy),
			img.get_pixel(box.position.x + ix, box.end.y - 1 - iy),
			img.get_pixel(box.end.x - 1 - ix, box.end.y - 1 - iy),
		]
		var med := Color(0, 0, 0, 0)
		for c in corners:
			med += c
		med /= 4.0
		var spread := 0.0
		for c in corners:
			spread = maxf(spread, absf(c.r - med.r) + absf(c.g - med.g) + absf(c.b - med.b))
		if spread > 0.09 or med.s > 0.12 or med.v < 0.55:
			break
		bgs.append(med)
		var nxt := _paint_bbox(img, bgs, step, Rect2i(0, 0, img.get_width(), img.get_height()))
		if nxt.size.x < 2 or nxt.size.y < 2:
			break
		var a1 := box.size.x * box.size.y
		var a2 := nxt.size.x * nxt.size.y
		if a2 < int(float(a1) * 0.10) or a2 > int(float(a1) * 0.95):
			break
		box = nxt
	return box


## Keep the main figure when a sheet also has inset thumbs on the side.
static func _primary_cluster(img: Image, box: Rect2i, bgs: Array, step: int) -> Rect2i:
	var counts: Array = []
	var peak := 0
	for x in range(box.position.x, box.end.x, step):
		var n := 0
		for y in range(box.position.y, box.end.y, step):
			if not _is_backdrop(img.get_pixel(x, y), bgs):
				n += 1
		counts.append(Vector2i(x, n))
		peak = maxi(peak, n)
	if peak < 1 or counts.is_empty():
		return box
	var thresh := maxi(1, int(float(peak) * 0.18))
	var best_paint := -1
	var best_x0 := box.position.x
	var best_x1 := box.end.x - 1
	var i := 0
	while i < counts.size():
		if counts[i].y < thresh:
			i += 1
			continue
		var j := i
		var paint := 0
		while j < counts.size() and counts[j].y >= thresh:
			paint += counts[j].y
			j += 1
		if paint > best_paint:
			best_paint = paint
			best_x0 = counts[i].x
			best_x1 = counts[j - 1].x
		i = j
	var inner := _paint_bbox(
		img, bgs, step,
		Rect2i(best_x0, box.position.y, best_x1 - best_x0 + step, box.size.y)
	)
	return inner if inner.size.x >= 2 else box


static func _is_skin(c: Color) -> bool:
	if c.a < 0.5:
		return false
	var chroma := absf(c.r - c.g) + absf(c.g - c.b)
	if c.v < 0.36 or c.v > 0.94:
		return false
	if c.s < 0.07 or c.s > 0.68:
		return false
	if chroma < 0.07:
		return false
	if c.r < c.b + 0.015:
		return false
	if c.r < 0.24:
		return false
	if c.g > c.r + 0.08:
		return false
	# Blonde / platinum hair is yellow-white, not skin.
	if absf(c.r - c.g) < 0.08 and c.v > 0.62 and c.b < c.g - 0.10:
		return false
	return true


static func _is_backdrop(c: Color, bgs: Array) -> bool:
	if c.a < 0.12:
		return true
	var chroma := absf(c.r - c.g) + absf(c.g - c.b)
	# Flat white/beige paper, independent of the sampled corner.
	if c.v > 0.90 and chroma < 0.10 and c.s < 0.08:
		return true
	for bg in bgs:
		var d: float = absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b)
		if d < 0.20 and (c.s < 0.18 or d < 0.11):
			return true
	return false


## Average of the right-center of a scene BG (where 立绘 sit). Never returns white.
static func sample_scene_fill(tex: Texture2D) -> Color:
	if tex == null:
		return OVAL_FILL
	var img: Image = _texture_rgba8(tex)
	if img == null:
		return OVAL_FILL
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < 2 or h < 2:
		return OVAL_FILL
	var pts: Array[Vector2] = [
		Vector2(0.72, 0.38), Vector2(0.82, 0.42), Vector2(0.76, 0.52),
		Vector2(0.68, 0.46), Vector2(0.85, 0.34), Vector2(0.78, 0.60),
	]
	var acc := Color(0, 0, 0, 0)
	for p in pts:
		acc += img.get_pixel(clampi(int(p.x * float(w - 1)), 0, w - 1), clampi(int(p.y * float(h - 1)), 0, h - 1))
	acc /= float(pts.size())
	acc.a = 1.0
	if acc.v > 0.72:
		acc = acc.darkened(0.45)
	return acc


static func _quant_fill(c: Color) -> Color:
	return Color(snappedf(c.r, 0.08), snappedf(c.g, 0.08), snappedf(c.b, 0.08), 1.0)


## Isolated RGBA8 pixels of a Texture2D. Atlas regions are cropped on the CPU.
static func _texture_rgba8(tex: Texture2D) -> Image:
	if tex == null:
		return null
	if tex is AtlasTexture:
		var at := tex as AtlasTexture
		var base := _texture_rgba8(at.atlas)
		if base == null:
			return null
		var r: Rect2 = at.region
		var region := Rect2i(int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y))
		region = region.intersection(Rect2i(0, 0, base.get_width(), base.get_height()))
		if region.size.x < 1 or region.size.y < 1:
			return base
		return ArtResolver.rgba8_copy(base.get_region(region))
	return ArtResolver.rgba8_copy(tex.get_image())


## Standing 立绘: wrap the full portrait in an oval vignette. No 抠图 — paint
## stays as drawn; the ellipse is the outer frame and cuts the bottom.
## Paper inside the oval is recoloured to `fill` (scene BG), never left white.
## `id` is a slot (`tom.bust`) or a character id (`tom`) for 幕间 companions.
## Upload is always a fresh RGBA8 ImageTexture (GLES-safe); same path on
## Android and Windows.
static func bust_texture(pack: ContentPack, id: String, fill: Color = Color(0, 0, 0, 0)) -> Texture2D:
	if pack == null or id == "":
		return null
	var use_fill: Color = _quant_fill(fill if fill.a > 0.01 else OVAL_FILL)
	var key := "%s|%s|%s" % [pack.id, id, use_fill.to_html(false)]
	if _bust_cache.has(key):
		return _bust_cache[key]
	var img: Image = pack.art.cpu_image(id)
	if img == null:
		img = pack.art.cpu_image(pack.character_art_id(id, "bust"))
	if img == null:
		img = pack.art.cpu_image(pack.character_art_id(id, "full"))
	var out: Texture2D = null
	if img != null:
		img = oval_frame(img, use_fill)
		out = ImageTexture.create_from_image(img)
	if _bust_cache.size() > 32:
		_bust_cache.clear()
	_bust_cache[key] = out
	return out


## Ellipse outer frame for a 立绘. Paint RGB is untouched. Paper / sheet pixels
## take `fill` (sampled scene BG). Soft translucent vignette on the rim, wider
## on the lower edge so the oval cuts the bottom. No 抠图.
## Writes a new RGBA8 image (never mutates the source / GPU buffer).
static func oval_frame(src: Image, fill: Color = Color(0, 0, 0, 0)) -> Image:
	var img: Image = ArtResolver.rgba8_copy(src)
	if img == null:
		return src
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < 4 or h < 4:
		return ArtResolver.gpu_safe(img)
	var long: int = maxi(w, h)
	if long > 720:
		var k := 720.0 / float(long)
		img.resize(maxi(4, int(w * k)), maxi(4, int(h * k)), Image.INTERPOLATE_LANCZOS)
		img = ArtResolver.rgba8_copy(img)
		if img == null:
			return src
		w = img.get_width()
		h = img.get_height()
	var use_fill: Color = fill if fill.a > 0.01 else OVAL_FILL
	var sheet: Color = _sheet_color(img)
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var rx := maxf(float(w) * 0.5 - 0.5, 4.0)
	var ry := maxf(float(h) * 0.5 - 0.5, 4.0)
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var nx := (float(x) + 0.5 - cx) / rx
			var ny := (float(y) + 0.5 - cy) / ry
			var d2 := nx * nx + ny * ny
			if d2 >= 1.0:
				continue
			var c: Color = img.get_pixel(x, y)
			var d := sqrt(d2)
			var lower := clampf(ny, 0.0, 1.0)
			var rim0 := lerpf(0.84, 0.55, lower * lower)
			var a := 1.0
			if d > rim0:
				var t := clampf((d - rim0) / maxf(1.0 - rim0, 0.001), 0.0, 1.0)
				a = 1.0 - t * t * (3.0 - 2.0 * t)
			var paper := _paper_mix(c, sheet)
			if paper > 0.001:
				c.r = lerpf(c.r, use_fill.r, paper)
				c.g = lerpf(c.g, use_fill.g, paper)
				c.b = lerpf(c.b, use_fill.b, paper)
			c.a *= a
			if c.a < 0.004:
				continue
			out.set_pixel(x, y, c)
	return ArtResolver.gpu_safe(out)


## #133 幕间 used this name. Same oval + scene fill; not a 抠图.
static func matte_sheet(src: Image, fill: Color = Color(0, 0, 0, 0)) -> Image:
	return oval_frame(src, fill)


static func _sheet_color(img: Image) -> Color:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var corners: Array[Color] = [
		img.get_pixel(0, 0),
		img.get_pixel(w - 1, 0),
		img.get_pixel(0, h - 1),
		img.get_pixel(w - 1, h - 1),
	]
	var acc := Color(0, 0, 0, 0)
	var n := 0
	for c in corners:
		if c.a > 0.5 and c.v > 0.70:
			acc += c
			n += 1
	if n == 0:
		return Color(0.96, 0.93, 0.86)
	return acc / float(n)


## How much of this pixel is the portrait sheet (not paint). Conservative:
## light + low chroma, close to the corner sheet or to white. Does not flood.
static func _paper_mix(c: Color, sheet: Color) -> float:
	if c.a < 0.08:
		return 0.0
	var chroma := absf(c.r - c.g) + absf(c.g - c.b)
	if c.v < 0.84 or chroma > 0.14:
		return 0.0
	var d_sheet := absf(c.r - sheet.r) + absf(c.g - sheet.g) + absf(c.b - sheet.b)
	var d_white := absf(c.r - 1.0) + absf(c.g - 1.0) + absf(c.b - 1.0)
	var paper := 0.0
	if d_sheet < 0.24:
		paper = 1.0 - d_sheet / 0.24
	if d_white < 0.20:
		paper = maxf(paper, 1.0 - d_white / 0.20)
	return paper * paper


static func _circle_mask(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var r := minf(w, h) * 0.5
	var cx := w * 0.5
	var cy := h * 0.5
	for y in h:
		for x in w:
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d > r:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif d > r - 1.2:
				var c := img.get_pixel(x, y)
				c.a *= clampf(r - d, 0.0, 1.0)
				img.set_pixel(x, y, c)


# --- pack UI kit (art slots of type "ui") ------------------------------------------

## Texture for a pack UI slot `<subject>.ui`, or null when the pack has none.
static func ui_texture(pack: ContentPack, subject: String) -> Texture2D:
	if pack == null:
		return null
	var r := pack.art_slot(subject + ".ui")
	if r.path == "":
		return null
	return pack.art.texture(subject + ".ui")


static func icon_texture(pack: ContentPack, name: String) -> Texture2D:
	return ui_texture(pack, "icon_" + name)


## Texture of an `icon` art slot (`<subject>.icon`: items, map hotspot markers), or null.
static func art_icon(pack: ContentPack, subject: String) -> Texture2D:
	if pack == null or pack.art_slot(subject + ".icon").path == "":
		return null
	return pack.art.texture(subject + ".icon")


## Small icon control: the pack's icon art, else a glyph label.
static func icon(pack: ContentPack, name: String, size: int = 22) -> Control:
	var tex := icon_texture(pack, name)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(size, size)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.tooltip_text = pack.art.label("icon_%s.ui" % name) if pack.art.label("icon_%s.ui" % name) != "" else (Zh.stat(name) if Zh.STAT.has(name) else "")
		tr.mouse_filter = Control.MOUSE_FILTER_PASS
		return tr
	var l := label(str(ICON_GLYPHS.get(name, "•")), int(size * 0.8), ACCENT)
	l.tooltip_text = Zh.stat(name) if Zh.STAT.has(name) else ""
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


## Icon + value pair for status bars.
static func stat_chip(pack: ContentPack, name: String, text: String, color: Color = TEXT, tip: String = "") -> HBoxContainer:
	var h := hbox(4)
	h.add_child(icon(pack, name, 20))
	var l := label(text, 15, color)
	h.add_child(l)
	if tip != "":
		h.tooltip_text = tip
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


const FRAME_PAD := 12


## Level and XP progress toward the next level (SRD thresholds) for the status bar.
static func xp_chip(pack: ContentPack, level: int, xp: int) -> Control:
	var h := hbox(4)
	h.add_child(icon(pack, "xp", 20))
	var cur := Srd.XP_BY_LEVEL[clampi(level - 1, 0, Srd.XP_BY_LEVEL.size() - 1)]
	var maxed := level >= Srd.XP_BY_LEVEL.size()
	var nxt := cur if maxed else Srd.XP_BY_LEVEL[level]
	h.add_child(label("%d 级" % level, 15, HEROIC))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(64, 10)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.min_value = cur
	bar.max_value = maxi(nxt, cur + 1)
	bar.value = clampi(xp, cur, nxt) if not maxed else bar.max_value
	bar.add_theme_stylebox_override("fill", style(HEROIC, 4, Color.TRANSPARENT, 0))
	h.add_child(bar)
	h.add_child(label("已满级" if maxed else "%d/%d" % [xp, nxt], 13, MUTED))
	h.tooltip_text = "经验值 %d（已满级）" % xp if maxed else "经验值 %d，升到 %d 级还需 %d" % [xp, level + 1, nxt - xp]
	for c in h.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_PASS
		c.tooltip_text = h.tooltip_text
	return h


## Dialogue box style: the pack's nine-slice `dialogue_frame.ui` when present, else a flat panel.
## Intimate scenes tint the frame toward the accent color.
## Text stays inside the slot's `content_inset` (left, top, right, bottom px clear of all
## ornaments); without one it stays inside the nine-slice margins, never under a corner piece.
static func dialogue_style(pack: ContentPack, intimate: bool) -> StyleBox:
	var tex := ui_texture(pack, "dialogue_frame")
	if tex == null:
		return style(Color("#3a1d36") if intimate else PANEL, 14, ACCENT if intimate else Color("#4a3560"))
	var slot: Dictionary = pack.art_slot("dialogue_frame.ui").slot
	var m: Array = slot.get("nine_slice", [64, 48, 64, 48])
	var inset: Array = slot.get("content_inset", [])
	if inset.size() != 4:
		inset = m.map(func(v): return float(v) + FRAME_PAD)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = float(m[0])
	sb.texture_margin_top = float(m[1])
	sb.texture_margin_right = float(m[2])
	sb.texture_margin_bottom = float(m[3])
	sb.content_margin_left = float(inset[0])
	sb.content_margin_top = float(inset[1])
	sb.content_margin_right = float(inset[2])
	sb.content_margin_bottom = float(inset[3])
	if intimate:
		sb.modulate_color = Color("#ffc4dc")
	return sb


## Interior of the dialogue frame's name plate (x, y, w, h in frame px), or an empty rect.
## The plate starts in the unstretched top-left corner piece, so x/y are also on-screen offsets;
## its width only grows when the frame is drawn wider than the texture.
static func dialogue_plate(pack: ContentPack) -> Rect2:
	if ui_texture(pack, "dialogue_frame") == null:
		return Rect2()
	var p: Array = pack.art_slot("dialogue_frame.ui").slot.get("name_plate", [])
	return Rect2(float(p[0]), float(p[1]), float(p[2]), float(p[3])) if p.size() == 4 else Rect2()


## Circular combat token from the character's portrait (cached per pack/char/size), with a
## ring colored by side; falls back to an initial on a colored disc.
static func token(pack: ContentPack, char_id: String, size: int, ring: Color, active: bool = false, dim: bool = false) -> Control:
	var holder := PanelContainer.new()
	holder.custom_minimum_size = Vector2(size, size)
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color("#22182e")
	rs.set_corner_radius_all(size / 2)
	rs.set_border_width_all(4 if active else 2)
	rs.border_color = ACCENT if active else ring
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		rs.set_content_margin(side, 3)
	holder.add_theme_stylebox_override("panel", rs)
	var sid := pack.character_art_id(char_id, "token")
	var art := pack.art_slot(sid)
	var own_token: bool = str(art.fallback) in ["exact", "default"]
	holder.tooltip_text = pack.art.label(sid) if pack.art.label(sid) != "" else str(pack.character(char_id).get("name", ""))
	if own_token:
		# Pack tokens carry their own party / enemy ring; only the turn highlight is drawn on top.
		rs.bg_color = Color.TRANSPARENT
		rs.border_color = ACCENT if active else Color.TRANSPARENT
	var tex := pack.art.texture(sid) if own_token else _token_texture(pack, char_id, size)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		holder.add_child(tr)
	else:
		var l := label(str(pack.character(char_id).get("name", char_id)).substr(0, 1), int(size * 0.45), ring)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		holder.add_child(l)
	if dim:
		holder.modulate = Color(0.55, 0.55, 0.6, 0.8)
	return holder


static func _token_texture(pack: ContentPack, char_id: String, size: int) -> Texture2D:
	var key := "%s|%s|%d" % [pack.id, char_id, size]
	if _token_cache.has(key):
		return _token_cache[key]
	var src := pack.art.texture(pack.character_art_id(char_id, "portrait"))
	var out: Texture2D = null
	if src != null:
		var img := src.get_image()
		if img.is_compressed():
			img.decompress()
		var side := mini(img.get_width(), img.get_height())
		# Portraits frame the face in the upper part; crop a top-centred square.
		img = img.get_region(Rect2i((img.get_width() - side) / 2, 0, side, side))
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGBA8)
		var r := size / 2.0
		for y in size:
			for x in size:
				var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
				if d > r:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
				elif d > r - 1.0:
					var c := img.get_pixel(x, y)
					c.a *= r - d
					img.set_pixel(x, y, c)
		out = ImageTexture.create_from_image(img)
	_token_cache[key] = out
	return out
