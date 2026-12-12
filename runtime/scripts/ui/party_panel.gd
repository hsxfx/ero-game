class_name PartyPanel
extends PanelContainer
## 队伍: every party member with portrait, health, affinity tier, mood and current bonds.
## Companions can switch combat mode here; ordinary companions can be asked to leave.
## The starting retainer (devotion_floor) cannot be dismissed.
## 交谈 plays a follow-up from the companion's current mood and authored bond lines
## (framework only: no new plot chapters).

signal closed

const COMPACT_W := 900.0

var state: GameState
var compact := false
var _title: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _msg: Label
## Companion id waiting for a leave confirmation.
var pending_leave := ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 72
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	_title = UiKit.label("队伍", 24, UiKit.ACCENT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(UiKit.button("关闭", close, 90))
	v.add_child(top)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	UiKit.drag_scroll(_scroll)
	_body = UiKit.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_msg = UiKit.label("", 15, UiKit.ACCENT_2, true)
	v.add_child(_msg)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()


func _fit_viewport() -> void:
	set_compact(get_viewport().get_visible_rect().size.x < COMPACT_W)


func set_compact(on: bool) -> void:
	compact = on
	offset_left = 8 if on else 60
	offset_right = -8 if on else -60
	offset_bottom = -8 if on else -40
	if visible:
		refresh()


func open(p_state: GameState) -> void:
	state = p_state
	pending_leave = ""
	_msg.text = ""
	visible = true
	if is_inside_tree():
		_fit_viewport()
	refresh()


func close() -> void:
	visible = false
	pending_leave = ""
	closed.emit()


func refresh() -> void:
	if state == null:
		return
	UiKit.clear(_body)
	var bonds := {}
	for b in Journal.bonds(state):
		bonds[b.id] = b
	_body.add_child(_pc_card())
	var comps := state.companions()
	if comps.is_empty():
		_body.add_child(UiKit.label("现在只有你一个人。", 16, UiKit.MUTED, true))
	for c in comps:
		_body.add_child(_companion_card(c, bonds.get(c.id, {})))


func _pc_card() -> Control:
	var pc := state.pc()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 10, UiKit.ACCENT, 10))
	var row := UiKit.hbox(12)
	panel.add_child(row)
	var side := 56 if compact else 72
	row.add_child(UiKit.portrait(state.pack, pc.id, Vector2(side, side)))
	var info := UiKit.vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(UiKit.label(pc.name, 20, UiKit.TEXT))
	info.add_child(UiKit.label("你　生命值 %d/%d　%s" % [pc.hp, pc.max_hp, state.alignment_name()], 15, UiKit.MUTED, true))
	return panel


func _companion_card(c: Creature, bond: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 10, Color("#4a3560"), 10))
	var v := UiKit.vbox(6)
	panel.add_child(v)
	var row := UiKit.hbox(12)
	v.add_child(row)
	var side := 56 if compact else 72
	row.add_child(UiKit.portrait(state.pack, c.id, Vector2(side, side)))
	var info := UiKit.vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(UiKit.label(c.name, 20, UiKit.TEXT))
	var aff := int(state.relationships.get(c.id, 0))
	var tags := "生命值 %d/%d　好感 %s · %s" % [c.hp, c.max_hp, Srd.fmt_mod(aff), Journal.tier_of(state, c.id)]
	var mood := Journal.mood(state, c.id)
	if mood != "":
		tags += "　" + mood
	if state.is_devoted(c.id):
		tags += "　开局随从"
	info.add_child(UiKit.label(tags, 15, UiKit.ACCENT_2, true))
	if bond.get("lines", []).is_empty():
		info.add_child(UiKit.label("还没有记下的羁绊。", 14, UiKit.MUTED, true))
	for line in bond.get("lines", []):
		var head: String = line.kind_name if line.title == "" else "%s · %s" % [line.kind_name, line.title]
		info.add_child(UiKit.label("%s：%s" % [head, line.line], 14, UiKit.TEXT, true))
	var modes := UiKit.hbox(6)
	v.add_child(modes)
	modes.add_child(UiKit.label("行动", 14, UiKit.MUTED))
	var cur := str(state.companion_modes.get(c.id, "follow"))
	for m in Combat.MODES:
		var b := UiKit.button(Zh.mode(m), _set_mode.bind(c.id, m), 72)
		b.toggle_mode = true
		b.button_pressed = cur == m
		modes.add_child(b)
	var actions := UiKit.hbox(8)
	v.add_child(actions)
	actions.add_child(UiKit.button("交谈", _talk.bind(c.id), 88))
	if state.is_devoted(c.id):
		v.add_child(UiKit.label("%s不会离开你。无论你怎么选，她都跟着。" % c.name, 14, UiKit.MUTED, true))
	elif pending_leave == c.id:
		v.add_child(UiKit.label("确定让%s离开队伍？" % c.name, 15, UiKit.ACCENT_2, true))
		actions.add_child(UiKit.button("确认离开", _confirm_leave.bind(c.id), 110))
		actions.add_child(UiKit.button("取消", _cancel_leave, 80))
	else:
		actions.add_child(UiKit.button("请离", _ask_leave.bind(c.id), 88))
	return panel


func _set_mode(cid: String, mode: String) -> void:
	state.set_mode(cid, mode)
	refresh()


func _ask_leave(cid: String) -> void:
	pending_leave = cid
	refresh()


func _cancel_leave() -> void:
	pending_leave = ""
	refresh()


func _confirm_leave(cid: String) -> void:
	pending_leave = ""
	var name := str(state.pack.character(cid).get("name", cid))
	if state.dismiss(cid):
		_msg.text = "%s离开了队伍。" % name
	else:
		_msg.text = "%s没有走。" % name
	refresh()


## In-party follow-up: speak the latest authored bond, or a mood line. Packs supply the
## words; this panel is the hook after they join.
func _talk(cid: String) -> void:
	var name := str(state.pack.character(cid).get("name", cid))
	var spoken := ""
	for b in Journal.bonds(state):
		if b.id != cid:
			continue
		var lines: Array = b.get("lines", [])
		if not lines.is_empty():
			spoken = str(lines[-1].line)
		break
	if spoken == "":
		var mood := Journal.mood(state, cid)
		if mood != "":
			spoken = mood + "。"
		else:
			var bio := str(state.pack.character(cid).get("bio", "")).strip_edges()
			spoken = "我还在。有事就说。" if bio == "" else "我跟着你。有话现在就能说。"
	_msg.text = "%s：「%s」" % [name, spoken]
	state.add_journal("你找%s谈了谈。" % name)
