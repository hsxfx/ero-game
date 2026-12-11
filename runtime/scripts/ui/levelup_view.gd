class_name LevelUpView
extends VBoxContainer
## 升级 tab of the character sheet: answers pending level-up choices for any party member.
##   - Choose-one sets: every option is shown; options of the other tendency stay visible but locked,
##     with the reason, so the player sees what the good / evil track would have offered.
##   - Ability bump (+2 / +1+1, max 20) or a feat at the ASI levels.
##   - Preview of the next level of the class that receives level-ups, per tendency.

## Emitted after a choice is answered (the sheet updates its 升级 tab count).
signal answered

var state: GameState
var ui_scale := 1.0
var member_id := ""
var asi_mode := "asi"
var bumps := {}
var note := ""


func _fs(base: int) -> int:
	return roundi(base * ui_scale)


func _button(text: String, cb: Callable, min_w: int = 110) -> Button:
	var b := UiKit.button(text, cb)
	b.add_theme_font_size_override("font_size", _fs(18))
	var w := min_w if ui_scale > 1.0 else roundi(min_w * ui_scale)
	b.custom_minimum_size = Vector2(w, roundi(UiKit.tap_h(40) * ui_scale))
	return b


func _label(text: String, size: int = 17, color: Color = UiKit.TEXT) -> Label:
	return UiKit.label(text, _fs(size), color, true)


func _rich(text: String, size: int = 17) -> RichTextLabel:
	var r := UiKit.rich()
	UiKit.rich_font_size(r, _fs(size))
	r.text = text
	return r


func _card(accent: Color) -> Array:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 10, accent, roundi(10 * ui_scale)))
	var v := UiKit.vbox(roundi(6 * ui_scale))
	panel.add_child(v)
	return [panel, v]


func members() -> Array:
	return state.party().filter(func(c): return c != null and not c.class_levels.is_empty())


func member() -> Creature:
	for c in members():
		if c.id == member_id:
			return c
	var list := members()
	for c in list:
		if ClassSystem.pending_count(state, c) > 0:
			member_id = c.id
			return c
	if list.is_empty():
		return null
	member_id = list[0].id
	return list[0]


func select(cid: String) -> void:
	member_id = cid
	note = ""
	bumps = {}
	asi_mode = "asi"
	refresh()


func refresh() -> void:
	UiKit.clear(self)
	add_theme_constant_override("separation", roundi(10 * ui_scale))
	if state == null:
		return
	if note != "":
		add_child(_label(note, 18, UiKit.ACCENT_2))
	var c := member()
	if c == null:
		add_child(_label("队伍里没有可以升级的职业角色。", 18, UiKit.MUTED))
		return
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", roundi(8 * ui_scale))
	row.add_theme_constant_override("v_separation", roundi(6 * ui_scale))
	for m in members():
		var n := ClassSystem.pending_count(state, m)
		var b := _button("%s%s" % [m.name.split(" ")[0], ("（%d）" % n) if n > 0 else ""], func(): select(m.id), 96)
		b.toggle_mode = true
		b.button_pressed = m.id == c.id
		row.add_child(b)
	add_child(row)
	var track := ClassSystem.tendency(state, c)
	var tname := Zh.track(track)
	if track != "neutral" and c.current_class != "":
		tname += "·" + ClassSystem.track_name(state, c.current_class, track)
	add_child(_rich("[color=#f0b8d0]%s[/color]  %d 级 · %s · 倾向：[color=%s]%s[/color]" % [c.name, c.level, ClassSystem.levels_text(state, c), SheetPanel._track_color(track), tname], 19))
	add_child(_label("每个职业等级的进阶从 2–3 项中选 1 项（另一倾向的选项会显示为锁定）；第 %s 级可以提升属性或改选专长。选过的技能永久保留，转职、兼修、倾向反转都不会遗忘。" % "、".join(ClassSystem.asi_levels().map(func(x): return str(int(x)))), 16, UiKit.MUTED))
	var others := members().filter(func(m): return m != state.pc() and ClassSystem.pending_count(state, m) > 0)
	if not others.is_empty():
		add_child(_button("同伴按推荐完成选择（%d 人）" % others.size(), _auto_companions, 200))
	var picks := ClassSystem.pending_picks(state, c)
	var asi := ClassSystem.pending_asi(c)
	if not picks.is_empty():
		_pick_block(c, picks[0], picks.size() + asi.size())
	elif not asi.is_empty():
		_asi_block(c, int(asi[0]), asi.size())
	else:
		add_child(_label("暂无待选的升级选择。", 18, UiKit.ACCENT_2))
	_preview_block(c)


