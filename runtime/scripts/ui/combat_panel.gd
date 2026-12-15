class_name CombatPanel
extends Panel
## Turn-based combat UI. Full SRD: the player picks only the PC's actions; companions act on
## their modes, which can be switched at any time from this panel.
## Lite: one action (攻击 / 技能 / 物品 / 防御), companions auto-act from combat_role.
##
## Panel, not PanelContainer: a child's min width (rank labels, a 759 px stage, a HUD 队伍
## leftover) must not push offset_right past a 720-wide phone. Size follows anchors.

signal combat_done(outcome: String)

var cb: Combat
var state: GameState
var _roster: VBoxContainer
var _log: RichTextLabel
var _actions: HFlowContainer
var _modes: HFlowContainer
var _modes_hint: Label
var _title: Label
var _field: Label
var _selected_target := ""
var _log_shown := 0
var _split: BoxContainer
var _left: ScrollContainer

const FOE_TIP := "威胁：该敌人每轮对你方的预期伤害（▲ 为最高）\n命中 / 期望：你的最佳攻击对它的命中率与预期伤害\n◎：上次攻击它的队友"


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 16
	offset_top = 64
	offset_right = -16
	offset_bottom = -16
	clip_contents = true
	# See-through chrome so chapter scene art sits behind the two facing ranks.
	var chrome := UiKit.style(Color("#1d1426b0"), 14, Color("#4a356088"), 10)
	add_theme_stylebox_override("panel", chrome)
	var v := UiKit.vbox(8)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = chrome.get_margin(SIDE_LEFT)
	v.offset_top = chrome.get_margin(SIDE_TOP)
	v.offset_right = -chrome.get_margin(SIDE_RIGHT)
	v.offset_bottom = -chrome.get_margin(SIDE_BOTTOM)
	add_child(v)
	_title = UiKit.label("战斗", 24, UiKit.ACCENT)
	v.add_child(_title)
	_field = UiKit.label("", 14, UiKit.MUTED, true)
	v.add_child(_field)
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 16)
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_split)
	_left = ScrollContainer.new()
	_left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.drag_scroll(_left)
	_split.add_child(_left)
	var left := _left
	_roster = UiKit.vbox(6)
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_roster)
	var log_frame := PanelContainer.new()
	log_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_frame.add_theme_stylebox_override("panel", UiKit.style(Color("#1d1426d0"), 10, Color("#4a356066"), 8))
	_log = UiKit.rich(200)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_frame.add_child(_log)
	_split.add_child(log_frame)
	_modes_hint = UiKit.label("同伴模式（你只操控自己的角色）：", 14, UiKit.MUTED)
	v.add_child(_modes_hint)
	_modes = HFlowContainer.new()
	_modes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_modes)
	_actions = HFlowContainer.new()
	_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_actions)
	minimum_size_changed.connect(func(): _pin_side_offsets.call_deferred())
	set_compact(false)


## Narrow (portrait) screens stack the battlefield above the log instead of beside it.
func set_compact(on: bool) -> void:
	_split.vertical = on
	if on:
		_left.custom_minimum_size = Vector2(0, 280)
	else:
		var cap := int(_width_cap())
		_left.custom_minimum_size = Vector2(mini(580, maxi(cap - 200, 0)), 0)
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	_log.custom_minimum_size.y = 140 if on else 200
	_pin_side_offsets()


## Width comes from anchors. Reporting a child-driven min lets a 759 px stage shove
## offset_right past a 720-wide screen (and take 后撤 with it).
func _get_minimum_size() -> Vector2:
	return Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_VISIBILITY_CHANGED:
		_pin_side_offsets()


func _width_cap() -> float:
	var parent_w := 0.0
	if is_inside_tree():
		parent_w = get_viewport_rect().size.x
		var p := get_parent()
		if p is Control and (p as Control).size.x > 1:
			parent_w = (p as Control).size.x
	if parent_w <= 1:
		return 0.0
	var side := 8.0 if _split.vertical else 16.0
	return maxf(parent_w - side * 2.0, 1.0)


