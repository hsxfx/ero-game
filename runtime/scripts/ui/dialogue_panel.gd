class_name DialoguePanel
extends PanelContainer
## Renders SceneRunner.view(): portrait, speaker, text, roll/moral results and choices.
## Intimate nodes get a distinct accent and their play-style tags; numbers are always shown.
## Player settings (autoload `Settings`): text reveals at the chosen speed (tap the box to show it
## all), auto-advance takes a lone plain 继续 after a pause, skip-read-text shows already-read
## nodes at once and moves past their lone 继续 quickly, and the font size scales the reading text.

signal wiki_requested(entry_id: String)

const TEXT_MIN_H := 40.0
const TEXT_MAX_H := 140.0
const STAGE_TEXT_MAX_H := 176.0
const AVATAR := 160.0
const BUST_H := 700.0
## Fraction of 立绘 height that tucks behind the box, so the oval's soft lower rim meets the panel.
const BUST_TUCK := 0.08
const BOX_PAD := 16.0
const STAGE_COLOR := Color("#c4b4ce")

var runner: SceneRunner
var pack: ContentPack
var _portrait_box: Control
var _speaker: Label
var _tags: Label
var _text: RichTextLabel
var _results: RichTextLabel
var _choices: VBoxContainer
var _pending_lines: Array = []
var _plate: MarginContainer
## Set by the owner while another panel covers the dialogue: freezes reveal and auto-advance.
var paused := false
## 幕间 owns the screen: node_changed must not unhide this ADV box.
var suppressed := false
## Nested 幕间 player: dock to the host box, never use ADV bottom-of-viewport offsets.
var embedded := false
var _view := {}
var _shown := 0.0
var _total := 0
var _auto_t := -1.0
var _fast := false
var _last_speaker := ""
var _bust: TextureRect
var _bust_sid := ""
var _bust_fill_key := ""
var _mode := "spoken"
var _settle := 0
var _want := 0.0
var _stage_before: RichTextLabel
var _stage_after: RichTextLabel
var _stage_mat: ShaderMaterial
var _sheet: ChoiceSheet
## Bottom of the top bar; branching choice overlay stays below it.
var hud_floor := 80.0
var _gap_before: Control
var _gap_after: Control
var _lex: PanelContainer
var _lex_title: Label
var _lex_body: Label
var _clicked_meta := false
var _side := 0.28

## Node types whose lone 继续 may be taken automatically (never intimate, combat, checks or endings).
const AUTO_TYPES := ["dialogue", "rest"]
const SKIP_DELAY := 0.25


func _init() -> void:
	clip_contents = false
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 120)
	offset_top = -160
	offset_left = 24
	offset_right = -24
	offset_bottom = -16
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bust = TextureRect.new()
	_bust.name = "adv_bust"
	_bust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bust.stretch_mode = TextureRect.STRETCH_SCALE
	_bust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bust.visible = false
	var outer := UiKit.vbox(6)
	add_child(outer)
	_plate = MarginContainer.new()
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_speaker = UiKit.label("", 20, UiKit.ACCENT_2)
	_speaker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speaker.custom_minimum_size.y = 22
	_plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plate.add_child(_speaker)
	var h := UiKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	outer.add_child(h)
	_portrait_box = UiKit.vbox()
	h.add_child(_portrait_box)
	var v := UiKit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	# Speaker name stays in the text column. Bottom-left avatar is omitted
	# when the right-side 立绘 is on; HUD party circles are separate.
	v.add_child(_plate)
	_tags = UiKit.label("", 14, UiKit.ACCENT, true)
	v.add_child(_tags)
	_results = UiKit.rich()
	_results.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	v.add_child(_results)
	_text = UiKit.rich()
	_text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_text.fit_content = true
	_text.scroll_active = false
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_stage_mat = _make_stage_mat()
	_stage_before = _make_stage_label()
	_stage_after = _make_stage_label()
	_gap_before = _make_gap()
	_gap_after = _make_gap()
	v.add_child(_stage_before)
	v.add_child(_gap_before)
	v.add_child(_text)
	v.add_child(_gap_after)
	v.add_child(_stage_after)
	_choices = UiKit.vbox(4)
	v.add_child(_choices)
	_sheet = ChoiceSheet.new()
	_sheet.confirmed.connect(_choose)
	_sheet.cancelled.connect(func(): pass)
	_text.meta_underlined = false
	_text.meta_clicked.connect(_on_meta)
	_text.gui_input.connect(_on_text_gui_input)
	_make_lex()
	gui_input.connect(_on_gui_input)
	set_process_unhandled_input(true)
	var st := _settings()
	if st != null:
		st.changed.connect(_on_settings_changed)


