class_name IntermissionPanel
extends PanelContainer
## Separate 幕间 screen: CG / scene_bg, seven slots, nested mini-scenes, 回到正剧.
## Not the ADV dialogue box. Overlay slots reuse bag / sheet / shop / party.

signal leave_requested
signal open_gear
signal open_party
signal open_sheet
signal open_shop(shop_id: String)

const SHADE := Color(0.07, 0.04, 0.1, 0.42)

var state: GameState
var dice: Dice
var slot := "rest"
var _bg: TextureRect
var _title: Label
var _flavor: Label
var _slots: HFlowContainer
var _body: VBoxContainer
var _msg: Label
var _play_box: Control
var _mini: DialoguePanel
var _nested: SceneRunner
var _slot_btns := {}


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiKit.style(Color(0, 0, 0, 0), 0, Color.TRANSPARENT, 0))
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = SHADE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 80)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var v := UiKit.vbox(10)
	margin.add_child(v)
	var top := UiKit.hbox(12)
	_title = UiKit.label("幕间", 28, UiKit.ACCENT, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(UiKit.button("回到正剧", _leave, 140))
	v.add_child(top)
	_slots = HFlowContainer.new()
	_slots.add_theme_constant_override("h_separation", 8)
	_slots.add_theme_constant_override("v_separation", 8)
	v.add_child(_slots)
	_flavor = UiKit.label("", 15, UiKit.MUTED, true)
	v.add_child(_flavor)
	_play_box = Control.new()
	_play_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_play_box.visible = false
	v.add_child(_play_box)
	_mini = DialoguePanel.new()
	_mini.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mini.offset_top = 0
	_mini.offset_bottom = 0
	_mini.offset_left = 0
	_mini.offset_right = 0
	_play_box.add_child(_mini)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	UiKit.drag_scroll(scroll)
	scroll.set_meta("im_scroll", true)
	_body = UiKit.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)
	_msg = UiKit.label("", 15, UiKit.ACCENT_2, true)
	v.add_child(_msg)


func open(p_state: GameState, p_dice: Dice) -> void:
	state = p_state
	dice = p_dice
	slot = "rest"
	_msg.text = ""
	_stop_play()
	if _nested != null and _nested.ended.is_connected(_on_nested_ended):
		_nested.ended.disconnect(_on_nested_ended)
	_nested = SceneRunner.new(state, dice)
	_mini.bind(_nested, state.pack)
	_nested.ended.connect(_on_nested_ended)
	_apply_background()
	visible = true
	UiKit.ui_sfx("intermission")
	_rebuild_slots()
	refresh()


func close() -> void:
	_stop_play()
	visible = false


func _leave() -> void:
	_stop_play()
	leave_requested.emit()


func _apply_background() -> void:
	var sid := Intermission.background_id(state)
	_bg.texture = state.pack.art.texture(sid) if sid != "" else null


func _rebuild_slots() -> void:
	UiKit.clear(_slots)
	_slot_btns.clear()
	for id in Intermission.SLOTS:
		var b := UiKit.button(Intermission.slot_label(id), _select.bind(id), 100)
		b.toggle_mode = true
		_slot_btns[id] = b
		_slots.add_child(b)


func _select(id: String) -> void:
	_stop_play()
	slot = id
	_msg.text = ""
	refresh()


func refresh() -> void:
	if state == null:
		return
	_title.text = "幕间　·　%s" % Intermission.home_label(state)
	_flavor.text = _flavor_text()
	for id in _slot_btns:
		var b: Button = _slot_btns[id]
		b.button_pressed = id == slot
		b.disabled = not _slot_enabled(id)
	if _play_box.visible:
		_body.get_parent().visible = false
		return
	_body.get_parent().visible = true
	UiKit.clear(_body)
	match slot:
		"rest":
			_fill_rest()
		"prep":
			_fill_prep()
		"train":
			_fill_train()
		"shop":
			_fill_shop()
		"talk":
			_fill_talk()
		"affair":
			_fill_affair()
		"skit":
			_fill_skit()


