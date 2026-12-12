class_name DialoguePanel
extends PanelContainer
## Renders SceneRunner.view(): portrait, speaker, text, roll/moral results and choices.
## Intimate nodes get a distinct accent and their play-style tags; numbers are always shown.
## Player settings (autoload `Settings`): text reveals at the chosen speed (tap the box to show it
## all), auto-advance takes a lone plain 继续 after a pause, skip-read-text shows already-read
## nodes at once and moves past their lone 继续 quickly, and the font size scales the reading text.

signal wiki_requested(entry_id: String)

const TEXT_MIN_H := 96.0
const TEXT_MAX_H := 240.0
const BASE_TOP := -356.0
const PORTRAIT_SIZE := Vector2(176, 222)
const PORTRAIT_SMALL := Vector2(140, 176)
const PORTRAIT_FADE := 0.22

var runner: SceneRunner
var pack: ContentPack
var _portrait_box: Control
var _portrait_key := ""
var _speaker: Label
var _tags: Label
var _text: RichTextLabel
var _results: RichTextLabel
var _choices: VBoxContainer
var _pending_lines: Array = []
var _plate: MarginContainer
var _scroll: ScrollContainer
var _inner: VBoxContainer
## Set by the owner while another panel covers the dialogue: freezes reveal and auto-advance.
var paused := false
var _view := {}
var _shown := 0.0
var _total := 0
var _auto_t := -1.0
var _fast := false

## Node types whose lone 继续 may be taken automatically (never intimate, combat, checks or endings).
const AUTO_TYPES := ["dialogue", "rest"]
const SKIP_DELAY := 0.25


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 340)
	offset_top = BASE_TOP
	offset_left = 16
	offset_right = -16
	offset_bottom = -16
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var outer := UiKit.vbox(6)
	add_child(outer)
	_plate = MarginContainer.new()
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_speaker = UiKit.label("", 20, UiKit.ACCENT_2)
	_speaker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_plate.add_child(_speaker)
	outer.add_child(_plate)
	var h := UiKit.hbox(16)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(h)
	_portrait_box = Control.new()
	_portrait_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_portrait_box)
	var v := UiKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = TEXT_MIN_H
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var inner := UiKit.vbox(6)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	_scroll = scroll
	_inner = inner
	_tags = UiKit.label("", 14, UiKit.ACCENT, true)
	inner.add_child(_tags)
	_results = UiKit.rich()
	inner.add_child(_results)
	_text = UiKit.rich()
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	inner.add_child(_text)
	_choices = UiKit.vbox(4)
	v.add_child(_choices)
	gui_input.connect(_on_gui_input)
	var st := _settings()
	if st != null:
		st.changed.connect(_on_settings_changed)


## Grow the box upward to fit the text (up to a cap) so lines are not cut at the scroll edge.
## Rich text only knows its wrapped height after a layout pass at its final width, so this
## re-checks every frame instead of trusting the first measurement.
func _process(delta: float) -> void:
	if not visible:
		return
	if not paused:
		_tick(delta)
	var h := clampf(_inner.get_combined_minimum_size().y, TEXT_MIN_H, TEXT_MAX_H * UiKit.text_scale(self))
	if not is_equal_approx(h, _scroll.custom_minimum_size.y):
		_scroll.custom_minimum_size.y = h
		_reflow()


## A control that grew past its offsets keeps that size; reset so the box can shrink again.
func _reflow() -> void:
	offset_top = BASE_TOP


func bind(p_runner: SceneRunner, p_pack: ContentPack) -> void:
	runner = p_runner
	pack = p_pack
	_portrait_key = ""
	runner.node_changed.connect(_on_node)
	runner.lines_emitted.connect(func(lines): _pending_lines.append_array(lines))


func _on_node(v: Dictionary) -> void:
	visible = true
	_render(v)


