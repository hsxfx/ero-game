class_name SavePanel
extends PanelContainer
## Save / load screen: six manual slots plus the two autosaves, each showing chapter, hero,
## play time and when it was saved. Overwriting and deleting ask for a second tap.

signal loaded
signal closed

enum Mode { SAVE, LOAD }

var mode := Mode.LOAD
var _title: Label
var _rows: VBoxContainer
var _confirm := ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 160
	offset_top = 60
	offset_right = -160
	offset_bottom = -40
	var v := UiKit.vbox(10)
	add_child(v)
	var top := UiKit.hbox()
	_title = UiKit.label("", 24, UiKit.ACCENT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(UiKit.button("关闭", close, 90))
	v.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.drag_scroll(scroll)
	v.add_child(scroll)
	_rows = UiKit.vbox(8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)


func open(p_mode: Mode) -> void:
	mode = p_mode
	_confirm = ""
	visible = true
	_render()


func close() -> void:
	visible = false
	closed.emit()


## Slots this mode lists: saving only into manual slots, loading from any.
func slots() -> Array:
	return SaveManager.MANUAL_SLOTS if mode == Mode.SAVE else SaveManager.PLAYER_SLOTS


static func describe(h: Dictionary) -> String:
	var mins := int(h.get("playtime_s", 0)) / 60
	return "%s · %s %d 级 · 游戏时长 %d:%02d · %s" % [str(h.get("chapter", "")), str(h.get("pc_name", "")), int(h.get("pc_level", 1)),
		mins / 60, mins % 60, UiKit.local_time(int(h.get("saved_at", 0)))]


func _render() -> void:
	_title.text = "保存游戏" if mode == Mode.SAVE else "读取存档"
	UiKit.clear(_rows)
	var first: Button = null
	for slot: String in slots():
		var env := SaveManager.read_envelope(slot)
		var exists := FileAccess.file_exists(SaveManager.slot_path(slot))
		if mode == Mode.LOAD and not exists and slot in SaveManager.AUTO_SLOTS:
			continue
		var row := UiKit.hbox(10)
		var info := UiKit.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UiKit.label(Zh.slot(slot), 18, UiKit.ACCENT_2))
		var pid: String = str(env.header.get("pack_id", "")) if env.ok else ""
		var missing_pack: bool = env.ok and pid != Game.pack.id and PackLoader.find_pack(pid, Game.pack_path) == ""
		var desc := "空" if not exists else ("存档已损坏" if not env.ok else describe(env.header))
		if missing_pack:
			desc += "（内容包未安装）"
		info.add_child(UiKit.label(desc, 14, UiKit.TEXT if env.ok else UiKit.MUTED, true))
		row.add_child(info)
		var b: Button
		if mode == Mode.SAVE:
			var asking: bool = _confirm == "save:" + slot
			b = UiKit.button("确认覆盖" if asking else ("覆盖" if exists else "保存"), func(): _save(slot, exists), 110)
		else:
			b = UiKit.button("读取", func(): _load(slot), 110)
			b.disabled = not env.ok or missing_pack
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		if first == null and not b.disabled:
			first = b
		if exists and slot in SaveManager.MANUAL_SLOTS:
			var asking_del: bool = _confirm == "delete:" + slot
			var d := UiKit.button("确认删除" if asking_del else "删除", func(): _delete(slot), 100)
			d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(d)
		_rows.add_child(row)
	if _rows.get_child_count() == 0:
		_rows.add_child(UiKit.label("还没有存档。", 15, UiKit.MUTED))
	if first != null:
		UiKit.focus_later(first)


func _save(slot: String, exists: bool) -> void:
	if exists and _confirm != "save:" + slot:
		_confirm = "save:" + slot
		_render()
		return
	_confirm = ""
	if Game.save_game(slot).ok:
		close()
	else:
		_render()


func _load(slot: String) -> void:
	if Game.load_game(slot).ok:
		visible = false
		loaded.emit()


func _delete(slot: String) -> void:
	if _confirm != "delete:" + slot:
		_confirm = "delete:" + slot
		_render()
		return
	_confirm = ""
	SaveManager.delete(slot)
	_render()
