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


static func make_theme() -> Theme:
	var t := Theme.new()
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
	t.set_stylebox("normal", "LineEdit", style(Color("#22182e"), 8, Color("#5a4278"), 8))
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
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_ALL
	if min_w > 0:
		b.custom_minimum_size.x = min_w
	b.custom_minimum_size.y = 40
	return b


static func rich(min_h: int = 0) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = min_h == 0
	r.scroll_active = min_h > 0
	r.scroll_following = min_h > 0
	r.custom_minimum_size.y = min_h
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.selection_enabled = false
	return r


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
static func portrait(pack: ContentPack, char_id: String, size: Vector2 = Vector2(150, 150), slot_id: String = "") -> Control:
	var c := pack.character(char_id)
	var sid := slot_id if slot_id != "" else pack.character_art_id(char_id, "portrait")
	var tex := pack.art.texture(sid)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = size
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		return tr
	var slot := pack.art_slot(sid)
	var p := PanelContainer.new()
	p.custom_minimum_size = size
	p.add_theme_stylebox_override("panel", style(Color(str(slot.placeholder_color if slot.placeholder_color != "" else "#6a5a7a")), 16, Color("#ffffff40")))
	var l := label(str(c.get("name", char_id)).substr(0, 1), 56, Color("#ffffffd0"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p
