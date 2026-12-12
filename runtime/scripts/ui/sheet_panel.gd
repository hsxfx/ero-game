class_name SheetPanel
extends PanelContainer
## Character sheet with two tabs:
##   属性: abilities, saves, skills with live bonuses (charm/modifiers included), house resources,
##         morality (alignment, reputation, closed paths), affinity, journal.
##   职业: class levels, tendency and track, permanently learned class skills, locked skills with
##         reasons, and the change-class / multiclass flow (never removes learned skills).
##   升级: pending level-up choices for the party (LevelUpView).

var state: GameState
## Overrides UiKit.text_scale when > 0 (tests).
var scale_override := 0.0
var _scale := 1.0
var _title: Label
var _close: Button
var _body: RichTextLabel
var _class_box: ScrollContainer
var _class_v: VBoxContainer
var _level_box: ScrollContainer
var _level: LevelUpView
var _tab_buttons := {}
var _tab := "stats"
var _pending := {}
var _message := ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	_title = UiKit.label("角色", 24, UiKit.ACCENT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	for pair in [["stats", "属性"], ["class", "职业"], ["levelup", "升级"]]:
		var key: String = pair[0]
		var b := UiKit.button(pair[1], func(): show_tab(key), 96)
		b.toggle_mode = true
		_tab_buttons[key] = b
		top.add_child(b)
	_close = UiKit.button("关闭", func(): visible = false, 90)
	top.add_child(_close)
	v.add_child(top)
	_body = UiKit.rich(400)
	_body.scroll_following = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	_class_box = ScrollContainer.new()
	_class_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_class_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_class_v = UiKit.vbox(10)
	_class_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_class_box.add_child(_class_v)
	v.add_child(_class_box)
	_level_box = ScrollContainer.new()
	_level_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_level_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_level = LevelUpView.new()
	_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level.answered.connect(_refresh_tabs)
	_level_box.add_child(_level)
	v.add_child(_level_box)
	_apply_layout()


func _ready() -> void:
	get_viewport().size_changed.connect(_on_resize)


func _on_resize() -> void:
	var before := _scale
	_apply_layout()
	if visible and before != _scale:
		refresh()


## Margins, fonts and touch targets follow UiKit.text_scale (bigger on phones / portrait).
func _apply_layout() -> void:
	_scale = scale_override if scale_override > 0 else UiKit.text_scale(self)
	var compact := _scale > 1.0
	offset_left = 10 if compact else 60
	offset_right = -10 if compact else -60
	offset_top = 10 if compact else 60
	offset_bottom = -10 if compact else -40
	_title.add_theme_font_size_override("font_size", _fs(24))
	for b in _tab_buttons.values() + [_close]:
		_size_button(b, 96)
	if compact:
		for b in _tab_buttons.values() + [_close]:
			b.custom_minimum_size.x = 0
	UiKit.rich_font_size(_body, _fs(18))
	_level.ui_scale = _scale


func _fs(base: int) -> int:
	return roundi(base * _scale)


func _size_button(b: Button, min_w: int) -> void:
	b.add_theme_font_size_override("font_size", _fs(18))
	b.custom_minimum_size = Vector2(roundi(min_w * _scale), roundi(UiKit.tap_h(40) * _scale))


func _button(text: String, cb: Callable) -> Button:
	var b := UiKit.button(text, cb)
	_size_button(b, 120)
	if _scale > 1.0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func open(p_state: GameState, tab: String = "") -> void:
	state = p_state
	visible = true
	_pending = {}
	_message = ""
	_level.note = ""
	if tab != "":
		_tab = tab
	_apply_layout()
	refresh()


func show_tab(key: String) -> void:
	_tab = key
	_pending = {}
	refresh()


func refresh() -> void:
	if state == null:
		return
	_body.visible = _tab == "stats"
	_class_box.visible = _tab == "class"
	_level_box.visible = _tab == "levelup"
	_body.text = build_text(state, _fs(22))
	_build_class_tab()
	_level.state = state
	_level.refresh()
	_refresh_tabs()


## Tab buttons, with the party's pending level-up count on 升级.
func _refresh_tabs() -> void:
	for k in _tab_buttons:
		_tab_buttons[k].button_pressed = k == _tab
	var n := 0
	for c in state.party():
		if c != null:
			n += ClassSystem.pending_count(state, c)
	_tab_buttons.levelup.text = "升级（%d）" % n if n > 0 else "升级"


# --- class tab -------------------------------------------------------------

func _build_class_tab() -> void:
	UiKit.clear(_class_v)
	if _message != "":
		_class_v.add_child(UiKit.label(_message, _fs(18), UiKit.ACCENT_2, true))
	var summary := UiKit.rich()
	UiKit.rich_font_size(summary, _fs(18))
	summary.text = build_class_text(state, _fs(22))
	_class_v.add_child(summary)
	_class_v.add_child(UiKit.label("转职 / 兼修", _fs(22), UiKit.ACCENT))
	var rule := PanelContainer.new()
	rule.add_theme_stylebox_override("panel", UiKit.style(Color("#2e2140"), 10, UiKit.ACCENT_2, roundi(10 * _scale)))
	var rv := UiKit.vbox(roundi(4 * _scale))
	rule.add_child(rv)
	rv.add_child(UiKit.label("铁律：习得的技能永久保留", _fs(19), UiKit.ACCENT_2, true))
	rv.add_child(UiKit.label("转职、兼修、倾向反转都不会让你失去任何已学技能、专长或其加成。", _fs(17), UiKit.TEXT, true))
	rv.add_child(UiKit.label("转职：全部职业等级移入新职业，立刻学会新职业对应等级的技能，并补选它的进阶。兼修：现有等级不动，之后的升级投入新职业。每次长休只能转换一次。", _fs(16), UiKit.MUTED, true))
	_class_v.add_child(rule)
	var pc := state.pc()
	for cid in state.pack.classes:
		_class_v.add_child(_class_row(pc, cid))


func _class_row(pc: Creature, cid: String) -> Control:
	var cdef: Dictionary = state.pack.class_def(cid)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 10, Color("#4a3560"), roundi(10 * _scale)))
	var v := UiKit.vbox(roundi(6 * _scale))
	panel.add_child(v)
	var lv := int(pc.class_levels.get(cid, 0))
	var head := "%s%s%s" % [cdef.get("name", cid), ("  %d 级" % lv) if lv > 0 else "", "  · 升级投入中" if pc.current_class == cid else ""]
	v.add_child(UiKit.label(head, _fs(20), UiKit.HEROIC if lv > 0 else UiKit.TEXT))
	v.add_child(UiKit.label(str(cdef.get("description", "")), _fs(17), UiKit.MUTED, true))
	var tracks: Array = cdef.get("allowed_tracks", ClassSystem.TRACKS)
	var tnames: Array = []
	for t in ["good", "evil"]:
		if t in tracks and cdef.get("tracks", {}).has(t):
			tnames.append("%s：%s" % [Zh.track(t), ClassSystem.track_name(state, cid, t)])
	v.add_child(UiKit.label("接纳倾向：%s%s" % ["、".join(tracks.map(func(t): return Zh.track(str(t)))), ("  ·  " + "  ·  ".join(tnames)) if not tnames.is_empty() else ""], _fs(16), UiKit.MUTED, true))
	if not _pending.is_empty() and _pending.cls == cid:
		var mode: String = _pending.mode
		var cname := str(cdef.get("name", cid))
		var ask := "确认转职为%s？全部 %d 级将移入%s。" % [cname, maxi(ClassSystem.total_levels(pc), pc.level), cname] if mode == "change" else "确认兼修%s？现有等级不变，之后的升级投入%s。" % [cname, cname]
		v.add_child(UiKit.label(ask, _fs(18), UiKit.ACCENT_2, true))
		var gain: Array = ClassSystem.change_preview(state, pc, cid, mode).map(func(s): return str(s.get("name", s.id)))
		var picks := ClassSystem.change_pick_count(state, pc, cid, mode)
		var lines: Array = ["保留：全部 %d 项已学技能与专长" % pc.learned_skills.size()]
		if not gain.is_empty():
			lines.append("立即习得：" + "、".join(gain))
		if picks > 0:
			lines.append("可补选进阶：%d 项（在「升级」页选择）" % picks)
		v.add_child(UiKit.label("\n".join(lines), _fs(17), UiKit.TEXT, true))
		var row := UiKit.hbox(roundi(10 * _scale))
		row.add_child(_button("确认", func(): _confirm(cid, mode)))
		row.add_child(_button("取消", _cancel))
		v.add_child(row)
		return panel
	var row2 := UiKit.hbox(roundi(10 * _scale))
	var why_change := ClassSystem.change_block_reason(state, pc, cid, "change")
	var why_multi := ClassSystem.change_block_reason(state, pc, cid, "multiclass")
	var bc := _button("转职", func(): _ask(cid, "change"))
	bc.disabled = why_change != ""
	row2.add_child(bc)
	var bm := _button("兼修", func(): _ask(cid, "multiclass"))
	bm.disabled = why_multi != ""
	row2.add_child(bm)
	v.add_child(row2)
	var reasons: Array = []
	if why_change != "":
		reasons.append("转职：" + why_change)
	if why_multi != "" and why_multi != why_change:
		reasons.append("兼修：" + why_multi)
	if not reasons.is_empty():
		v.add_child(UiKit.label("；".join(reasons), _fs(16), UiKit.GREY, true))
	return panel


