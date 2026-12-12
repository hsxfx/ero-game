class_name CreationPanel
extends PanelContainer
## New-game character creation, one step per page so it fits a phone:
##   出身 → 职业 → 属性（购点）→ 名字与头像 → 确认.
## Emits `finished(choices)` (CharacterBuilder choices; {} keeps the pack's default PC) or `cancelled`.
## Rules text lives in data/creation.json; tooltips explain it on desktop, and tapping an ability
## shows the same text in the info box for touch screens.

signal finished(choices: Dictionary)
signal cancelled

const STEPS := [["origin", "出身"], ["class", "职业"], ["abilities", "属性"], ["identity", "名字与头像"], ["confirm", "确认"]]

var pack: ContentPack
var pc_id := ""
var choices := {}
var step := 0
## Overrides UiKit.text_scale when > 0 (tests).
var scale_override := 0.0
var _scale := 1.0
var _info := ""
var _title: Label
var _step_label: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _back: Button
var _next: Button
var _default: Button
var _hint: Label


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	_title = UiKit.label("创建角色", 26, UiKit.ACCENT)
	top.add_child(_title)
	_step_label = UiKit.label("", 18, UiKit.MUTED)
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_step_label)
	v.add_child(top)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = UiKit.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	v.add_child(_scroll)
	_hint = UiKit.label("", 16, UiKit.ACCENT, true)
	v.add_child(_hint)
	var nav := UiKit.hbox(10)
	_back = UiKit.button("取消", _go_back, 140)
	_default = UiKit.button("使用默认角色", func(): visible = false; finished.emit({}), 180)
	_next = UiKit.button("下一步", _go_next, 160)
	for b in [_back, _default, _next]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(b)
	v.add_child(nav)
	_apply_layout()


func _ready() -> void:
	get_viewport().size_changed.connect(func():
		var before := _scale
		_apply_layout()
		if visible and before != _scale:
			refresh())


func open(p_pack: ContentPack, p_pc_id: String) -> void:
	pack = p_pack
	pc_id = p_pc_id
	choices = CharacterBuilder.default_choices(pack, pc_id)
	step = 0
	_info = ""
	visible = true
	_apply_layout()
	refresh()


func _apply_layout() -> void:
	_scale = scale_override if scale_override > 0 else UiKit.text_scale(self)
	var compact := _scale > 1.0
	offset_left = 10 if compact else 80
	offset_right = -10 if compact else -80
	offset_top = 10 if compact else 40
	offset_bottom = -10 if compact else -30
	_title.add_theme_font_size_override("font_size", _fs(26))
	_step_label.add_theme_font_size_override("font_size", _fs(18))
	_hint.add_theme_font_size_override("font_size", _fs(16))
	for b in [_back, _default, _next]:
		_size(b, 140)


func _fs(base: int) -> int:
	return roundi(base * _scale)


func _size(b: Button, min_w: int) -> void:
	b.add_theme_font_size_override("font_size", _fs(18))
	# Compact widths stay unscaled: the portrait base is only 720 px wide, and rows expand to fill anyway.
	var w := min_w if _scale > 1.0 else roundi(min_w * _scale)
	b.custom_minimum_size = Vector2(w, roundi(44 * _scale))