func _pick_block(c: Creature, p: Dictionary, left: int) -> void:
	var n: int = p.available.size()
	add_child(_label("%s %d 级进阶：%s%s" % [ClassSystem.class_label(state, p["class"]), int(p.level), "二选一" if n == 2 else ("三选一" if n == 3 else "选择一项"), ("（还有 %d 项待选）" % (left - 1)) if left > 1 else ""], 21, UiKit.ACCENT))
	var rec := ClassSystem.recommended_pick(state, c, p) if c != state.pc() else ""
	for s in p.options:
		var why := ClassSystem.option_lock_reason(state, c, s)
		var st := str(s.get("track", "common"))
		var card := _card(Color(SheetPanel._track_color(st)) if why == "" else Color("#3a2e48"))
		var v: VBoxContainer = card[1]
		var tag := "通用" if st == "common" else ClassSystem.track_name(state, p["class"], st)
		v.add_child(_rich("[color=%s]%s[/color]  [color=#b9a7c4]%s%s[/color]" % [SheetPanel._track_color(st) if why == "" else "#6f6078", s.get("name", s.id), tag, "  · 推荐" if str(s.id) == rec else ""], 19))
		v.add_child(_label(str(s.get("description", "")), 16, UiKit.TEXT if why == "" else UiKit.GREY))
		if why == "":
			var key: String = p.key
			var sid := str(s.id)
			v.add_child(_button("选择「%s」" % s.get("name", sid), func(): _choose(c, key, sid), 160))
		else:
			v.add_child(_label(why, 15, UiKit.GREY))
		add_child(card[0])


func _choose(c: Creature, key: String, sid: String) -> void:
	var why := ClassSystem.choose_pick(state, c, key, sid)
	_note(why if why != "" else "%s 习得「%s」。" % [c.name, state.pack.class_skill(sid).get("name", sid)])
	refresh()


func _asi_block(c: Creature, lv: int, left: int) -> void:
	add_child(_label("%d 级：属性提升或专长%s" % [lv, ("（还有 %d 项待选）" % (left - 1)) if left > 1 else ""], 21, UiKit.ACCENT))
	var tabs := UiKit.hbox(roundi(8 * ui_scale))
	for pair in [["asi", "属性提升"], ["feat", "专长"]]:
		var mode: String = pair[0]
		var b := _button(pair[1], func(): asi_mode = mode; refresh(), 120)
		b.toggle_mode = true
		b.button_pressed = asi_mode == mode
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	add_child(tabs)
	if asi_mode == "feat":
		_feat_list(c, lv)
		return
	var spent := 0
	for a in bumps:
		spent += int(bumps[a])
	add_child(_label("分配 %d 点：一项 +2，或两项各 +1（上限 %d）。剩余 %d 点。体质调整值提高时，按当前等级补足生命值。" % [ClassSystem.ASI_POINTS, ClassSystem.ABILITY_MAX, ClassSystem.ASI_POINTS - spent], 16, UiKit.MUTED))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", roundi(8 * ui_scale))
	grid.add_theme_constant_override("v_separation", roundi(6 * ui_scale))
	for a in Srd.ABILITIES:
		var cur := int(c.abilities.get(a, 10))
		var add := int(bumps.get(a, 0))
		var name_l := _label("%s %d" % [Zh.ability(a), cur], 18)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_l)
		var minus := _button("−", func(): _bump(a, -1), 56)
		minus.disabled = add <= 0
		grid.add_child(minus)
		var val := _label(("→ %d" % (cur + add)) if add > 0 else "", 18, UiKit.HEROIC)
		val.custom_minimum_size.x = roundi(64 * ui_scale)
		grid.add_child(val)
		var plus := _button("+", func(): _bump(a, 1), 56)
		plus.disabled = spent >= ClassSystem.ASI_POINTS or add >= ClassSystem.ASI_POINTS or cur + add >= ClassSystem.ABILITY_MAX
		grid.add_child(plus)
	add_child(grid)
	var row := UiKit.hbox(roundi(8 * ui_scale))
	var ok := _button("确认提升", func(): _apply_asi(c, lv), 140)
	ok.disabled = ClassSystem.asi_problem(c, _clean(bumps)) != ""
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ok)
	var rec := _button("推荐分配", func(): bumps = ClassSystem.recommended_asi(state, c); refresh(), 120)
	rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rec)
	add_child(row)