func _ask(cid: String, mode: String) -> void:
	_pending = {"cls": cid, "mode": mode}
	_message = ""
	refresh()


func _cancel() -> void:
	_pending = {}
	refresh()


func _confirm(cid: String, mode: String) -> void:
	var r := ClassSystem.change_class(state, state.pc(), cid, mode)
	_pending = {}
	if r.ok:
		var names: Array = r.learned.map(func(s): return str(s.get("name", s.id)))
		var cname := ClassSystem.class_label(state, cid)
		_message = ("完成。新习得：%s" % "、".join(names)) if not names.is_empty() else ("完成。下次升级时获得%s等级。" % cname if mode == "multiclass" else "完成。")
		var picks := ClassSystem.pending_picks(state, state.pc()).size()
		if picks > 0:
			_message += " 有 %d 项进阶待选，见「升级」页。" % picks
	else:
		_message = str(r.reason)
	refresh()
	_class_box.scroll_vertical = 0


static func build_class_text(s: GameState, head_size: int = 22) -> String:
	var pc := s.pc()
	var ge := int(s.alignment.good_evil)
	var track := ClassSystem.tendency(s, pc)
	var out := "[b][font_size=%d]%s[/font_size][/b]  %s\n" % [head_size, pc.name, ClassSystem.levels_text(s, pc)]
	if pc.current_class != "":
		out += "之后的升级投入：%s\n" % ClassSystem.class_label(s, pc.current_class)
	var track_col := "#f0d070" if track == "good" else ("#c04050" if track == "evil" else "#b9a7c4")
	out += "倾向：[color=%s]%s[/color]" % [track_col, Zh.track(track)]
	if track != "neutral" and pc.current_class != "":
		out += " · %s" % ClassSystem.track_name(s, pc.current_class, track)
	out += "（善恶 %s；≥ +%d 善途，≤ −%d 恶途）\n" % [Srd.fmt_mod(ge), ClassSystem.TRACK_THRESHOLD, ClassSystem.TRACK_THRESHOLD]
	var cdef := s.pack.class_def(pc.current_class)
	if not cdef.is_empty() and not ClassSystem.class_allows(cdef, track):
		out += "[color=#c04050]%s不接纳%s倾向：暂时无法获得新的%s技能（已学会的照常使用）。[/color]\n" % [cdef.get("name", ""), Zh.track(track), cdef.get("name", "")]
	out += "\n[b]已习得技能（永久保留）[/b]\n"
	if pc.learned_skills.is_empty():
		out += "  ——\n"
	for sid in pc.learned_skills:
		var sk := s.pack.class_skill(str(sid))
		if sk.is_empty():
			continue
		out += "  [color=%s]●[/color] [b]%s[/b]  [color=#b9a7c4]%s[/color]\n      %s\n" % [_track_color(str(sk.get("track", "common"))), sk.get("name", sid), ClassSystem.skill_source(s, sk), sk.get("description", "")]
	var locked: Array = []
	var shown := {}
	for cid in pc.class_levels.keys() + [pc.current_class]:
		if shown.has(cid) or s.pack.class_def(cid).is_empty():
			continue
		shown[cid] = true
		for sk in s.pack.class_def(cid).get("skills", []):
			if str(sk.id) in pc.learned_skills:
				continue
			var full := s.pack.class_skill(str(sk.id))
			locked.append("  [color=#6f6078]○[/color] %s  [color=#b9a7c4]%s[/color]  [color=#9a9aa8]%s[/color]\n" % [sk.get("name", sk.id), ClassSystem.skill_source(s, full), ClassSystem.skill_lock_reason(s, pc, full)])
	if not locked.is_empty():
		out += "\n[b]尚未习得[/b]\n" + "".join(locked)
	var comps := s.companions().filter(func(c): return not c.class_levels.is_empty())
	if not comps.is_empty():
		out += "\n[b]同伴[/b]\n"
		for c in comps:
			var names: Array = c.learned_skills.map(func(x): return str(s.pack.class_skill(str(x)).get("name", x)))
			out += "  %s —— %s · %s倾向%s\n" % [c.name, ClassSystem.levels_text(s, c), Zh.track(ClassSystem.tendency(s, c)), ("：" + "、".join(names)) if not names.is_empty() else ""]
	return out