func _label(text: String, size: int = 18, color: Color = UiKit.TEXT) -> Label:
	var l := UiKit.label(text, _fs(size), color, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _rich(bb: String) -> RichTextLabel:
	var r := UiKit.rich()
	UiKit.rich_font_size(r, _fs(18))
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.text = bb
	return r


func _button(text: String, cb: Callable, min_w: int = 120) -> Button:
	var b := UiKit.button(text, cb)
	_size(b, min_w)
	return b


func step_key() -> String:
	return STEPS[step][0]


func refresh() -> void:
	if pack == null:
		return
	UiKit.clear(_body)
	_step_label.text = "第 %d / %d 步 · %s" % [step + 1, STEPS.size(), STEPS[step][1]]
	match step_key():
		"origin": _build_origin()
		"class": _build_class()
		"abilities": _build_abilities()
		"identity": _build_identity()
		"confirm": _build_confirm()
	var block := step_block()
	_hint.text = block
	_back.text = "取消" if step == 0 else "上一步"
	_next.text = "开始冒险" if step == STEPS.size() - 1 else "下一步"
	_next.disabled = block != ""
	_default.visible = step == 0
	_scroll.scroll_vertical = 0


## Why the current step can't move on yet ("" = it can).
func step_block() -> String:
	match step_key():
		"abilities":
			var left := CharacterBuilder.points_left(choices.abilities)
			if left > 0:
				return "还有 %d 点没有分配。" % left
		"identity":
			var p := CharacterBuilder.problems(pack, choices)
			for msg in p:
				if str(msg).contains("名字"):
					return str(msg)
		"confirm":
			var p := CharacterBuilder.problems(pack, choices)
			if not p.is_empty():
				return "；".join(p)
	return ""


func _go_next() -> void:
	if step_block() != "":
		return
	if step == STEPS.size() - 1:
		visible = false
		finished.emit(choices.duplicate(true))
		return
	step += 1
	_info = ""
	refresh()


func _go_back() -> void:
	if step == 0:
		visible = false
		cancelled.emit()
		return
	step -= 1
	_info = ""
	refresh()


# --- 出身 ------------------------------------------------------------------------

func select_origin(oid: String) -> void:
	choices.origin = oid
	refresh()


func _build_origin() -> void:
	_body.add_child(_label("你的出身决定能力值加值和一项小天赋。两种出身外表都是人类。", 18, UiKit.MUTED))
	for o in CharacterBuilder.origins():
		var oid := str(o.id)
		var picked := str(choices.origin) == oid
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.style(Color("#33224a") if picked else Color("#241a32"), 12, UiKit.ACCENT if picked else Color("#4a3560"), roundi(14 * _scale)))
		var cv := UiKit.vbox(6)
		card.add_child(cv)
		var b := _button(("★ " if picked else "") + str(o.name), func(): select_origin(oid), 200)
		b.toggle_mode = true
		b.button_pressed = picked
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_child(b)
		cv.add_child(_label(str(o.summary), 17, UiKit.MUTED))
		cv.add_child(_rich("[color=#f0d070]%s[/color]\n[color=#8fd3c7]%s[/color]：%s" % [o.bonus_text, o.perk.name, o.perk.description]))
		if picked and o.get("extra_skill", false):
			var row := UiKit.hbox(8)
			row.add_child(_label("多才多艺的技能：", 17))
			var opt := OptionButton.new()
			opt.add_theme_font_size_override("font_size", _fs(18))
			opt.custom_minimum_size = Vector2(roundi(180 * _scale), roundi(44 * _scale))
			var skills: Array = CharacterBuilder.data().get("extra_skill_options", [])
			for i in skills.size():
				opt.add_item("%s（%s）" % [Zh.skill(skills[i]), Zh.ability(Srd.skill_ability(skills[i]))], i)
				if str(skills[i]) == str(choices.get("extra_skill", "")):
					opt.select(i)
			opt.item_selected.connect(func(i): choices.extra_skill = str(skills[i]))
			row.add_child(opt)
			cv.add_child(row)
		_body.add_child(card)


# --- 职业 ------------------------------------------------------------------------

func select_class(cid: String) -> void:
	if choices.abilities == CharacterBuilder.suggested(pack, str(choices["class"])):
		choices.abilities = CharacterBuilder.suggested(pack, cid)
	choices["class"] = cid
	refresh()


func _build_class() -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for cid in pack.classes:
		if pack.class_def(cid).get("start", {}).is_empty():
			continue
		var picked: bool = str(choices["class"]) == cid
		var id := str(cid)
		var b := _button(("★ " if picked else "") + str(pack.class_def(cid).get("name", cid)), func(): select_class(id), 130)
		b.toggle_mode = true
		b.button_pressed = picked
		flow.add_child(b)
	_body.add_child(flow)
	_body.add_child(_rich(class_text(str(choices["class"]))))


func class_text(cid: String) -> String:
	var c := pack.class_def(cid)
	var st: Dictionary = c.get("start", {})
	var arm: Dictionary = st.get("armor", {})
	var lines: Array = []
	lines.append("[b][color=#e86a92]%s[/color][/b]　%s" % [c.get("name", cid), c.get("description", "")])
	lines.append("[color=#8fd3c7]生命骰[/color] d%d：1 级生命值 = %d + 体质调整值，之后每级 +%d。" % [int(st.hit_die), int(st.hit_die), int(st.hit_die) / 2 + 1])
	lines.append("[color=#8fd3c7]主属性[/color] %s　[color=#8fd3c7]战斗职责[/color] %s" % ["、".join(st.get("primary", []).map(func(a): return Zh.ability(a))), Zh.role(str(st.get("role", "")))])
	lines.append("[color=#8fd3c7]豁免熟练[/color] %s" % "、".join(st.get("saves", []).map(func(a): return Zh.ability(a))))
	lines.append("[color=#8fd3c7]技能熟练[/color] %s" % "、".join(st.get("skills", []).map(func(s): return Zh.skill(s))))
	var dex_part := "" if int(arm.get("dex_cap", 99)) <= 0 else ("+ 敏捷调整值" if int(arm.get("dex_cap", 99)) >= 10 else "+ 敏捷调整值（最多 +%d）" % int(arm.dex_cap))
	lines.append("[color=#8fd3c7]护甲[/color] %s：护甲等级 %d %s%s" % [arm.get("name", ""), int(arm.get("base", 10)), dex_part, "，盾牌 +%d" % int(arm.shield) if int(arm.get("shield", 0)) > 0 else ""])
	var weps: Array = []
	for a in st.get("attacks", []):
		weps.append("%s（%s，%s伤害，%s）" % [a.name, a.damage, Zh.damage(str(a.damage_type)), Zh.ability(str(a.ability))])
	lines.append("[color=#8fd3c7]武器[/color] %s" % "、".join(weps))
	var sk: Array = []
	for s in CharacterBuilder.starting_skills(pack, cid):
		sk.append("「%s」%s" % [s.get("name", s.id), s.get("description", "")])
	if not sk.is_empty():
		lines.append("[color=#8fd3c7]1 级技能[/color]\n" + "\n".join(sk))
	lines.append("[color=#8fd3c7]倾向[/color]\n%s\n[color=#b9a7c4]%s[/color]" % [CharacterBuilder.tendency_hint(pack, cid), CharacterBuilder.data().get("tendency_rules", "")])
	return "\n".join(lines)