static func _clean(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		if int(d[k]) > 0:
			out[k] = int(d[k])
	return out


func _bump(a: String, delta: int) -> void:
	bumps[a] = clampi(int(bumps.get(a, 0)) + delta, 0, ClassSystem.ASI_POINTS)
	refresh()


func _apply_asi(c: Creature, lv: int) -> void:
	var why := ClassSystem.apply_asi(state, c, lv, _clean(bumps))
	bumps = {}
	_note(why if why != "" else "%s 的属性提升完成。" % c.name)
	refresh()


func _feat_list(c: Creature, lv: int) -> void:
	add_child(_label("放弃本次属性提升，换取一项专长。专长同样永久保留。", 16, UiKit.MUTED))
	for ft in ClassSystem.feats():
		if str(ft.id) in c.learned_skills:
			continue
		var full := state.pack.class_skill(str(ft.id))
		var why := ClassSystem.option_lock_reason(state, c, full)
		var st := str(ft.get("track", "common"))
		var card := _card(Color(SheetPanel._track_color(st)) if why == "" else Color("#3a2e48"))
		var v: VBoxContainer = card[1]
		v.add_child(_rich("[color=%s]%s[/color]%s" % [SheetPanel._track_color(st) if why == "" else "#6f6078", ft.get("name", ft.id), ("  [color=#b9a7c4]%s专长[/color]" % Zh.track(st)) if st != "common" else ""], 19))
		v.add_child(_label(str(ft.get("description", "")), 16, UiKit.TEXT if why == "" else UiKit.GREY))
		if why == "":
			var fid := str(ft.id)
			v.add_child(_button("选择「%s」" % ft.get("name", fid), func(): _take_feat(c, lv, fid), 160))
		else:
			v.add_child(_label(why, 15, UiKit.GREY))
		add_child(card[0])


func _take_feat(c: Creature, lv: int, fid: String) -> void:
	var why := ClassSystem.take_feat(state, c, lv, fid)
	_note(why if why != "" else "%s 获得专长「%s」。" % [c.name, state.pack.class_skill(fid).get("name", fid)])
	refresh()


func _auto_companions() -> void:
	var n := 0
	for m in members():
		if m != state.pc():
			n += ClassSystem.auto_resolve(state, m)
	_note("同伴完成了 %d 项升级选择。" % n)
	refresh()


func _preview_block(c: Creature) -> void:
	if c.current_class == "":
		return
	var cid := c.current_class
	var lv := int(c.class_levels.get(cid, 0)) + 1
	var pv := ClassSystem.level_preview(state, cid, lv)
	var track := ClassSystem.tendency(state, c)
	var txt := "[color=#8fd3c7]下一级预览：%s %d 级（角色 %d 级）[/color]\n" % [ClassSystem.class_label(state, cid), lv, c.level + 1]
	var any := false
	for t in ["common", "good", "evil"]:
		var list: Array = pv[t]
		if list.is_empty():
			continue
		any = true
		var label: String = "通用" if t == "common" else "%s·%s" % [Zh.track(t), ClassSystem.track_name(state, cid, t)]
		var here: bool = t == "common" or t == track
		var names: Array = list.map(func(s): return "%s%s" % [s.get("name", s.id), "（进阶可选）" if s.get("pick", false) else ""])
		txt += "[color=%s]%s%s[/color]：%s\n" % [SheetPanel._track_color(t) if here else "#6f6078", label, "" if here else "（当前倾向不可得）", "、".join(names)]
	if not any:
		txt += "这一级只增加生命值。\n"
	if (c.level + 1) in ClassSystem.asi_levels().map(func(x): return int(x)):
		txt += "第 %d 级：属性提升或专长。\n" % (c.level + 1)
	var cdef := state.pack.class_def(cid)
	if not ClassSystem.class_allows(cdef, track):
		txt += "[color=#c04050]%s不接纳%s倾向：回到它接纳的倾向之前不会获得新技能。[/color]\n" % [cdef.get("name", cid), Zh.track(track)]
	add_child(_rich(txt, 17))


func _note(text: String) -> void:
	note = text
	answered.emit()