func _fmt_line(l: String) -> String:
	if l.begins_with("道德骰："):
		var col := UiKit.GREY
		if l.ends_with("→ " + Zh.branch("heroic")):
			col = UiKit.HEROIC
		elif l.ends_with("→ " + Zh.branch("evil")):
			col = UiKit.EVIL
		return "[color=#%s]%s[/color]" % [col.to_html(false), l]
	if l.begins_with("【重赏】") or l.begins_with("【奖励】") or l.contains(" 级！"):
		return "[color=#%s]%s[/color]" % [UiKit.HEROIC.to_html(false), l]
	if l.ends_with("→ 成功") or l.begins_with("大成功"):
		return "[color=#9be39b]%s[/color]" % l
	if l.ends_with("→ 失败") or l.begins_with("大失败"):
		return "[color=#f09090]%s[/color]" % l
	if l.contains("→") or l.contains("声望") or l.contains("获得") or l.contains("好感") or l.contains(Zh.axis("good_evil")) or l.contains(Zh.axis("law_chaos")):
		return "[color=#e8c8ff]%s[/color]" % l
	return "[color=#b9a7c4]%s[/color]" % l


## Portrait-shaped (taller than wide) so the feathered bust reads as a figure, not a square tile.
func portrait_size() -> Vector2:
	var narrow := is_inside_tree() and get_viewport_rect().size.x < 900.0
	return PORTRAIT_SMALL if narrow else PORTRAIT_SIZE


## Same speaker and expression keeps the portrait in place; a change fades the new one in.
func _show_portrait(speaker: String, slot_id: String) -> void:
	var key := "%s|%s" % [speaker, slot_id]
	if key == _portrait_key and _portrait_box.get_child_count() > 0:
		return
	_portrait_key = key
	UiKit.clear(_portrait_box)
	_portrait_box.visible = speaker != ""
	if speaker == "":
		_portrait_box.custom_minimum_size = Vector2.ZERO
		return
	var sz := portrait_size()
	_portrait_box.custom_minimum_size = sz
	var p := UiKit.portrait(pack, speaker, sz, slot_id)
	# The box reserves the space; a minimum size here would be folded into the offsets while the
	# box is still zero-sized and leave the portrait twice as large once it is laid out.
	p.custom_minimum_size = Vector2.ZERO
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_box.add_child(p)
	if is_inside_tree():
		p.modulate.a = 0.0
		p.position.y = 8.0
		var tw := p.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 1.0, PORTRAIT_FADE)
		tw.tween_property(p, "position:y", 0.0, PORTRAIT_FADE)


func _render(v: Dictionary) -> void:
	_show_portrait(str(v.get("speaker", "")), str(v.get("portrait", "")))
	_speaker.text = str(v.get("speaker_name", ""))
	var intimate: bool = v.type == "intimate"
	var shown := Zh.tags(v.tags)
	_tags.text = ("♥ " + " · ".join(shown)) if intimate and not shown.is_empty() else ""
	_tags.visible = _tags.text != ""
	var sb := UiKit.dialogue_style(pack, intimate)
	add_theme_stylebox_override("panel", sb)
	_place_speaker(sb)
	_reflow()
	_results.clear()
	var d20 := UiKit.icon_texture(pack, "d20")
	var mdie := UiKit.icon_texture(pack, "moral_die")
	for i in _pending_lines.size():
		var l := str(_pending_lines[i])
		var ic: Texture2D = mdie if l.begins_with("道德骰：") else (d20 if l.ends_with("→ 成功") or l.ends_with("→ 失败") else null)
		if ic != null:
			_results.add_image(ic, 20, 20)
			_results.append_text(" ")
		_results.append_text(_fmt_line(l) + ("\n" if i < _pending_lines.size() - 1 else ""))
	_results.visible = not _pending_lines.is_empty()
	_pending_lines.clear()
	_text.text = str(v.text)
	_view = v
	_apply_font()
	_start_reveal(v)
	UiKit.clear(_choices)
	for c in v.choices:
		var idx: int = c.index
		var label: String = str(c.text)
		if not c.enabled:
			label += "  — " + str(c.reason)
		var b := UiKit.button(label, func(): _choose(v.choices.find(c)))
		var kind := str(c.get("kind", ""))
		var ic: Texture2D = UiKit.icon_texture(pack, "moral_die" if kind == "moral" else "d20") if kind != "" else null
		if kind != "":
			b.pressed.connect(func(): UiKit.ui_sfx("dice"))
		if ic != null:
			b.icon = ic
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 26)
		b.disabled = not c.enabled
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = false
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", _px(18))
		_choices.add_child(b)
	if _choices.get_child_count() > 0:
		UiKit.focus_later(_choices.get_child(0) as Button)


