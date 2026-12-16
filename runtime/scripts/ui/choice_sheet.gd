class_name ChoiceSheet
extends PanelContainer
## Branching ADV / 幕间 choices sit in this overlay, not the cramped dialogue box.
## Full wrapping option text, a short outcome blurb, tap to select, 确定 to commit, 取消 to rechoose.

signal confirmed(index: int)
signal cancelled

var selected := -1
var _choices: Array = []
var _scroll: ScrollContainer
var _list: VBoxContainer
var _confirm: Button
var _back: Button
var _cards: Array = []
var _font_px := 18


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	add_theme_stylebox_override("panel", UiKit.style(Color(0.11, 0.07, 0.16, 0.94), 12, Color("#5a4278"), 10))
	var outer := UiKit.vbox(8)
	add_child(outer)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.drag_scroll(_scroll)
	outer.add_child(_scroll)
	_list = UiKit.vbox(6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	var foot := UiKit.hbox(10)
	foot.alignment = BoxContainer.ALIGNMENT_END
	_back = UiKit.button("取消", cancel_selection, 120)
	_confirm = UiKit.button("确定", confirm_selection, 120)
	foot.add_child(_back)
	foot.add_child(_confirm)
	outer.add_child(foot)


func present(choices: Array, font_px: int) -> void:
	_choices = choices
	_font_px = font_px
	selected = -1
	_rebuild()
	visible = true
	if _back != null:
		UiKit.focus_later(_back)


func hide_sheet() -> void:
	visible = false
	selected = -1
	_choices = []
	UiKit.clear(_list)
	_cards.clear()


func select_option(i: int) -> void:
	if i < 0 or i >= _choices.size():
		return
	if not bool(_choices[i].get("enabled", true)):
		return
	selected = i
	_paint()


func cancel_selection() -> void:
	selected = -1
	_paint()
	cancelled.emit()


func confirm_selection() -> void:
	if selected < 0 or selected >= _choices.size():
		return
	if not bool(_choices[selected].get("enabled", true)):
		return
	confirmed.emit(selected)


func preferred_height(max_h: float) -> float:
	var foot := float(UiKit.tap_h()) + 28.0
	var content := 0.0
	if _list != null:
		content = _list.get_combined_minimum_size().y
	if content < 8.0:
		content = float(_choices.size()) * 80.0
	return clampf(content + foot + 16.0, 110.0, maxf(max_h, 110.0))


## Give the sheet a width first so labels wrap, then shrink to content inside `max_h`.
func layout_in(box: Rect2, top_limit: float) -> void:
	if not visible:
		return
	var width := maxf(box.size.x, 200.0)
	var max_h := maxf(box.position.y - top_limit - 8.0, 110.0)
	size = Vector2(width, max_h)
	position = Vector2.ZERO
	global_position = Vector2(box.position.x, box.position.y - max_h - 6.0)
	var want := preferred_height(max_h)
	size = Vector2(width, want)
	global_position = Vector2(box.position.x, box.position.y - want - 6.0)
	if global_position.y < top_limit:
		global_position.y = top_limit
		size.y = maxf(box.position.y - top_limit - 6.0, 96.0)


func has_options() -> bool:
	return not _choices.is_empty()


func wraps_fully() -> bool:
	for c in _cards:
		if c == null or not is_instance_valid(c):
			continue
		for n in c.find_children("*", "Label", true, false):
			var l := n as Label
			if l == null:
				continue
			if l.clip_text or l.autowrap_mode == TextServer.AUTOWRAP_OFF:
				return false
			if l.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS:
				return false
	return _cards.size() == _choices.size() and not _cards.is_empty()


func _rebuild() -> void:
	UiKit.clear(_list)
	_cards.clear()
	for i in _choices.size():
		var card := _make_card(_choices[i], i)
		_list.add_child(card)
		_cards.append(card)
	_paint()


func _make_card(c: Dictionary, i: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(func(e: InputEvent):
		var tap: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
			or (e is InputEventScreenTouch and e.pressed)
		if tap:
			select_option(i)
			accept_event())
	var v := UiKit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(v)
	var title := UiKit.wrap_label(str(c.get("text", "")), _font_px, UiKit.TEXT)
	v.add_child(title)
	var blurb := str(c.get("blurb", "")).strip_edges()
	if blurb != "":
		v.add_child(UiKit.wrap_label(blurb, maxi(_font_px - 3, 13), UiKit.MUTED))
	if not bool(c.get("enabled", true)):
		var reason := str(c.get("reason", "")).strip_edges()
		if reason != "":
			v.add_child(UiKit.wrap_label(reason, maxi(_font_px - 4, 12), UiKit.GREY))
		p.modulate = Color(1, 1, 1, 0.55)
	p.set_meta("choice_index", i)
	return p


func _paint() -> void:
	for i in _cards.size():
		var p: PanelContainer = _cards[i]
		if p == null or not is_instance_valid(p):
			continue
		var on := i == selected
		var border := UiKit.ACCENT if on else Color("#5a4278")
		var bg := Color("#4a3366") if on else Color("#2a1c38")
		p.add_theme_stylebox_override("panel", UiKit.style(bg, 10, border, 10))
	if _confirm != null:
		_confirm.disabled = selected < 0
