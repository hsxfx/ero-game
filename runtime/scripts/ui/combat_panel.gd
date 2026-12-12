class_name CombatPanel
extends PanelContainer
## Turn-based combat UI. The player picks only the PC's actions; companions act on their
## modes, which can be switched at any time from this panel.

signal combat_done(outcome: String)

var cb: Combat
var state: GameState
var _roster: VBoxContainer
var _log: RichTextLabel
var _actions: HFlowContainer
var _modes: HFlowContainer
var _title: Label
var _field: Label
var _selected_target := ""
var _log_shown := 0
var _split: BoxContainer
var _left: ScrollContainer
var stage: CombatStage

const FOE_TIP := "威胁：该敌人每轮对你方的预期伤害（▲ 为最高）\n命中 / 期望：你的最佳攻击对它的命中率与预期伤害\n◎：上次攻击它的队友"


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 16
	offset_top = 64
	offset_right = -16
	offset_bottom = -16
	var v := UiKit.vbox(8)
	add_child(v)
	_title = UiKit.label("战斗", 24, UiKit.ACCENT)
	v.add_child(_title)
	_field = UiKit.label("", 14, UiKit.MUTED, true)
	v.add_child(_field)
	stage = CombatStage.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 1.15
	stage.target_clicked.connect(_select)
	v.add_child(stage)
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
	_log = UiKit.rich(200)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_log)
	v.add_child(UiKit.label("同伴模式（你只操控自己的角色）：", 14, UiKit.MUTED))
	_modes = HFlowContainer.new()
	v.add_child(_modes)
	_actions = HFlowContainer.new()
	v.add_child(_actions)
	set_compact(false)


## Narrow (portrait) screens stack the roster above the log instead of beside it.
func set_compact(on: bool) -> void:
	_split.vertical = on
	_left.custom_minimum_size = Vector2(0, 240) if on else Vector2(580, 0)
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	_log.custom_minimum_size.y = 140 if on else 110
	stage.custom_minimum_size.y = 240 if on else 150
	stage.size_flags_vertical = Control.SIZE_FILL if on else Control.SIZE_EXPAND_FILL


## `bg_slot`: the combat node's scene background; the chapter map background stands in without one.
func start(p_cb: Combat, p_state: GameState, bg_slot: String = "") -> void:
	cb = p_cb
	state = p_state
	if bg_slot == "" or p_state.pack.art_slot(bg_slot).path == "":
		bg_slot = str(p_state.pack.chapter(p_state.chapter_id).get("map", {}).get("background", ""))
	stage.setup(p_cb, p_state.pack, bg_slot)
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
		_log.append_text("[color=%s]%s[/color]\n" % [col, l])
	_log_shown = cb.combat_log.size()
	_title.text = "战斗 —— %s —— 第 %d 轮" % [cb.encounter.get("name", ""), cb.round_num]
	_field.text = field_text(cb)
	_field.visible = _field.text != ""
	_render_roster()
	stage.refresh(_selected_target, cb.is_player_turn() and cb.outcome == "")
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


func _bar(c: Creature) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = c.max_hp
	pb.value = c.hp
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(120, 14)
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
	if c.kind != "pc":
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
	var fallen: Array = []
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c.dead and not c.is_party():
			fallen.append(c.name)
			continue
		var row := UiKit.hbox(8)
		var is_cur := cur == c and cb.outcome == ""
		var targetable := not c.is_party() and c.is_conscious() and cb.is_player_turn()
		var selected := targetable and _selected_target == c.id
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", _row_style(selected, is_cur))
		frame.add_child(row)
		if not c.is_party():
			frame.tooltip_text = FOE_TIP
		if targetable:
			frame.mouse_filter = Control.MOUSE_FILTER_STOP
			frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			frame.tooltip_text = "点击设为目标\n" + FOE_TIP
			frame.gui_input.connect(func(e):
				if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
					_select(c.id))
		row.add_child(UiKit.token(state.pack, c.id.split("#")[0], 44, UiKit.PARTY_RING if c.is_party() else UiKit.FOE_RING, is_cur, not c.is_conscious()))
		var mark := "▶ " if is_cur else ""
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
		var name_col := UiKit.ACCENT_2 if c.is_party() else Color("#f0a0a0")
		var role := "（%s）" % Zh.role(CompanionAI.role_of(c)) if c.is_party() and c.kind != "pc" else ""
		var info := UiKit.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nm := UiKit.label("%s%s%s  先攻 %d  护甲 %d  生命 %d/%d%s" % [mark, c.name, role, cb.initiative.get(cid, 0), c.ac(), c.hp, c.max_hp, status], 15, name_col, true)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(nm)
		var detail := ""
		if c.is_conscious():
			detail = _party_detail(c) if c.is_party() else _foe_detail(c, top_threat)
		if detail != "":
			var det := UiKit.label(detail, 13, UiKit.HEROIC if selected else UiKit.MUTED, true)
			det.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info.add_child(det)
		row.add_child(info)
		row.add_child(_bar(c))
		if targetable:
			for ch in row.get_children():
				ch.mouse_filter = Control.MOUSE_FILTER_PASS
			var sel := "◉" if selected else "○"
			var tb := UiKit.button(sel + " 目标", func(): _select(c.id), 84)
			tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(tb)
		_roster.add_child(frame)
	if not fallen.is_empty():
		_roster.add_child(UiKit.label("已倒下：" + "、".join(fallen), 13, UiKit.MUTED, true))


func _render_modes() -> void:
	UiKit.clear(_modes)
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
	_add(UiKit.button("闪避", func(): cb.act_dodge(pc); _refresh()), cb.can_act("action"))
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
	var econ := UiKit.label("动作：%s  附赠动作：%s" % ["已用" if cb.action_used else "可用", "已用" if cb.bonus_used else "可用"], 14, UiKit.MUTED)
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
