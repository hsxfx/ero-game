class_name WikiPanel
extends PanelContainer
## In-game rules reference with CC-BY-4.0 attribution. "Used so far" filters to the rule
## entries the session has actually exercised (checks rolled, combat rules triggered...).

var wiki: RulesWiki
var state: GameState
var _search: LineEdit
var _only_used: CheckButton
var _list: ItemList
var _body: RichTextLabel
var _ids: Array = []
var _split: BoxContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 60
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	var t := UiKit.label("规则百科", 24, UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	_only_used = CheckButton.new()
	_only_used.text = "仅看已用到的"
	_only_used.custom_minimum_size.y = UiKit.tap_h(0)
	_only_used.toggled.connect(func(_on): _refresh())
	top.add_child(_only_used)
	top.add_child(UiKit.button("关闭", func(): visible = false, 90))
	v.add_child(top)
	_search = LineEdit.new()
	_search.placeholder_text = "搜索规则……"
	_search.custom_minimum_size.y = UiKit.tap_h(0)
	_search.text_changed.connect(func(_t): _refresh())
	v.add_child(_search)
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 12)
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_split)
	_list = ItemList.new()
	_list.item_selected.connect(_show)
	UiKit.drag_scroll(_list)
	_split.add_child(_list)
	_body = UiKit.rich(300)
	_body.scroll_following = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_body)
	set_compact(false)


## Narrow (portrait) screens stack the entry list above the text instead of beside it.
func set_compact(on: bool) -> void:
	_split.vertical = on
	_list.custom_minimum_size = Vector2(0, 260) if on else Vector2(320, 0)
	_body.custom_minimum_size.y = 200 if on else 300


func bind(p_wiki: RulesWiki, p_state: GameState) -> void:
	wiki = p_wiki
	state = p_state


func open(entry_id: String = "") -> void:
	visible = true
	_refresh()
	if entry_id != "":
		var i := _ids.find(entry_id)
		if i >= 0:
			_list.select(i)
			_show(i)


func _refresh() -> void:
	_list.clear()
	_ids.clear()
	var used: Dictionary = state.used_rules if state != null and _only_used.button_pressed else {}
	if _only_used.button_pressed and used.is_empty():
		used = {"__none__": true}
	for e in wiki.search(_search.text, used):
		var mark := "● " if state != null and state.used_rules.has(e.id) else "   "
		_list.add_item("%s%s  · %s" % [mark, e.title, e.get("category", "")])
		_ids.append(e.id)
	if not _ids.is_empty():
		_list.select(0)
		_show(0)
	else:
		_body.text = "[i]没有条目。[/i]\n\n" + _attribution()


func _show(i: int) -> void:
	var e := wiki.entry(_ids[i])
	_body.text = "[b][font_size=22]%s[/font_size][/b]\n[color=#b9a7c4]%s[/color]\n\n%s\n\n%s" % [
		e.title, wiki.source_line(e), e.body, _attribution()]


func _attribution() -> String:
	return "[font_size=13][color=#8a7898]%s[/color][/font_size]" % wiki.attribution