func _headless_fast() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	for a in OS.get_cmdline_user_args():
		if a == "--smoke-test" or a == "--campaign-smoke":
			return true
	return false


## Campaign/boot smoke skips CPU 立绘 work. Headless capture still binds busts.
func _skip_portraits() -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "--smoke-test" or a == "--campaign-smoke":
			return true
	return false


## Grow the box upward to the text (capped) so a two-line beat is not trapped in a half-screen plate.
## Rich text only knows its wrapped height after a layout pass at its final width, so this
## re-checks a few frames after each node instead of every idle frame (campaign smoke OOMs otherwise).
func _process(delta: float) -> void:
	if not visible:
		if _bust != null:
			_bust.visible = false
		if _sheet != null:
			_sheet.visible = false
		if _lex != null:
			_lex.visible = false
		return
	if _sheet != null:
		_sheet.visible = (not paused) and (not suppressed) and _sheet.has_options()
	if paused and _lex != null and _lex.visible:
		hide_intro()
	if not paused:
		_tick(delta)
	if _settle <= 0:
		return
	_settle -= 1
	_measure_text()
	_reflow()
	_place_sheet()


func _is_narration(v: Dictionary) -> bool:
	if str(v.get("presentation", "")) == "narration":
		return true
	if str(v.get("presentation", "")) == "spoken":
		return false
	return str(v.get("speaker", "")) == ""


func _measure_text() -> void:
	var cap := TEXT_MAX_H * UiKit.text_scale(self)
	if _mode == "narration":
		cap = minf(cap, 110.0 * UiKit.text_scale(self))
	elif _has_stage(_view):
		cap = STAGE_TEXT_MAX_H * UiKit.text_scale(self)
	var th := maxf(float(_text.get_content_height()), TEXT_MIN_H)
	if th > cap:
		_text.fit_content = false
		_text.scroll_active = true
		_text.custom_minimum_size.y = cap
	else:
		_text.fit_content = true
		_text.scroll_active = false
		_text.custom_minimum_size.y = th


## Size the plate to text + choices. Spoken no longer reserves a bottom-left avatar.
func _reflow() -> void:
	var extra: float = 0.0
	if _tags.visible:
		extra += _tags.get_combined_minimum_size().y + 4.0
	if _results.visible:
		extra += float(_results.get_content_height()) + 4.0
	if _stage_before.visible:
		extra += float(_stage_before.get_content_height()) + 2.0
	if _gap_before.visible:
		extra += _gap_before.custom_minimum_size.y
	if _gap_after.visible:
		extra += _gap_after.custom_minimum_size.y
	if _stage_after.visible:
		extra += float(_stage_after.get_content_height()) + 2.0
	var text_h: float = _text.custom_minimum_size.y + extra
	var sheet_open: bool = _sheet != null and _sheet.visible
	var choice_h: float = 0.0 if sheet_open else (_choices.get_combined_minimum_size().y if _choices.get_child_count() > 0 else 0.0)
	if not sheet_open:
		_fit_in_box_choices()
	var name_h: float = 26.0 if _plate.visible else 0.0
	var use_avatar: bool = _portrait_box.visible
	var body: float = maxf(_avatar_px(), text_h) if use_avatar else text_h
	var want: float = BOX_PAD + name_h + body + choice_h + 10.0
	var view_h: float = get_viewport_rect().size.y if is_inside_tree() else 720.0
	var cap_h: float = minf(210.0 * UiKit.text_scale(self), view_h * 0.28)
	if _mode == "narration":
		cap_h = minf(cap_h, 150.0 * UiKit.text_scale(self))
	elif _has_stage(_view):
		cap_h = minf(260.0 * UiKit.text_scale(self), view_h * 0.34)
	if use_avatar:
		cap_h = maxf(cap_h, _avatar_px() + name_h + BOX_PAD + 36.0)
	if sheet_open:
		cap_h = minf(cap_h, 160.0 * UiKit.text_scale(self))
	if embedded:
		var host := get_parent() as Control
		var room := host.size.y if host != null and host.size.y > 1.0 else view_h * 0.5
		if sheet_open:
			cap_h = minf(cap_h, maxf(room * 0.36, 92.0))
		else:
			cap_h = maxf(cap_h, minf(maxf(room - 8.0, 92.0), view_h * 0.62))
	want = clampf(want, 92.0, cap_h)
	if embedded:
		_reflow_embedded(want)
		return
	if is_equal_approx(want, _want) and is_equal_approx(offset_top, -want):
		return
	_want = want
	offset_left = 48 if _mode == "narration" else 24
	offset_right = -48 if _mode == "narration" else -24
	offset_bottom = -16
	offset_top = -want
	custom_minimum_size.y = 0
	size.y = 0
	if not _skip_portraits():
		_place_bust()


