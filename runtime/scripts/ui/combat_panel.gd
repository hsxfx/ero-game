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
var _selected_target := ""
var _log_shown := 0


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
	var h := UiKit.hbox(16)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var left := ScrollContainer.new()
	left.custom_minimum_size.x = 420
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(left)
	_roster = UiKit.vbox(6)
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_roster)
	_log = UiKit.rich(200)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(_log)
	v.add_child(UiKit.label("同伴模式（你只操控自己的角色）：", 14, UiKit.MUTED))
	_modes = HFlowContainer.new()
	v.add_child(_modes)
	_actions = HFlowContainer.new()
	v.add_child(_actions)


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
		elif l.contains("重击") or l.contains("死") or l.contains("倒下"):
			col = "#ffb070"
		elif l.contains("未命中"):
			col = "#9a90a8"
		_log.append_text("[color=%s]%s[/color]\n" % [col, l])
	_log_shown = cb.combat_log.size()
	_title.text = "战斗 —— %s —— 第 %d 轮" % [cb.encounter.get("name", ""), cb.round_num]
	_render_roster()
	_render_modes()
	_render_actions()


func _bar(c: Creature) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = c.max_hp
	pb.value = c.hp
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(120, 14)
	if c.is_party():
		pb.add_theme_stylebox_override("fill", UiKit.style(Color("#5ac08a"), 6, Color.TRANSPARENT, 0))
	return pb


func _render_roster() -> void:
	UiKit.clear(_roster)
	var cur := cb.current()
	for cid in cb.order:
		var c := cb.by_id(cid)
		var row := UiKit.hbox(8)
		var is_cur := cur == c and cb.outcome == ""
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
		var nm := UiKit.label("%s%s  先攻 %d  护甲 %d  生命 %d/%d%s" % [mark, c.name, cb.initiative.get(cid, 0), c.ac(), c.hp, c.max_hp, status], 15, name_col, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		row.add_child(_bar(c))
		if not c.is_party() and c.is_conscious() and cb.is_player_turn():
			var sel := "◉" if _selected_target == c.id else "○"
			row.add_child(UiKit.button(sel + " 目标", func(): _selected_target = c.id; _refresh(), 100))
		_roster.add_child(row)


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
	return foes[0].id if not foes.is_empty() else ""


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
	for atk in pc.attacks:
		var to_hit := cb.attack_to_hit(pc, atk)
		var b := UiKit.button("%s (%s, %s)" % [atk.get("name", atk.id), Srd.fmt_mod(to_hit), atk.damage], func(): cb.act_attack(pc, _target(), atk.id); _refresh())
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