static func _track_color(t: String) -> String:
	return {"good": "#f0d070", "evil": "#c04050"}.get(t, "#8fd3c7")


# --- stats tab -------------------------------------------------------------

static func build_text(s: GameState, head_size: int = 22) -> String:
	var pc := s.pc()
	var d := s.pack.character(pc.id)
	var klass := ClassSystem.levels_text(s, pc) if not pc.class_levels.is_empty() else Zh.klass(str(d.get("class", "")))
	var out := "[b][font_size=%d]%s[/font_size][/b]  %d 级 %s %s · %s · %s倾向\n" % [head_size, pc.name, pc.level, Zh.ancestry(str(d.get("ancestry", ""))), klass, s.alignment_name(), Zh.track(ClassSystem.tendency(s, pc))]
	out += "生命值 %d/%d · 护甲等级 %d · 熟练加值 %s · 经验值 %d · 金币 %d\n" % [pc.hp, pc.max_hp, pc.ac(), Srd.fmt_mod(pc.prof_bonus()), s.xp, s.gold]
	out += "[color=#e86a92]魅惑 %d（魅力 %s）[/color] · [color=#8fd3c7]体力 %d/%d%s[/color]\n\n" % [pc.charm, Srd.fmt_mod(pc.charm_bonus()), pc.stamina, pc.stamina_max, " —— 精疲力竭" if pc.is_spent() else ""]
	out += "[b]属性[/b]\n"
	for a in Srd.ABILITIES:
		var sv: int = RulesChecks.save_bonus(pc, a).total
		out += "  %s %d（%s）   豁免 %s%s\n" % [Zh.ability(a), pc.abilities[a], Srd.fmt_mod(pc.ability_mod(a)), Srd.fmt_mod(sv), " ●" if a in pc.save_profs else ""]
	out += "\n[b]技能[/b]  （● 熟练）\n"
	var keys := Srd.SKILLS.keys()
	keys.sort()
	for sk in keys:
		var b: int = RulesChecks.check_bonus(pc, Srd.SKILLS[sk], sk).total
		out += "  %s%s %s" % ["● " if sk in pc.skill_profs else "   ", Zh.skill(sk), Srd.fmt_mod(b)]
		out += "   被动 %d\n" % RulesChecks.passive_score(pc, Srd.SKILLS[sk], sk) if sk == "perception" else "\n"
	out += "\n[b]当前效果[/b]\n"
	if pc.modifiers.is_empty():
		out += "  ——\n"
	for m in pc.modifiers:
		out += "  %s：%s %s（%s%s）\n" % [m.get("label", Zh.mod_key(str(m.key))), Zh.mod_key(str(m.key)), Zh.mod_amount(m), Zh.duration(str(m.get("duration", "permanent"))), ("，剩 %d 次" % int(m.uses)) if m.has("uses") else ""]
	out += "\n[b]道德[/b]\n  %s —— 道路：%s（善恶 %d，秩序 %d）\n" % [s.alignment_name(), Zh.path(Morality.path_name(int(s.alignment.good_evil))), s.alignment.good_evil, s.alignment.law_chaos]
	for f in s.reputation:
		var rep := int(s.reputation[f])
		out += "  %s：%d（%s，魅力 %s）\n" % [s.pack.faction(f).get("name", f), rep, Morality.rep_tier(rep), Srd.fmt_mod(Morality.rep_bonus(rep))]
	if not s.exclusive.is_empty():
		out += "  已做出的抉择：%d 处\n" % s.exclusive.size()
	out += "\n[b]队伍[/b]\n"
	for c in s.companions():
		out += "  %s —— 生命值 %d/%d，模式：%s，好感 %d（%s）\n" % [c.name, c.hp, c.max_hp, Zh.mode(str(s.companion_modes.get(c.id, "follow"))), int(s.relationships.get(c.id, 0)), Journal.tier_of(s, c.id)]
	var others := s.relationships.keys().filter(func(k): return not (k in s.party_ids))
	if not others.is_empty():
		out += "\n[b]好感[/b]\n"
		for k in others:
			out += "  %s：%d\n" % [s.pack.character(k).get("name", k), s.relationships[k]]
	out += "\n[b]日志[/b]\n"
	for j in s.journal.slice(maxi(0, s.journal.size() - 12)):
		out += "  · %s\n" % j
	return out