func _pin_side_offsets() -> void:
	if _split == null:
		return
	var side := 8.0 if _split.vertical else 16.0
	offset_left = side
	offset_right = -side


func start(p_cb: Combat, p_state: GameState) -> void:
	cb = p_cb
	state = p_state
	visible = true
	_log_shown = 0
	_log.text = ""
	_selected_target = ""
	cb.changed.connect(_refresh)
	cb.start()
	cb.run_until_player()
	_refresh()


func _refresh() -> void:
	if cb == null:
		return
	for i in range(_log_shown, cb.combat_log.size()):
		var l: String = cb.combat_log[i]
		var col := "#d8cce0"
		if l.begins_with("——"):
			col = "#e86a92"
		elif l.begins_with("◆"):
			col = "#ff8ad8"
		elif l.contains("传奇动作") or l.contains("巢穴动作") or l.begins_with("地形"):
			col = "#b8a0ff"
		elif l.contains("重击") or l.contains("死") or l.contains("倒下"):
			col = "#ffb070"
		elif l.contains("未命中"):
			col = "#9a90a8"
		elif l.contains("投降") or l.contains("认输") or l.contains("收住力道") or l.contains("死战令"):
			col = "#f0d070"
		if l.contains("未命中"):
			UiKit.ui_sfx("miss")
		elif l.contains("命中") or l.contains("重击"):
			UiKit.ui_sfx("hit")
		_log.append_text("[color=%s]%s[/color]\n" % [col, l])
	_log_shown = cb.combat_log.size()
	_title.text = "战斗 —— %s —— 第 %d 轮" % [cb.encounter.get("name", ""), cb.round_num]
	_field.text = field_text(cb)
	_field.visible = _field.text != ""
	_render_roster()
	_render_modes()
	_render_actions()


## Active terrain and the boss's remaining legendary actions, for the line under the title.
static func field_text(p_cb: Combat) -> String:
	var parts: Array = []
	for t in p_cb.terrain:
		if t.active:
			parts.append(p_cb.terrain_text(t))
	var b := p_cb.boss()
	if b != null and p_cb.legendary_max > 0:
		parts.append("%s 传奇动作 %d/%d" % [b.name, p_cb.legendary_points, p_cb.legendary_max])
	return "　｜　".join(parts)


func _bar(c: Creature, width: int = 120) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = c.max_hp
	pb.value = c.hp
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(width, 10)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if c.is_party():
		pb.add_theme_stylebox_override("fill", UiKit.style(Color("#5ac08a"), 6, Color.TRANSPARENT, 0))
	return pb


func _row_style(selected: bool, is_cur: bool) -> StyleBoxFlat:
	if selected:
		return UiKit.style(Color("#3d1f35"), 8, UiKit.ACCENT, 6)
	if is_cur:
		return UiKit.style(Color("#22323a"), 8, UiKit.ACCENT_2, 6)
	return UiKit.style(Color(0, 0, 0, 0), 8, Color.TRANSPARENT, 6)


## Threat per round, the PC's forecast against this foe, who is on it, and its surrender line.
func _foe_detail(c: Creature, top_threat: float) -> String:
	var parts: Array = []
	if cb.boss() == c:
		parts.append("首领")
	var th := CompanionAI.threat_of(cb, c)
	parts.append("%s威胁 %.1f/轮" % ["▲ " if th >= top_threat and th > 0.0 else "", th])
	var pc := cb.pc()
	if pc != null and pc.is_conscious() and not pc.attacks.is_empty():
		var atk := CompanionAI.best_attack(cb, pc, c)
		var fc := CompanionAI.attack_forecast(cb, pc, c, atk)
		parts.append("命中 %d%% 期望 %.1f" % [roundi(fc.hit * 100.0), fc.ev])
	var on: Array = CompanionAI.attackers_on(cb, c)
	if not on.is_empty():
		parts.append("◎ " + "、".join(on.map(func(p): return p.name.split("·")[0])))
	if CompanionAI.surrender_target(cb) == c:
		parts.append("生命 ≤ %d 投降" % (c.hp - CompanionAI.surrender_gap(cb, c)))
	return " · ".join(parts)