## 幕间 host is already padded below the HUD; stay inside it, anchored to its bottom.
func _reflow_embedded(want: float) -> void:
	var host := get_parent() as Control
	var room := host.size.y if host != null and host.size.y > 1.0 else want
	if room > 1.0:
		want = minf(want, maxf(room - 4.0, 92.0))
	if is_equal_approx(want, _want) and is_equal_approx(offset_top, -want) and is_equal_approx(anchor_top, 1.0):
		return
	_want = want
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 0
	offset_right = 0
	offset_bottom = 0
	offset_top = -want
	custom_minimum_size.y = 0
	size.y = 0
	if not _skip_portraits():
		_place_bust()


func bind(p_runner: SceneRunner, p_pack: ContentPack) -> void:
	if runner != null:
		if runner.node_changed.is_connected(_on_node):
			runner.node_changed.disconnect(_on_node)
	runner = p_runner
	pack = p_pack
	runner.node_changed.connect(_on_node)
	runner.lines_emitted.connect(func(lines): _pending_lines.append_array(lines))
	if get_parent() != null and _bust.get_parent() != get_parent():
		if _bust.get_parent() != null:
			_bust.get_parent().remove_child(_bust)
		get_parent().add_child(_bust)
		get_parent().move_child(_bust, maxi(get_index(), 0))
	if get_parent() != null and _sheet.get_parent() != get_parent():
		if _sheet.get_parent() != null:
			_sheet.get_parent().remove_child(_sheet)
		get_parent().add_child(_sheet)


func _on_node(v: Dictionary) -> void:
	if suppressed:
		if _sheet != null:
			_sheet.hide_sheet()
		return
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


func _render(v: Dictionary) -> void:
	hide_intro()
	UiKit.clear(_portrait_box)
	_mode = "narration" if _is_narration(v) else "spoken"
	var speaker := str(v.get("speaker", "")) if _mode == "spoken" else ""
	var show_bust := false
	if _skip_portraits():
		_bust.visible = false
		_bust.texture = null
		_bust_sid = ""
		_bust_fill_key = ""
	else:
		show_bust = _bind_bust(v, speaker)
	# Right-side 立绘 replaces the bottom-left dialogue avatar. HUD circles stay.
	_portrait_box.visible = speaker != "" and not show_bust
	if _portrait_box.visible:
		var av := _avatar_px()
		_portrait_box.custom_minimum_size = Vector2(av, av)
		_portrait_box.add_child(UiKit.portrait(pack, speaker, Vector2(av, av), str(v.get("portrait", ""))))
		if speaker != _last_speaker and not _headless_fast():
			_portrait_box.modulate.a = 0.0
			var tw := create_tween()
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(_portrait_box, "modulate:a", 1.0, 0.32)
		else:
			_portrait_box.modulate.a = 1.0
	else:
		_portrait_box.custom_minimum_size = Vector2.ZERO
		_portrait_box.modulate.a = 1.0
	_last_speaker = speaker
	var sname := str(v.get("speaker_name", ""))
	if sname == "" and speaker != "" and pack != null:
		sname = str(pack.character(speaker).get("name", speaker))
	_speaker.text = sname if _mode == "spoken" else ""
	var intimate: bool = v.type == "intimate"
	var shown := Zh.tags(v.tags)
	_tags.text = ("♥ " + " · ".join(shown)) if intimate and not shown.is_empty() else ""
	_tags.visible = _tags.text != ""
	var sb := UiKit.dialogue_style(pack, intimate)
	if _mode == "narration" and not intimate:
		sb = UiKit.style(Color(0.10, 0.07, 0.14, 0.78), 12, Color("#3a3048"))
	add_theme_stylebox_override("panel", sb)
	_place_speaker(sb)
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
	var speech := AdvReading.colorize(str(v.get("text", "")), pack)
	_bind_stage(v)
	# Unframed ADV: keep the speaker name in the text column (label) and in-flow so it cannot clip away.
	# When 动作 sits in this box, the name stays on the plate so the slanted lines stay aligned.
	if _mode == "spoken" and _speaker.text != "" and not UiKit.dialogue_plate(pack).has_area() and not _has_stage(v):
		_text.text = "[color=#8fd3c7]%s[/color]\n%s" % [_speaker.text, speech]
		_plate.visible = false
	else:
		_text.text = speech
	_text.modulate = Color("#cbb8d6") if _mode == "narration" else Color.WHITE
	_view = v
	_apply_font()
	_start_reveal(v)
	UiKit.clear(_choices)
	if needs_confirm(v):
		_sheet.present(v.choices, _px(18))
	else:
		_sheet.hide_sheet()
		for c in v.choices:
			if _hides_continue(v) and _is_continue_choice(c):
				continue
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
			b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			b.add_theme_font_size_override("font_size", _px(18))
			_choices.add_child(b)
		if _choices.get_child_count() > 0:
			UiKit.focus_later(_choices.get_child(0) as Button)
	_measure_text()
	_reflow()
	_place_sheet()
	var sheet_open: bool = _sheet != null and _sheet.visible
	_settle = 4 if sheet_open or not _headless_fast() else 0