## With a framed kit the speaker row is pulled out of the content area onto the frame's name
## plate and takes no layout height; otherwise it is an ordinary first row.
func _place_speaker(sb: StyleBox) -> void:
	_plate.visible = _speaker.text != ""
	var plate := UiKit.dialogue_plate(pack)
	var on_plate := _plate.visible and plate.has_area()
	var ml := int(plate.position.x - sb.content_margin_left) if on_plate else 0
	var mt := int(plate.position.y - sb.content_margin_top) if on_plate else 0
	_plate.add_theme_constant_override("margin_left", ml)
	_plate.add_theme_constant_override("margin_top", mt)
	_plate.add_theme_constant_override("margin_bottom", maxi(-(int(plate.size.y) + mt), 0) if on_plate else 0)
	_speaker.custom_minimum_size = plate.size if on_plate else Vector2.ZERO
	_speaker.clip_text = on_plate
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if on_plate else HORIZONTAL_ALIGNMENT_LEFT


func _choose(view_index: int) -> void:
	_auto_t = -1.0
	runner.choose(view_index)


# --- reading settings --------------------------------------------------------------------------

func _settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("Settings")  # zh-ok: autoload name


func _px(base: int) -> int:
	var st := _settings()
	var k: float = st.font_scale() if st != null else 1.0
	return roundi(base * k * UiKit.text_scale(self))


func _apply_font() -> void:
	UiKit.rich_font_size(_text, _px(18))
	UiKit.rich_font_size(_results, _px(16))
	_speaker.add_theme_font_size_override("font_size", _px(20))
	for b in _choices.get_children():
		if b is Button:
			b.add_theme_font_size_override("font_size", _px(18))


func _on_settings_changed() -> void:
	if _view.is_empty():
		return
	_apply_font()
	if not revealing():
		_auto_t = -1.0
		_arm_auto()


func _start_reveal(v: Dictionary) -> void:
	var st := _settings()
	_auto_t = -1.0
	_total = _text.get_total_character_count()
	_fast = st != null and st.skip_read and bool(v.get("read", false))
	var cps: float = st.chars_per_second() if st != null else 0.0
	if st == null or cps <= 0.0 or _fast or _total == 0:
		_finish_reveal()
		return
	_shown = 0.0
	_text.visible_characters = 0


func revealing() -> bool:
	return _text.visible_characters >= 0


func _finish_reveal() -> void:
	_text.visible_characters = -1
	_arm_auto()


## Auto-advance only ever takes a single enabled plain choice on a dialogue or rest node.
func auto_eligible(v: Dictionary) -> bool:
	var ch: Array = v.get("choices", [])
	return str(v.get("type", "")) in AUTO_TYPES and ch.size() == 1 and ch[0].enabled and str(ch[0].get("kind", "")) == ""


func _arm_auto() -> void:
	var st := _settings()
	if st == null or not auto_eligible(_view):
		return
	if _fast:
		_auto_t = SKIP_DELAY
	elif st.auto_advance:
		_auto_t = st.auto_seconds() + minf(_total * 0.02, 3.0)


func _tick(delta: float) -> void:
	if revealing():
		var st := _settings()
		_shown += delta * (st.chars_per_second() if st != null else 1000.0)
		if _shown >= _total:
			_finish_reveal()
		else:
			_text.visible_characters = int(_shown)
	elif _auto_t > 0.0:
		_auto_t -= delta
		if _auto_t <= 0.0 and runner != null and runner.active:
			_choose(0)


func _on_gui_input(e: InputEvent) -> void:
	var tap: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed)
	if tap and revealing():
		_finish_reveal()
		accept_event()


## Shows leftover result lines after the runner ended (returning to map).
func show_summary_then_hide() -> void:
	if _pending_lines.is_empty():
		visible = false
		return
	var v := {"type": "dialogue", "speaker": "", "speaker_name": "", "text": "", "tags": [], "choices": []}
	_render(v)
	var b := UiKit.button("继续", func(): visible = false)
	_choices.add_child(b)
	UiKit.focus_later(b)