## Companion mode and whom each party member last went after.
func _party_detail(c: Creature) -> String:
	var parts: Array = []
	if c.kind != "pc" and not cb.is_lite():
		parts.append(Zh.mode(str(cb.companion_modes.get(c.id, "follow"))))
	var t := cb.by_id(cb.last_target_of.get(c.id, ""))
	if t != null and t.is_conscious() and t.is_party() != c.is_party():
		parts.append("→ " + t.name)
	return " · ".join(parts)


func _select(cid: String) -> void:
	_selected_target = cid
	_refresh()


func _render_roster() -> void:
	UiKit.clear(_roster)
	var cur := cb.current()
	if cb.is_player_turn() and not cb.opponents_of(cb.pc()).any(func(f): return f.id == _selected_target):
		var sug := CompanionAI.suggested_target(cb)
		_selected_target = sug.id if sug != null else ""
	var top_threat := 0.0
	for f in cb.living(cb.enemies()):
		top_threat = maxf(top_threat, CompanionAI.threat_of(cb, f))
	_roster.add_child(_initiative_strip(cur))
	_roster.add_child(_render_stage(cur, top_threat))
	_roster.add_child(_render_focus(cur, top_threat))
	var fallen: Array = []
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c.dead and not c.is_party():
			fallen.append(c.name)
	if not fallen.is_empty():
		_roster.add_child(UiKit.label("已倒下：" + "、".join(fallen), 13, UiKit.MUTED, true))


## Preferred rank 1 (front, nearest the clash) … 4 (back). Presentation only.
static func preferred_rank(p_cb: Combat, c: Creature) -> int:
	var role := CompanionAI.role_of(c)
	var engaged: bool = p_cb != null and c.is_conscious() and p_cb.is_engaged(c)
	if engaged:
		if role == "healer" or role == "support" or role == "control":
			return 2
		return 1
	if role == "tank":
		return 1
	if role == "healer" or role == "support":
		return 4
	if role == "control":
		return 3
	return 2 if _melee_primary(c) else 3


static func _melee_primary(c: Creature) -> bool:
	var melee := false
	var ranged := false
	for atk in c.attacks:
		if int(atk.get("range", 5)) <= 5:
			melee = true
		else:
			ranged = true
	if melee and not ranged:
		return true
	if ranged and not melee:
		return false
	return melee or c.attacks.is_empty()


## Unique ranks 1–4 per side; extras stack in the back.
static func assign_ranks(p_cb: Combat, members: Array) -> Dictionary:
	var slots := {1: [], 2: [], 3: [], 4: []}
	var ranked: Array = members.duplicate()
	ranked.sort_custom(func(a, b):
		var ra: int = preferred_rank(p_cb, a)
		var rb: int = preferred_rank(p_cb, b)
		if ra != rb:
			return ra < rb
		return str(a.id) < str(b.id))
	for c in ranked:
		var want := preferred_rank(p_cb, c)
		var placed := false
		var order: Array = [want]
		for d in range(1, 4):
			if want - d >= 1:
				order.append(want - d)
			if want + d <= 4:
				order.append(want + d)
		for r in order:
			if slots[r].is_empty():
				slots[r].append(c)
				placed = true
				break
		if not placed:
			slots[4].append(c)
	var out := {}
	for r in slots:
		for c in slots[r]:
			out[c.id] = r
	return out


static func rank_label(rank: int) -> String:
	match clampi(rank, 1, 4):
		1: return "前排"
		2: return "近距"
		3: return "远距"
		4: return "后排"
	return "后排"


func _rank_token_size(rank: int) -> int:
	var sizes: Array = [52, 46, 42, 38] if _split.vertical else [80, 70, 60, 52]
	return int(sizes[clampi(rank, 1, 4) - 1])