func _has_stage(v: Dictionary) -> bool:
	return not v.get("stage_before", []).is_empty() or not v.get("stage_after", []).is_empty()


func _make_stage_mat() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/ui/stage_slant.gdshader")
	mat.set_shader_parameter("slant", 0.12)
	return mat


func _make_stage_label() -> RichTextLabel:
	var l := UiKit.rich()
	l.visible = false
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.material = _stage_mat
	l.meta_underlined = false
	l.meta_clicked.connect(_on_meta)
	l.gui_input.connect(_on_text_gui_input)
	return l


## Spoken stays default size/weight. Directions are lighter, smaller, a slight shear, no 括号.
func _bind_stage(v: Dictionary) -> void:
	var before: Array = v.get("stage_before", []) if _mode == "spoken" else []
	var after: Array = v.get("stage_after", []) if _mode == "spoken" else []
	var before_txt := AdvReading.colorize("\n".join(PackedStringArray(before)), pack)
	var after_txt := AdvReading.colorize("\n".join(PackedStringArray(after)), pack)
	_stage_before.add_theme_color_override("default_color", STAGE_COLOR)
	_stage_after.add_theme_color_override("default_color", STAGE_COLOR)
	_stage_before.text = before_txt
	_stage_after.text = after_txt
	_stage_before.visible = before_txt != ""
	_stage_after.visible = after_txt != ""
	var speech_on := str(v.get("text", "")).strip_edges() != ""
	_gap_before.visible = _stage_before.visible and speech_on
	_gap_after.visible = _stage_after.visible and speech_on
	var px := _px(16)
	UiKit.rich_font_size(_stage_before, px)
	UiKit.rich_font_size(_stage_after, px)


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


func _bind_bust(v: Dictionary, speaker: String) -> bool:
	if pack == null or speaker == "" or _mode != "spoken":
		_bust.visible = false
		_bust.texture = null
		_bust_sid = ""
		_bust_fill_key = ""
		return false
	_bust_sid = str(v.get("bust", pack.character_art_id(speaker, "bust")))
	var fill: Color = _stage_fill()
	_bust_fill_key = fill.to_html(false)
	var tex: Texture2D = UiKit.bust_texture(pack, _bust_sid, fill)
	if tex == null:
		_bust.visible = false
		_bust.texture = null
		return false
	_bust.texture = tex
	_bust.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if embedded else TextureRect.STRETCH_SCALE
	_bust.visible = visible
	_place_bust()
	return _bust.visible and _bust.texture != null


func _stage_fill() -> Color:
	var p := get_parent()
	if p != null:
		for c in p.get_children():
			if c is SceneBackdrop:
				return (c as SceneBackdrop).sample_fill()
	return UiKit.OVAL_FILL


func _avatar_px() -> float:
	return AVATAR * UiKit.text_scale(self)