func _flavor_text() -> String:
	match Intermission.home_id(state):
		"carriage":
			return "马车停着。正剧还在下一程；这里的事，不做也不会挡住路。"
		"shadow":
			return "薇拉把影罩拢好。正剧的旗标不靠这里点亮。"
		"camp":
			return "火堆旁可以歇、整备、说话。跳过幕间，故事照样往下走。"
	return "房间里只剩你们几个。正剧停在门外；从这里回去，还是同一句下一句。"


func _slot_enabled(id: String) -> bool:
	match id:
		"shop":
			return Intermission.shop_id(state) != "" and state.pack.shop(Intermission.shop_id(state)).size() > 0
		"talk":
			return not Intermission.talks(state).is_empty() or _party_women().size() > 0
		"affair":
			return not Intermission.erotic(state).is_empty()
		"skit":
			return not Intermission.skits(state).is_empty()
	return true


func _party_women() -> Array:
	var out: Array = []
	for c in state.companions():
		if Intermission.is_female(state.pack, c.id):
			out.append(c)
	return out


func _fill_rest() -> void:
	_body.add_child(UiKit.label("据点", 20, UiKit.ACCENT_2))
	_body.add_child(UiKit.label("在这里歇一夜或打个盹。体力与生命会回来。已经歇过，按钮会关上。", 15, UiKit.TEXT, true))
	var pc := state.pc()
	_body.add_child(UiKit.label("生命值 %d/%d　体力 %d/%d" % [pc.hp, pc.max_hp, pc.stamina, pc.stamina_max], 16, UiKit.MUTED, true))
	var long_b := UiKit.button("长休", _do_rest.bind("long"), 160)
	long_b.disabled = Intermission.rested(state)
	_body.add_child(long_b)
	var short_b := UiKit.button("短休", _do_rest.bind("short"), 160)
	short_b.disabled = Intermission.rested(state)
	_body.add_child(short_b)
	if Intermission.rested(state):
		_body.add_child(UiKit.label("这趟幕间已经歇过了。", 14, UiKit.MUTED, true))


func _do_rest(kind: String) -> void:
	if Intermission.rested(state):
		return
	var lines := Effects.apply_all(state, [{"kind": "rest", "type": kind}], dice)
	Intermission.mark_rested(state)
	_msg.text = "；".join(lines) if not lines.is_empty() else ("进行了长休。" if kind == "long" else "进行了短休。")
	refresh()


func _fill_prep() -> void:
	_body.add_child(UiKit.label("战备", 20, UiKit.ACCENT_2))
	_body.add_child(UiKit.label("下一场打谁、谁上阵、药和装备都在这里看。战斗规则仍走正剧里的遭遇。", 15, UiKit.TEXT, true))
	for c in state.party():
		var mode := Zh.mode(str(state.companion_modes.get(c.id, "follow"))) if c.id != state.pc_id() else "你"
		_body.add_child(UiKit.label("%s　生命值 %d/%d　%s" % [c.name, c.hp, c.max_hp, mode], 16, UiKit.TEXT, true))
	_body.add_child(UiKit.button("打开装备", func(): open_gear.emit(), 160))
	_body.add_child(UiKit.button("打开队伍", func(): open_party.emit(), 160))


func _fill_train() -> void:
	_body.add_child(UiKit.label("养成", 20, UiKit.ACCENT_2))
	var pc := state.pc()
	_body.add_child(UiKit.label("魅惑 %d　体力 %d/%d　生命值 %d/%d　金币 %d" % [pc.charm, pc.stamina, pc.stamina_max, pc.hp, pc.max_hp, state.gold], 16, UiKit.TEXT, true))
	_body.add_child(UiKit.label("用掉背包里的药、看属性、叠上下一程的补正。不点这些，正剧照样开。", 15, UiKit.MUTED, true))
	_body.add_child(UiKit.button("打开属性", func(): open_sheet.emit(), 160))
	_body.add_child(UiKit.button("打开背包", func(): open_gear.emit(), 160))


func _fill_shop() -> void:
	_body.add_child(UiKit.label("商店", 20, UiKit.ACCENT_2))
	var sid := Intermission.shop_id(state)
	if sid == "" or state.pack.shop(sid).is_empty():
		_body.add_child(UiKit.label("这一程没有摊贩。", 15, UiKit.MUTED, true))
		return
	var shop := state.pack.shop(sid)
	_body.add_child(UiKit.label(str(shop.get("name", "商店")), 16, UiKit.TEXT, true))
	_body.add_child(UiKit.button("交易", func(): open_shop.emit(sid), 160))


