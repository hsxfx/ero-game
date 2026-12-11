class_name DialoguePanel
extends PanelContainer
## Renders SceneRunner.view(): portrait, speaker, text, roll/moral results and choices.
## Intimate nodes get a distinct accent and their play-style tags; numbers are always shown.

signal wiki_requested(entry_id: String)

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


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 300)
	offset_top = -330
	offset_left = 16
	offset_right = -16
	offset_bottom = -16
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var h := UiKit.hbox(16)
	add_child(h)
	_portrait_box = UiKit.vbox()
	h.add_child(_portrait_box)
	var v := UiKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_plate = MarginContainer.new()
	var top := UiKit.hbox()
	_plate.add_child(top)
	_speaker = UiKit.label("", 20, UiKit.ACCENT_2)
	top.add_child(_speaker)
	_tags = UiKit.label("", 14, UiKit.ACCENT)
	_tags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_tags)
	v.add_child(_plate)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var inner := UiKit.vbox(6)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	_results = UiKit.rich()
	inner.add_child(_results)
	_text = UiKit.rich()
	inner.add_child(_text)
	_choices = UiKit.vbox(4)
	v.add_child(_choices)


func bind(p_runner: SceneRunner, p_pack: ContentPack) -> void:
	runner = p_runner
	pack = p_pack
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
	if l.ends_with("→ 成功") or l.begins_with("大成功"):
		return "[color=#9be39b]%s[/color]" % l
	if l.ends_with("→ 失败") or l.begins_with("大失败"):
		return "[color=#f09090]%s[/color]" % l
	if l.contains("→") or l.contains("声望") or l.contains("获得") or l.contains("好感") or l.contains(Zh.axis("good_evil")) or l.contains(Zh.axis("law_chaos")):
		return "[color=#e8c8ff]%s[/color]" % l
	return "[color=#b9a7c4]%s[/color]" % l


func _render(v: Dictionary) -> void:
	UiKit.clear(_portrait_box)
	var speaker := str(v.get("speaker", ""))
	if speaker != "":
		_portrait_box.add_child(UiKit.portrait(pack, speaker, Vector2(150, 150), str(v.get("portrait", ""))))
	_speaker.text = str(v.get("speaker_name", ""))
	var intimate: bool = v.type == "intimate"
	var shown := Zh.tags(v.tags)
	_tags.text = ("  ♥ " + " · ".join(shown)) if intimate and not shown.is_empty() else ""
	var sb := UiKit.dialogue_style(pack, intimate)
	add_theme_stylebox_override("panel", sb)
	# With the framed kit, lift the speaker row onto the frame's name plate.
	var lift := int(sb.content_margin_top * 0.85) if sb is StyleBoxTexture and _speaker.text != "" else 0
	_plate.add_theme_constant_override("margin_top", -lift)
	_plate.add_theme_constant_override("margin_bottom", maxi(lift - 24, 0))
	_plate.add_theme_constant_override("margin_left", 14 if lift > 0 else 0)
	_plate.visible = _speaker.text != "" or _tags.text != ""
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
	UiKit.clear(_choices)
	for c in v.choices:
		var idx: int = c.index
		var label: String = str(c.text)
		if not c.enabled:
			label += "  — " + str(c.reason)
		var b := UiKit.button(label, func(): _choose(v.choices.find(c)))
		var kind := str(c.get("kind", ""))
		var ic: Texture2D = UiKit.icon_texture(pack, "moral_die" if kind == "moral" else "d20") if kind != "" else null
		if ic != null:
			b.icon = ic
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 26)
		b.disabled = not c.enabled
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = false
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_choices.add_child(b)
	if _choices.get_child_count() > 0:
		UiKit.focus_later(_choices.get_child(0) as Button)


func _choose(view_index: int) -> void:
	runner.choose(view_index)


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