# --- 属性（购点） -------------------------------------------------------------------

func raise(a: String) -> void:
	if CharacterBuilder.can_raise(choices.abilities, a):
		choices.abilities[a] = int(choices.abilities[a]) + 1
		_info = _ability_info(a)
		refresh()


func lower(a: String) -> void:
	if CharacterBuilder.can_lower(choices.abilities, a):
		choices.abilities[a] = int(choices.abilities[a]) - 1
		_info = _ability_info(a)
		refresh()


func _ability_info(a: String) -> String:
	return str(CharacterBuilder.data().abilities.get(a, ""))


func _build_abilities() -> void:
	var pb: Dictionary = CharacterBuilder.data().point_buy
	var left := CharacterBuilder.points_left(choices.abilities)
	_body.add_child(_rich("[b]剩余点数 [color=%s]%d[/color] / %d[/b]　点能力名查看说明。" % ["#8fd3c7" if left == 0 else "#f0d070", left, int(pb.budget)]))
	var info := _rich(_info if _info != "" else str(pb.rules))
	info.tooltip_text = str(pb.rules)
	# Fixed height: swapping the rules text for a one-line ability note must not move the rows.
	info.fit_content = false
	info.scroll_active = true
	UiKit.drag_scroll(info)
	info.custom_minimum_size.y = roundi(_fs(18) * 7.5)
	_body.add_child(info)
	var bonus: Dictionary = CharacterBuilder.origin(str(choices.origin)).get("bonuses", {})
	var final := CharacterBuilder.final_abilities(choices.abilities, str(choices.origin))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", roundi(10 * _scale))
	grid.add_theme_constant_override("v_separation", roundi(8 * _scale))
	for a in CharacterBuilder.ABILITY_ORDER:
		var ab := str(a)
		var s := int(choices.abilities[ab])
		var name_b := _button(Zh.ability(ab), func(): _info = _ability_info(ab); refresh(), 110)
		name_b.flat = true
		name_b.tooltip_text = "%s\n\n%s" % [CharacterBuilder.data().abilities.get(ab, ""), pb.rules]
		grid.add_child(name_b)
		var minus := _button("−", func(): lower(ab), 56)
		minus.disabled = not CharacterBuilder.can_lower(choices.abilities, ab)
		minus.tooltip_text = "降到 %d：退回 %d 点" % [s - 1, CharacterBuilder.cost(s) - CharacterBuilder.cost(s - 1)] if not minus.disabled else "购点最低 %d" % int(pb.min)
		grid.add_child(minus)
		var val := UiKit.label(str(s), _fs(22), UiKit.TEXT)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val.custom_minimum_size.x = roundi(40 * _scale)
		val.tooltip_text = "购点花费 %d 点" % CharacterBuilder.cost(s)
		val.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(val)
		var plus := _button("+", func(): raise(ab), 56)
		plus.disabled = not CharacterBuilder.can_raise(choices.abilities, ab)
		plus.tooltip_text = ("升到 %d：花 %d 点" % [s + 1, CharacterBuilder.cost(s + 1) - CharacterBuilder.cost(s)]) if s < int(pb.max) else "购点最高 %d（出身加值另算）" % int(pb.max)
		grid.add_child(plus)
		var b := int(bonus.get(ab, 0))
		var res := UiKit.label("%s= %d（%s）" % [("出身 +%d " % b) if b > 0 else "", int(final[ab]), Srd.fmt_mod(Srd.ability_mod(int(final[ab])))], _fs(18), UiKit.HEROIC if b > 0 else UiKit.TEXT)
		res.tooltip_text = "最终值 = 购点值 + 出身加值；调整值 =（最终值 − 10）÷ 2 向下取整"
		res.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(res)
	_body.add_child(grid)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_child(_button("推荐分配（%s）" % pack.class_def(str(choices["class"])).get("name", ""), func(): choices.abilities = CharacterBuilder.suggested(pack, str(choices["class"])); refresh(), 200))
	row.add_child(_button("全部重置为 %d" % int(pb.min), func():
		for k in CharacterBuilder.ABILITY_ORDER:
			choices.abilities[k] = int(pb.min)
		refresh(), 180))
	_body.add_child(row)