## 立绘 sits into the box through the oval's soft lower rim.
func _place_bust() -> void:
	if not _bust.visible or not is_inside_tree() or _bust.texture == null:
		return
	if _bust_sid != "" and pack != null:
		var fill: Color = _stage_fill()
		var key := fill.to_html(false)
		if key != _bust_fill_key:
			_bust_fill_key = key
			var tex: Texture2D = UiKit.bust_texture(pack, _bust_sid, fill)
			if tex != null:
				_bust.texture = tex
	var r := get_global_rect()
	if r.size.y < 48.0:
		return
	var view := get_viewport_rect().size
	var tw := float(_bust.texture.get_width())
	var th := float(_bust.texture.get_height())
	var aspect := tw / maxf(th, 1.0)
	var k := UiKit.text_scale(self)
	var h := BUST_H * k
	var w := h * aspect
	var max_w := view.x * 0.52
	if w > max_w:
		w = max_w
		h = w / maxf(aspect, 0.01)
	var tuck := h * BUST_TUCK
	var room := maxf(r.position.y + tuck - 48.0, 120.0)
	if h > room:
		h = room
		w = h * aspect
		tuck = h * BUST_TUCK
	_bust.size = Vector2(w, h)
	var x := r.end.x - w + 16.0
	x = clampf(x, 8.0, view.x - w - 4.0)
	var y := r.position.y - h + tuck
	if embedded:
		var host := get_parent() as Control
		if host != null:
			y = maxf(host.global_position.y, y)
	_bust.global_position = Vector2(x, y)
	_bust.modulate = Color(1, 1, 1, 1)


func _choose(view_index: int) -> void:
	_auto_t = -1.0
	if _sheet != null:
		_sheet.hide_sheet()
	if runner != null:
		runner.choose(view_index)


## More than one option: select, then 确定. 取消 clears the pick without committing.
static func needs_confirm(v: Dictionary) -> bool:
	return v.get("choices", []).size() > 1


func select_option(i: int) -> void:
	if _sheet != null:
		_sheet.select_option(i)


func cancel_selection() -> void:
	if _sheet != null:
		_sheet.cancel_selection()


func confirm_selection() -> void:
	if _sheet != null:
		_sheet.confirm_selection()


func awaiting_choice() -> bool:
	return visible and _sheet != null and _sheet.visible


func _fit_in_box_choices() -> void:
	var w := _choices.size.x
	if w < 16.0:
		w = size.x - 48.0
	for b in _choices.get_children():
		if b is Button:
			UiKit.fit_wrap_button(b as Button, w)


func _place_sheet() -> void:
	if _sheet == null or not _sheet.visible or not is_inside_tree():
		return
	var box := get_global_rect()
	var top := hud_floor
	if embedded:
		var host := get_parent() as Control
		if host != null:
			top = maxf(top, host.global_position.y + 4.0)
	_sheet.layout_in(box, top)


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
	var stage_px := _px(16)
	UiKit.rich_font_size(_stage_before, stage_px)
	UiKit.rich_font_size(_stage_after, stage_px)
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
			UiKit.ui_sfx("advance")
			_choose(0)


func _on_gui_input(e: InputEvent) -> void:
	if not _is_tap(e):
		return
	if revealing():
		UiKit.ui_sfx("advance")
		_finish_reveal()
		accept_event()
		return
	if _lex != null and _lex.visible:
		hide_intro()
		accept_event()
		return
	if awaiting_choice():
		return
	if page_turnable(_view):
		_page_turn()
		accept_event()


func _on_text_gui_input(e: InputEvent) -> void:
	if not _is_tap(e):
		return
	if revealing():
		UiKit.ui_sfx("advance")
		_finish_reveal()
		accept_event()
		return
	_clicked_meta = false
	_advance_unless_meta.call_deferred()
	accept_event()


func _advance_unless_meta() -> void:
	if _clicked_meta or paused or not visible:
		_clicked_meta = false
		return
	if _lex != null and _lex.visible:
		return
	if awaiting_choice():
		return
	if page_turnable(_view):
		_page_turn()


func _unhandled_input(e: InputEvent) -> void:
	if not visible or paused or suppressed:
		return
	var space: bool = e.is_action_pressed("interact") or (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_SPACE)
	if space:
		if _lex != null and _lex.visible:
			hide_intro()
			get_viewport().set_input_as_handled()
			return
		if revealing():
			UiKit.ui_sfx("advance")
			_finish_reveal()
			get_viewport().set_input_as_handled()
			return
		if awaiting_choice():
			if _sheet != null and _sheet.selected >= 0:
				_sheet.confirm_selection()
			get_viewport().set_input_as_handled()
			return
		if page_turnable(_view):
			_page_turn()
			get_viewport().set_input_as_handled()
		return
	if not _is_tap(e):
		return
	var pos := Vector2.ZERO
	if e is InputEventMouseButton:
		pos = e.position
	elif e is InputEventScreenTouch:
		pos = e.position
	if _lex != null and _lex.visible:
		hide_intro()
		get_viewport().set_input_as_handled()
		return
	if awaiting_choice():
		return
	if _is_side(pos):
		if revealing():
			UiKit.ui_sfx("advance")
			_finish_reveal()
		elif page_turnable(_view):
			_page_turn()
		get_viewport().set_input_as_handled()