func _initiative_strip(cur: Creature) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c.dead and not c.is_party():
			continue
		var is_cur := cur == c and cb.outcome == ""
		flow.add_child(UiKit.token(state.pack, c.id.split("#")[0], 28, UiKit.PARTY_RING if c.is_party() else UiKit.FOE_RING, is_cur, not c.is_conscious()))
	return flow


func _render_stage(cur: Creature, _top_threat: float) -> Control:
	var stage := PanelContainer.new()
	stage.name = "combat_stage"
	stage.custom_minimum_size.y = 168 if _split.vertical else 200
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.add_theme_stylebox_override("panel", UiKit.style(Color("#120c18a8"), 12, Color("#3a2a4888"), 4 if _split.vertical else 8))
	var row := UiKit.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_child(row)
	var party: Array = []
	var foes: Array = []
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c.dead and not c.is_party():
			continue
		if c.is_party():
			party.append(c)
		else:
			foes.append(c)
	row.add_theme_constant_override("separation", 4 if _split.vertical else 8)
	row.add_child(_side_lane(party, true, cur))
	var clash := UiKit.vbox(4)
	clash.name = "clash"
	clash.custom_minimum_size.x = 36 if _split.vertical else 56
	clash.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	clash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var blade := UiKit.label("⚔", 22, UiKit.ACCENT)
	blade.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clash.add_child(blade)
	var near := UiKit.label("近战", 12, UiKit.MUTED)
	near.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clash.add_child(near)
	row.add_child(clash)
	row.add_child(_side_lane(foes, false, cur))
	return stage


func _side_lane(members: Array, is_party: bool, cur: Creature) -> Control:
	var lane := UiKit.hbox(4 if _split.vertical else 6)
	lane.name = "party_lane" if is_party else "enemy_lane"
	lane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lane.alignment = BoxContainer.ALIGNMENT_END if is_party else BoxContainer.ALIGNMENT_BEGIN
	var ranks: Dictionary = assign_ranks(cb, members)
	var by_rank := {1: [], 2: [], 3: [], 4: []}
	for c in members:
		by_rank[int(ranks.get(c.id, 4))].append(c)
	var order: Array = [4, 3, 2, 1] if is_party else [1, 2, 3, 4]
	for rank in order:
		var rnk: int = int(rank)
		var stack: Array = by_rank[rnk]
		if stack.is_empty():
			lane.add_child(_elevate(_empty_rank(rnk), rnk))
			continue
		var col := UiKit.vbox(4)
		col.size_flags_vertical = Control.SIZE_SHRINK_END
		for item in stack:
			var c: Creature = item
			var is_cur: bool = cur == c and cb.outcome == ""
			var targetable: bool = not c.is_party() and c.is_conscious() and cb.is_player_turn()
			var selected: bool = targetable and _selected_target == c.id
			col.add_child(_combatant_slot(c, rnk, is_cur, selected, targetable))
		lane.add_child(_elevate(col, rnk))
	return lane


func _elevate(inner: Control, rank: int) -> Control:
	var v := UiKit.vbox(0)
	v.size_flags_vertical = Control.SIZE_SHRINK_END
	v.add_child(inner)
	if rank >= 3:
		var sp := Control.new()
		sp.custom_minimum_size.y = 12 + (rank - 2) * 8
		v.add_child(sp)
	return v


func _empty_rank(rank: int) -> Control:
	var sz := _rank_token_size(rank)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(sz, sz + 24)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UiKit.style(Color("#ffffff08"), 10, Color("#ffffff22"), 2))
	var v := UiKit.vbox(2)
	p.add_child(v)
	var hole := ColorRect.new()
	hole.custom_minimum_size = Vector2(sz - 4, sz - 4)
	hole.color = Color("#ffffff08")
	v.add_child(hole)
	var lab := UiKit.label(rank_label(rank), 11, UiKit.MUTED)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	lab.custom_minimum_size.x = sz - 4
	v.add_child(lab)
	return p