# --- 名字与头像 ----------------------------------------------------------------------

func _build_identity() -> void:
	_body.add_child(_label("名字（最多 %d 个字）" % int(CharacterBuilder.data().get("name_max", 12)), 18))
	var le := LineEdit.new()
	le.text = str(choices.name)
	le.placeholder_text = "旅人"
	le.max_length = int(CharacterBuilder.data().get("name_max", 12))
	le.add_theme_font_size_override("font_size", _fs(22))
	le.custom_minimum_size.y = roundi(48 * _scale)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_changed.connect(func(t):
		choices.name = t
		var block := step_block()
		_hint.text = block
		_next.disabled = block != "")
	_body.add_child(le)
	_body.add_child(_label("头像", 18))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	var opts := CharacterBuilder.portrait_options(pack, pc_id)
	for i in opts.size():
		var sid := str(opts[i])
		var picked := str(choices.portrait) == sid
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = picked
		var side := roundi(130 * _scale)
		var rad := clampi(int(side * 0.14), 12, 24)
		var ring := UiKit.ACCENT if picked else UiKit.PORTRAIT_RING
		b.add_theme_stylebox_override("normal", UiKit.style(Color("#22182e"), rad, ring, 6))
		b.add_theme_stylebox_override("hover", UiKit.style(Color("#3a2850"), rad, UiKit.ACCENT, 6))
		b.add_theme_stylebox_override("pressed", UiKit.style(Color("#5a3d7a"), rad, UiKit.ACCENT, 6))
		var tex := UiKit.portrait_texture(pack, pc_id, maxi(side - 12, 48), sid)
		if tex != null:
			b.icon = tex
			b.expand_icon = true
		else:
			b.text = "头像 %d" % (i + 1)
		b.custom_minimum_size = Vector2.ONE * side
		b.tooltip_text = pack.art.label(sid)
		b.pressed.connect(func(): choices.portrait = sid; refresh())
		flow.add_child(b)
	_body.add_child(flow)


# --- 确认 ------------------------------------------------------------------------

func summary_text() -> String:
	var o := CharacterBuilder.origin(str(choices.origin))
	var c := pack.class_def(str(choices["class"]))
	var st: Dictionary = c.get("start", {})
	var b := CharacterBuilder.build(pack, pc_id, choices)
	var ab: Dictionary = b.abilities
	var lines: Array = []
	lines.append("[b][color=#e86a92]%s[/color][/b]　%s · %s　1 级" % [b.name, o.get("name", ""), c.get("name", "")])
	var abl: Array = []
	for a in CharacterBuilder.ABILITY_ORDER:
		abl.append("%s %d（%s）" % [Zh.ability(a), int(ab[a]), Srd.fmt_mod(Srd.ability_mod(int(ab[a])))])
	lines.append("　".join(abl.slice(0, 3)))
	lines.append("　".join(abl.slice(3)))
	lines.append("[color=#8fd3c7]生命值[/color] %d　[color=#8fd3c7]护甲等级[/color] %d（%s）" % [int(b.hp), int(b.ac), st.get("armor", {}).get("name", "")])
	lines.append("[color=#8fd3c7]豁免[/color] %s　[color=#8fd3c7]技能[/color] %s" % ["、".join(b.proficiencies.saves.map(func(x): return Zh.ability(x))), "、".join(b.proficiencies.skills.map(func(x): return Zh.skill(x)))])
	lines.append("[color=#8fd3c7]天赋[/color] %s：%s" % [o.perk.name, o.perk.description])
	var sk: Array = CharacterBuilder.starting_skills(pack, str(choices["class"])).map(func(s): return "「%s」" % s.get("name", s.id))
	if not sk.is_empty():
		lines.append("[color=#8fd3c7]1 级技能[/color] %s" % "".join(sk))
	lines.append("[color=#b9a7c4]%s[/color]" % CharacterBuilder.data().get("tendency_rules", ""))
	return "\n".join(lines)


func _build_confirm() -> void:
	var row: BoxContainer = UiKit.vbox(10) if _scale > 1.0 else UiKit.hbox(12)
	row.add_child(UiKit.portrait(pack, pc_id, Vector2.ONE * roundi(140 * _scale), str(choices.portrait)))
	var r := _rich(summary_text())
	row.add_child(r)
	_body.add_child(row)