func _fill_talk() -> void:
	_body.add_child(UiKit.label("密谈", 20, UiKit.ACCENT_2))
	_body.add_child(UiKit.label("只和在场的女人说话。侍奉从这里开口；她可以拒绝，也可以只做不涉性的另一件事。", 15, UiKit.TEXT, true))
	var talks := Intermission.talks(state)
	if talks.is_empty() and _party_women().is_empty():
		_body.add_child(UiKit.label("今晚没有人可谈。", 15, UiKit.MUTED, true))
		return
	for row in talks:
		var cid := str(row.get("companion", row.get("partner", "")))
		var name := str(state.pack.character(cid).get("name", cid))
		_body.add_child(_entry_card(name, str(row.get("label", "说几句")), _play.bind(row)))
		for svc in Intermission.service_for(state, cid):
			_body.add_child(_entry_card(name, "请她侍奉　·　%s" % Intermission.kind_labels(svc.get("kinds", [])), _play.bind(svc)))
	for c in _party_women():
		var listed := false
		for row in talks:
			if str(row.get("companion", row.get("partner", ""))) == c.id:
				listed = true
				break
		if listed:
			continue
		for svc in Intermission.service_for(state, c.id):
			_body.add_child(_entry_card(c.name, "请她侍奉　·　%s" % Intermission.kind_labels(svc.get("kinds", [])), _play.bind(svc)))


func _fill_affair() -> void:
	_body.add_child(UiKit.label("情事", 20, UiKit.ACCENT_2))
	_body.add_child(UiKit.label("正剧里没有这些。做过的组合这一章不会再出现。跳过不会少剧情。", 15, UiKit.TEXT, true))
	var rows := Intermission.erotic(state)
	if rows.is_empty():
		_body.add_child(UiKit.label("今晚没有新的情事。", 15, UiKit.MUTED, true))
		return
	for row in rows:
		var cid := str(row.get("partner", row.get("companion", "")))
		var name := str(state.pack.character(cid).get("name", cid))
		var kinds := Intermission.kind_labels(row.get("kinds", []))
		var setting := str(row.get("setting_label", row.get("setting", "")))
		var sub := kinds if setting == "" else "%s　·　%s" % [kinds, setting]
		_body.add_child(_entry_card(name, sub, _play.bind(row)))


func _fill_skit() -> void:
	_body.add_child(UiKit.label("小剧场", 20, UiKit.ACCENT_2))
	_body.add_child(UiKit.label("短的闲笔。不改主线旗标。", 15, UiKit.TEXT, true))
	var rows := Intermission.skits(state)
	if rows.is_empty():
		_body.add_child(UiKit.label("今晚没有小剧场。", 15, UiKit.MUTED, true))
		return
	for row in rows:
		_body.add_child(_entry_card(str(row.get("title", "一出短戏")), str(row.get("label", "")), _play.bind(row)))


func _entry_card(title: String, sub: String, cb: Callable) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 10, Color("#4a3560"), 12))
	var row := UiKit.hbox(12)
	card.add_child(row)
	var info := UiKit.vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(UiKit.label(title, 18, UiKit.TEXT, true))
	if sub != "":
		info.add_child(UiKit.label(sub, 14, UiKit.MUTED, true))
	row.add_child(UiKit.button("进入", cb, 100))
	return card


func _play(row: Dictionary) -> void:
	var nid := str(row.get("node", ""))
	if nid == "" or state.pack.node(nid).is_empty():
		_msg.text = "这一段还没写完。"
		return
	Intermission.mark_used(state, str(row.get("id", "")))
	Intermission.mark_playing(state, nid)
	_body.get_parent().visible = false
	_play_box.visible = true
	_mini.suppressed = false
	_nested.start(nid)


func _on_nested_ended(_reason: String) -> void:
	_stop_play()
	refresh()


func _stop_play() -> void:
	_play_box.visible = false
	if _mini != null:
		_mini.visible = false
	if _nested != null:
		_nested.active = false
	if state == null:
		return
	state.flags.erase(Intermission.FLAG_PLAY)
	var host := Intermission.host_of(state)
	if host != "":
		state.node_id = host