func _combatant_slot(c: Creature, rank: int, is_cur: bool, selected: bool, targetable: bool) -> Control:
	var tok_size := _rank_token_size(rank)
	var slot_w := tok_size + 8
	var frame := PanelContainer.new()
	frame.set_meta("side", "party" if c.is_party() else "enemy")
	frame.set_meta("rank", rank)
	frame.set_meta("cid", c.id)
	frame.custom_minimum_size.x = slot_w
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel", _row_style(selected, is_cur))
	if not c.is_party():
		frame.tooltip_text = FOE_TIP
	var col := UiKit.vbox(2)
	frame.add_child(col)
	var tok := UiKit.token(state.pack, c.id.split("#")[0], tok_size, UiKit.PARTY_RING if c.is_party() else UiKit.FOE_RING, is_cur, not c.is_conscious())
	if not c.is_party():
		_flip_token(tok)
	col.add_child(tok)
	var mark := "▶ " if is_cur else ""
	var role := "（%s）" % Zh.role(CompanionAI.role_of(c)) if c.is_party() and c.kind != "pc" else ""
	var short := c.name.split("·")[0].split(" ")[0]
	var name_col := UiKit.ACCENT_2 if c.is_party() else Color("#f0a0a0")
	var nm := UiKit.label("%s%s%s" % [mark, short, role], 12 if _split.vertical else 13, name_col)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nm.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	nm.custom_minimum_size.x = slot_w - 6
	col.add_child(nm)
	col.add_child(_bar(c, tok_size))
	var rl := UiKit.label(rank_label(rank), 11, UiKit.MUTED)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	rl.custom_minimum_size.x = slot_w - 6
	col.add_child(rl)
	if c.is_party() and c.is_conscious() and not _split.vertical:
		var pd := _party_detail(c)
		if pd != "":
			var pdl := UiKit.label(pd, 11, UiKit.MUTED)
			pdl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pdl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pdl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			pdl.custom_minimum_size.x = slot_w - 6
			col.add_child(pdl)
	if targetable:
		frame.mouse_filter = Control.MOUSE_FILTER_STOP
		frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		frame.tooltip_text = "点击设为目标\n" + FOE_TIP
		var cid := c.id
		frame.gui_input.connect(func(e):
			if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
				_select(cid))
		for ch in col.get_children():
			ch.mouse_filter = Control.MOUSE_FILTER_PASS
		if not _split.vertical:
			var sel := "◉" if selected else "○"
			var tb := UiKit.button(sel + " 目标", func(): _select(cid), 84)
			tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			col.add_child(tb)
	return frame


func _flip_token(tok: Control) -> void:
	for ch in tok.get_children():
		if ch is TextureRect:
			(ch as TextureRect).flip_h = true


func _render_focus(cur: Creature, top_threat: float) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.style(Color("#22182ec8"), 8, Color("#4a356066"), 8))
	var v := UiKit.vbox(4)
	box.add_child(v)
	if cur != null and cb.outcome == "":
		var status := _status_bits(cur)
		var role := "（%s）" % Zh.role(CompanionAI.role_of(cur)) if cur.is_party() and cur.kind != "pc" else ""
		v.add_child(UiKit.label("▶ %s%s  先攻 %d  护甲 %d  生命 %d/%d%s" % [cur.name, role, cb.initiative.get(cur.id, 0), cur.ac(), cur.hp, cur.max_hp, status], 15, UiKit.ACCENT_2 if cur.is_party() else Color("#f0a0a0"), true))
		var pd := _party_detail(cur) if cur.is_party() else _foe_detail(cur, top_threat)
		if pd != "":
			v.add_child(UiKit.label(pd, 13, UiKit.MUTED, true))
	var tgt := cb.by_id(_selected_target)
	if tgt != null and tgt.is_conscious() and not tgt.is_party():
		v.add_child(UiKit.label("目标　%s  护甲 %d  生命 %d/%d" % [tgt.name, tgt.ac(), tgt.hp, tgt.max_hp], 14, UiKit.ACCENT, true))
		v.add_child(UiKit.label(_foe_detail(tgt, top_threat), 13, UiKit.HEROIC, true))
		if cb.is_player_turn():
			var tid := tgt.id
			var sel := "◉ 目标"
			v.add_child(UiKit.button(sel, func(): _select(tid), 84))
	return box