func _is_tap(e: InputEvent) -> bool:
	return (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventScreenTouch and e.pressed)


func _is_side(pos: Vector2) -> bool:
	var view := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	if pos.y < view.y * 0.12:
		return false
	return pos.x <= view.x * _side or pos.x >= view.x * (1.0 - _side)


func page_turnable(v: Dictionary) -> bool:
	var ch: Array = v.get("choices", [])
	if ch.size() != 1 or not ch[0].enabled or str(ch[0].get("kind", "")) != "":
		return false
	var t := str(ch[0].get("text", "")).strip_edges()
	if t in ["继续", "结束"]:
		return true
	return auto_eligible(v)


func _hides_continue(v: Dictionary) -> bool:
	return pack != null and pack.is_adv() and page_turnable(v)


func _is_continue_choice(c: Dictionary) -> bool:
	return str(c.get("kind", "")) == "" and str(c.get("text", "")).strip_edges() in ["继续", "结束"]


func _page_turn() -> void:
	if runner == null or not runner.active or not page_turnable(_view):
		return
	UiKit.ui_sfx("advance")
	_choose(0)


func _on_meta(meta: Variant) -> void:
	_clicked_meta = true
	show_intro(str(meta))


func show_intro(meta: String) -> void:
	if runner == null or runner.state == null:
		return
	var info := AdvReading.intro(runner.state, meta)
	_lex_title.text = str(info.get("title", ""))
	_lex_body.text = str(info.get("body", ""))
	_lex.visible = true
	_place_lex()


func hide_intro() -> void:
	if _lex != null:
		_lex.visible = false


func _make_gap() -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, 22)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.visible = false
	return g


func _make_lex() -> void:
	_lex = PanelContainer.new()
	_lex.visible = false
	_lex.z_index = 30
	_lex.mouse_filter = Control.MOUSE_FILTER_STOP
	_lex.add_theme_stylebox_override("panel", UiKit.style(Color(0.12, 0.08, 0.16, 0.96), 12, Color("#8fd3c7"), 14))
	_lex.custom_minimum_size = Vector2(280, 0)
	_lex.set_as_top_level(true)
	add_child(_lex)
	var v := UiKit.vbox(6)
	_lex.add_child(v)
	var top := UiKit.hbox()
	_lex_title = UiKit.label("", 20, UiKit.ACCENT_2)
	_lex_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_lex_title)
	top.add_child(UiKit.button("关闭", hide_intro, 72))
	v.add_child(top)
	_lex_body = UiKit.label("", 16, UiKit.TEXT, true)
	_lex_body.custom_minimum_size.x = 320
	v.add_child(_lex_body)
	_lex.gui_input.connect(func(e):
		if _is_tap(e):
			hide_intro()
			_lex.accept_event())


func _place_lex() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport_rect().size
	var want := _lex.get_combined_minimum_size()
	var w := clampf(want.x, 280.0, minf(420.0, view.x - 32.0))
	var h := clampf(want.y, 80.0, minf(240.0, view.y * 0.4))
	_lex.size = Vector2(w, h)
	var box := get_global_rect()
	var x := clampf(box.position.x + 24.0, 16.0, view.x - w - 16.0)
	var y := clampf(box.position.y - h - 12.0, 48.0, view.y - h - 16.0)
	_lex.global_position = Vector2(x, y)


## Shows leftover result lines after the runner ended (returning to map).
func show_summary_then_hide() -> void:
	if _pending_lines.is_empty():
		visible = false
		return
	var v := {"type": "dialogue", "speaker": "", "speaker_name": "", "text": "", "tags": [], "choices": []}
	_render(v)
	if _sheet != null:
		_sheet.hide_sheet()
	var b := UiKit.button("继续", func(): visible = false)
	_choices.add_child(b)
	UiKit.focus_later(b)
