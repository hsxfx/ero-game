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


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 60
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	var t := UiKit.label("Rules Reference", 24, UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	_only_used = CheckButton.new()
	_only_used.text = "Used so far"
	_only_used.toggled.connect(func(_on): _refresh())
	top.add_child(_only_used)
	top.add_child(UiKit.button("Close", func(): visible = false, 90))
	v.add_child(top)
	_search = LineEdit.new()
	_search.placeholder_text = "Search rules…"
	_search.text_changed.connect(func(_t): _refresh())
	v.add_child(_search)
	var h := UiKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	_list = ItemList.new()
	_list.custom_minimum_size.x = 320
	_list.item_selected.connect(_show)
	h.add_child(_list)
	_body = UiKit.rich(300)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(_body)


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
		_body.text = "[i]No entries.[/i]\n\n" + _attribution()


func _show(i: int) -> void:
	var e := wiki.entry(_ids[i])
	_body.text = "[b][font_size=22]%s[/font_size][/b]\n[color=#b9a7c4]%s[/color]\n\n%s\n\n%s" % [
		e.title, wiki.source_line(e), e.body, _attribution()]


func _attribution() -> String:
	return "[font_size=13][color=#8a7898]%s[/color][/font_size]" % wiki.attribution