func _status_bits(c: Creature) -> String:
	var status := ""
	if c.dead:
		status = " ✝"
	elif c.hp <= 0:
		status = "（倒地 %d/%d）" % [c.death_successes, c.death_failures]
	for cond in c.conditions:
		if cond != "unconscious":
			status += " [%s]" % Zh.condition(cond)
	if cb.guardian_of.has(c.id):
		status += " [受守护]"
	if not c.concentration.is_empty():
		status += " {%s}" % c.concentration.name
	var foes := cb.engaged_with(c)
	if c.is_conscious() and not foes.is_empty():
		status += " ⚔ " + "、".join(foes.map(func(o): return o.name.split(" ")[0]))
	return status


func _render_modes() -> void:
	UiKit.clear(_modes)
	var lite := cb != null and cb.is_lite()
	_modes_hint.visible = not lite
	_modes.visible = not lite
	if lite:
		_modes_hint.text = "同伴按战斗职责自动行动。"
		_modes_hint.visible = not state.companions().is_empty()
		return
	_modes_hint.text = "同伴模式（你只操控自己的角色）："
	for c in state.companions():
		var lbl := UiKit.label(c.name.split(" ")[0] + ":", 15, UiKit.ACCENT_2)
		_modes.add_child(lbl)
		for m in Combat.MODES:
			var b := UiKit.button(Zh.mode(m), func(): state.set_mode(c.id, m); _refresh(), 84)
			b.toggle_mode = true
			b.button_pressed = state.companion_modes.get(c.id, "follow") == m
			_modes.add_child(b)
	if cb.evil_track and not state.companions().is_empty():
		var ls := UiKit.button("死战令", func():
			cb.last_stand = not cb.last_stand
			state.flags[SceneRunner.LAST_STAND_FLAG] = cb.last_stand
			_refresh(), 96)
		ls.toggle_mode = true
		ls.button_pressed = cb.last_stand
		ls.tooltip_text = "同伴死战到底：不撤退、不认输。"
		_modes.add_child(ls)


func _econ(kind: String) -> String:
	if cb != null and cb.is_lite():
		return "动作"
	return str({"action": "动作", "bonus": "附赠动作", "reaction": "反应"}.get(kind, kind))


func _target() -> String:
	var foes := cb.opponents_of(cb.pc()) if cb.pc() != null else []
	for f in foes:
		if f.id == _selected_target:
			return _selected_target
	var sug := CompanionAI.suggested_target(cb)
	return sug.id if sug != null else ""


