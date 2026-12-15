class_name Hud
extends PanelContainer
## Top bar: PC status, morality, party follow-mode toggles, and menu buttons.
##
## Responsive by available width:
##   WIDE    one row: status | party | buttons
##   MEDIUM  status | buttons, party on a wrapping second row
##   NARROW  wrapping status | 更多 menu, party as one tap-to-cycle mode button per companion

signal open_sheet
signal open_journal
signal open_levelup
signal open_inventory
signal open_party
signal open_wiki
signal save_pressed
signal load_pressed
signal sync_pressed
signal settings_pressed
signal menu_pressed

enum Layout { WIDE, MEDIUM, NARROW }

const SEP := 12
const BUTTON_W := 64
const PC_FACE := 32
const COMP_FACE := 32

var state: GameState
var layout := Layout.WIDE
var _top: HBoxContainer
var _status: HFlowContainer
var _party: HFlowContainer
var _party_row: HFlowContainer
var _buttons: HBoxContainer
var _more: MenuButton
var _actions: Array = []
var _width := -1.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = 8
	offset_right = -8
	offset_top = 8
	add_theme_stylebox_override("panel", UiKit.style(Color("#2b1d38e0"), 10, Color("#4a3560"), 8))
	_actions = [["角色", open_sheet], ["背包", open_inventory], ["队伍", open_party], ["日志", open_journal], ["百科", open_wiki], ["存档", save_pressed], ["读档", load_pressed], ["同步", sync_pressed], ["设置", settings_pressed], ["菜单", menu_pressed]]
	var v := UiKit.vbox(4)
	add_child(v)
	_top = UiKit.hbox(SEP)
	v.add_child(_top)
	_status = HFlowContainer.new()
	_status.add_theme_constant_override("h_separation", SEP)
	_status.add_theme_constant_override("v_separation", 2)
	_top.add_child(_status)
	_party = HFlowContainer.new()
	_party.add_theme_constant_override("h_separation", 8)
	_party.add_theme_constant_override("v_separation", 4)
	_party.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(_party)
	_buttons = UiKit.hbox(6)
	_top.add_child(_buttons)
	for pair in _actions:
		var sig: Signal = pair[1]
		_buttons.add_child(UiKit.button(pair[0], func(): sig.emit(), BUTTON_W))
	_more = MenuButton.new()
	_more.text = "更多"
	_more.flat = false
	_more.custom_minimum_size = Vector2(BUTTON_W + 8, UiKit.tap_h())
	_more.focus_mode = Control.FOCUS_ALL
	var pm := _more.get_popup()
	for i in _actions.size():
		pm.add_item(_actions[i][0], i)
	pm.add_theme_font_size_override("font_size", 20)
	pm.id_pressed.connect(func(id: int): (_actions[id][1] as Signal).emit())
	_top.add_child(_more)
	_party_row = HFlowContainer.new()
	_party_row.add_theme_constant_override("h_separation", 8)
	_party_row.add_theme_constant_override("v_separation", 4)
	v.add_child(_party_row)
	# Flow rows report a smaller minimum height once they get wider; follow it down.
	minimum_size_changed.connect(func(): _shrink.call_deferred())


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not is_equal_approx(size.x, _width):
		_width = size.x
		_apply_layout.call_deferred()


func bind(p_state: GameState) -> void:
	if state != null and state.changed.is_connected(refresh):
		state.changed.disconnect(refresh)
	state = p_state
	state.changed.connect(refresh)
	refresh()


static func _row_width(c: Container, sep: int) -> float:
	var w := 0.0
	var n := 0
	for ch in c.get_children():
		if ch is Control and ch.visible:
			w += (ch as Control).get_combined_minimum_size().x
			n += 1
	return w + sep * maxi(n - 1, 0)


## Picks the layout for an inner width from the natural single-row widths of each block.
static func pick_layout(inner: float, status_w: float, party_w: float, buttons_w: float) -> Layout:
	if status_w + party_w + buttons_w + SEP * 2 <= inner:
		return Layout.WIDE
	if status_w + buttons_w + SEP <= inner and party_w <= inner:
		return Layout.MEDIUM
	return Layout.NARROW