func _render_actions() -> void:
	UiKit.clear(_actions)
	if cb.outcome != "":
		var txt: String = {"victory": "胜利！继续", "surrender": "敌人投降了！继续", "yield": "你认输了……继续", "death": "你死了……"}.get(cb.outcome, "战败……继续")
		var b := UiKit.button(txt, _finish, 220)
		_actions.add_child(b)
		UiKit.focus_later(b)
		return
	if not cb.is_player_turn():
		_actions.add_child(UiKit.label("…", 16, UiKit.MUTED))
		return
	var pc := cb.current()
	var tgt := cb.by_id(_target())
	for atk in pc.attacks:
		var to_hit := cb.attack_to_hit(pc, atk)
		var fc_txt := ""
		if tgt != null:
			var fc := CompanionAI.attack_forecast(cb, pc, tgt, atk)
			fc_txt = "｜%d%%，期望 %.1f" % [roundi(fc.hit * 100.0), fc.ev]
		var b := UiKit.button("%s (%s, %s%s)" % [atk.get("name", atk.id), Srd.fmt_mod(to_hit), atk.damage, fc_txt], func(): cb.act_attack(pc, _target(), atk.id); _refresh())
		b.disabled = not cb.can_act("action")
		_actions.add_child(b)
	var defend := "防御" if cb.is_lite() else "闪避"
	_add(UiKit.button(defend, func(): cb.act_dodge(pc); _refresh()), cb.can_act("action"))
	if not cb.is_lite():
		_add(UiKit.button("撤离", func(): cb.act_disengage(pc); _refresh()), cb.can_act("action") and cb.is_engaged(pc))
		_add(UiKit.button("后撤", func(): cb.act_withdraw(pc); _refresh()), not cb.moved and cb.is_engaged(pc) and not pc.has_condition("grappled"))
		_add(UiKit.button("推撞", func(): cb.act_shove(pc, _target()); _refresh()), cb.can_act("action") and _target() != "")
		for ally in cb.living(cb.allies_of(pc)):
			if ally != pc:
				_add(UiKit.button("协助 " + ally.name.split(" ")[0], func(): cb.act_help(pc, ally.id); _refresh()), cb.can_act("action"))
	for f in pc.features:
		var ftype := str(f.get("type", ""))
		if not ftype in ["heal", "save_attack", "guard", "spell_attack", "auto_damage", "buff", "save_condition"]:
			continue
		if cb.is_lite() and ftype == "guard":
			continue
		var kind := str(f.get("action", "action"))
		var on_ally := ftype in ["heal", "guard", "buff"]
		var levels: Array = pc.slots_at_or_above(int(f.slot_level)) if f.has("slot_level") else [0]
		if levels.is_empty():
			levels = [int(f.slot_level)]
		for lvl in levels:
			var tag := _econ(kind) if lvl == 0 else "%s，%d 环法术位 ×%d" % [_econ(kind), lvl, int(pc.spell_slots.get(str(lvl), 0))]
			var fb := UiKit.button("%s (%s)" % [f.get("name", f.id), tag], func(): cb.act_feature(pc, f.id, pc.id if on_ally else _target(), lvl); _refresh())
			_add(fb, pc.can_use_feature(f.id) and cb.can_act(kind))
	for item_id in state.inventory:
		var def := state.pack.item(item_id)
		if def.has("use") and int(state.inventory[item_id]) > 0:
			var ib := UiKit.button("%s ×%d" % [def.get("name", item_id), state.inventory[item_id]], func(): cb.act_item(pc, item_id); _refresh())
			var it := UiKit.art_icon(state.pack, item_id)
			if it != null:
				ib.icon = it
				ib.expand_icon = true
				ib.add_theme_constant_override("icon_max_width", 24)
			ib.disabled = not cb.can_act(str(def.use.get("action", "action")))
			_actions.add_child(ib)
	_add(UiKit.button("认输", func(): cb.act_yield(); _refresh()), true)
	var end := UiKit.button("结束回合", func(): cb.end_turn(); cb.run_until_player(); _refresh(), 120)
	_actions.add_child(end)
	var econ_txt := "动作：%s" % ("已用" if cb.action_used else "可用")
	if not cb.is_lite():
		econ_txt += "  附赠动作：%s" % ("已用" if cb.bonus_used else "可用")
	var econ := UiKit.label(econ_txt, 14, UiKit.MUTED)
	_actions.add_child(econ)


func _add(b: Button, enabled: bool) -> void:
	b.disabled = not enabled
	_actions.add_child(b)


func _finish() -> void:
	visible = false
	if cb == null:
		return
	var outcome := cb.outcome
	state.mark_rules(cb.rule_refs.keys())
	cb.changed.disconnect(_refresh)
	cb = null
	combat_done.emit(outcome)


## Drops the fight without reporting an outcome (a save was loaded over it).
func abandon() -> void:
	visible = false
	if cb != null and cb.changed.is_connected(_refresh):
		cb.changed.disconnect(_refresh)
	cb = null


## Test/smoke helper: plays the PC with a simple policy until the fight ends.
func autoplay(max_turns: int = 200) -> void:
	var n := 0
	while cb != null and cb.outcome == "" and n < max_turns:
		n += 1
		if cb.is_player_turn():
			var t := _target()
			if t != "":
				cb.act_attack(cb.current(), t)
			cb.end_turn()
		cb.run_until_player()
	_refresh()