func _apply_layout() -> void:
	if state == null:
		return
	var pad := 16.0
	var inner := (size.x if size.x > 0 else get_viewport_rect().size.x - 16) - pad
	_fill_party(false)
	var status_w := _row_width(_status, SEP)
	var want := pick_layout(inner, status_w, _row_width(_party, 8), _row_width(_buttons, 6))
	layout = want
	_buttons.visible = want != Layout.NARROW
	_more.visible = want == Layout.NARROW
	var target: Container = _party if want == Layout.WIDE else _party_row
	_fill_party(want == Layout.NARROW, target)
	_party_row.visible = want != Layout.WIDE and _party_row.get_child_count() > 0
	# A flow container's minimum width is its widest child, so pin it to one row unless wrapping is wanted.
	_status.custom_minimum_size.x = status_w if want != Layout.NARROW else 0.0
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party.visible = want == Layout.WIDE
	_party.custom_minimum_size.x = _row_width(_party, 8) if want == Layout.WIDE else 0.0
	_shrink.call_deferred()


## Top-anchored controls grow to their minimum height but never shrink back on their own.
func _shrink() -> void:
	# An over-wide row seen before the layout settles pushes offset_right out; put the margin back.
	offset_right = -8
	size = Vector2(size.x, 0)


func refresh() -> void:
	if state == null:
		return
	var pc := state.pc()
	var pk := state.pack
	UiKit.clear(_status)
	var id_row := UiKit.hbox(8)
	id_row.add_child(UiKit.avatar(pk, pc.id, PC_FACE))
	var nm := UiKit.label(pc.name, 15, UiKit.ACCENT_2)
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	id_row.add_child(nm)
	_status.add_child(id_row)
	_status.add_child(UiKit.stat_chip(pk, "hp", "%d/%d" % [pc.hp, pc.max_hp], UiKit.TEXT, "生命值"))
	_status.add_child(UiKit.stat_chip(pk, "charm", str(pc.charm), UiKit.TEXT, "魅惑（魅力检定 +%d）" % pc.charm_bonus()))
	_status.add_child(UiKit.stat_chip(pk, "stamina", "%d/%d" % [pc.stamina, pc.stamina_max], UiKit.TEXT, "体力"))
	_status.add_child(UiKit.stat_chip(pk, "moral_die", state.alignment_name(), UiKit.MUTED, "阵营（影响道德骰）"))
	var reps: Array = []
	for f in state.reputation:
		reps.append("%s %+d" % [str(pk.factions.get(f, {}).get("name", f)), int(state.reputation[f])])
	if not reps.is_empty():
		_status.add_child(UiKit.stat_chip(pk, "reputation", str(reps.size()), UiKit.TEXT, "声望：" + "，".join(reps)))
	_status.add_child(UiKit.stat_chip(pk, "gold", str(state.gold), UiKit.HEROIC, "金币"))
	_status.add_child(UiKit.xp_chip(pk, pc.level, state.xp))
	var pending := 0
	for c in state.party():
		if c != null:
			pending += ClassSystem.pending_count(state, c)
	if pending > 0:
		var lb := UiKit.button("可升级（%d）" % pending, func(): open_levelup.emit())
		lb.tooltip_text = "有待定的升级选择：进阶技能、属性提升或专长"
		lb.add_theme_color_override("font_color", UiKit.HEROIC)
		lb.custom_minimum_size.y = UiKit.tap_h(32)
		_status.add_child(lb)
	_apply_layout()


func _fill_party(cycle: bool, target: Container = null) -> void:
	UiKit.clear(_party)
	UiKit.clear(_party_row)
	var into: Container = target if target != null else _party
	for c in state.companions():
		var short_name: String = c.name.split(" ")[0]
		var cur: String = state.companion_modes.get(c.id, "follow")
		if cycle:
			var row := UiKit.hbox(4)
			row.add_child(UiKit.avatar(state.pack, c.id, 24))
			var b := UiKit.button("%s·%s" % [short_name, Zh.mode(cur).substr(0, 1)], func(): state.set_mode(c.id, Combat.MODES[(Combat.MODES.find(cur) + 1) % Combat.MODES.size()]))
			b.tooltip_text = "点按切换%s的行动方式" % short_name
			b.custom_minimum_size = Vector2(68, UiKit.tap_h(32))
			row.add_child(b)
			into.add_child(row)
			continue
		var group := UiKit.hbox(8)
		group.add_child(UiKit.avatar(state.pack, c.id, COMP_FACE))
		var tag := UiKit.label("%s:" % short_name, 14, UiKit.ACCENT_2)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		group.add_child(tag)
		for m in Combat.MODES:
			var b := UiKit.button(Zh.mode(m).substr(0, 1), func(): state.set_mode(c.id, m))
			b.tooltip_text = Zh.mode(m)
			b.toggle_mode = true
			b.button_pressed = cur == m
			b.custom_minimum_size = Vector2(UiKit.TAP, UiKit.TAP) if UiKit.touch else Vector2(34, 32)
			group.add_child(b)
		into.add_child(group)
