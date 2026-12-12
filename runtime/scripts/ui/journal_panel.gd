class_name JournalPanel
extends PanelContainer
## Journal / codex with six tabs (data from Journal and GameState):
##   任务: the current chapter's quests with steps, active first.
##   故事书: what the player has done, threads not yet triggered (as non-spoiler hints), threads
##          missed, how much of the chapter was read, and pages of earlier chapters.
##   对话: dialogue history (lines, the player's choices, roll and outcome text), newest at the bottom.
##   关系: companions and NPCs (affinity, bond lines in the character's own voice), faction standing.
##   善恶: the good/evil meter with alignment, tendency and recent deeds.
##   结局: endings gallery across every chapter of the chain; unreached endings stay hidden.
## One scrolling column of cards, so it reads the same on a phone held upright.

const TABS := [["quests", "任务"], ["story", "故事书"], ["log", "对话"], ["bonds", "关系"], ["moral", "善恶"], ["endings", "结局"]]
const STATUS := {"active": ["进行中", UiKit.ACCENT_2], "done": ["已完成", UiKit.HEROIC], "failed": ["已失败", UiKit.EVIL]}
const PATH := {"hero": "英雄线", "villain": "恶徒线"}
const COMPACT_W := 900.0

var state: GameState
var tab := "quests"
var compact := false
var _tab_buttons := {}
var _scroll: ScrollContainer
var _body: VBoxContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 60
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	var t := UiKit.label("日志", 24, UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UiKit.button("关闭", func(): visible = false, 90))
	v.add_child(top)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	for pair in TABS:
		var key: String = pair[0]
		var b := UiKit.button(pair[1], func(): show_tab(key), 88)
		b.toggle_mode = true
		_tab_buttons[key] = b
		tabs.add_child(b)
	v.add_child(tabs)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	_body = UiKit.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()


func _fit_viewport() -> void:
	set_compact(get_viewport().get_visible_rect().size.x < COMPACT_W)


func open(p_state: GameState, p_tab: String = "") -> void:
	state = p_state
	if p_tab != "":
		tab = p_tab
	visible = true
	refresh()


func show_tab(key: String) -> void:
	tab = key
	refresh()


## Narrow screens: thin margins, narrower tabs, smaller portraits.
func set_compact(on: bool) -> void:
	if compact == on:
		return
	compact = on
	offset_left = 8 if on else 60
	offset_right = -8 if on else -60
	offset_bottom = -8 if on else -40
	for k in _tab_buttons:
		_tab_buttons[k].custom_minimum_size.x = 64 if on else 88
	if visible:
		refresh()


func refresh() -> void:
	for k in _tab_buttons:
		_tab_buttons[k].button_pressed = k == tab
	UiKit.clear(_body)
	if state == null:
		return
	match tab:
		"story": _fill_story()
		"log": _fill_log()
		"bonds": _fill_bonds()
		"moral": _fill_moral()
		"endings": _fill_endings()
		_: _fill_quests()
	_scroll.scroll_vertical = 0
	if tab == "log":
		_scroll_to_end.call_deferred()


## The newest line sits at the bottom of the log; the scroll range is known after one layout pass.
func _scroll_to_end() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


# --- building blocks ---------------------------------------------------------------------

func _card(border: Color = Color("#4a3560")) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 10, border, 10 if compact else 14))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UiKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(v)
	_body.add_child(p)
	return v


func _rich(text: String) -> RichTextLabel:
	var r := UiKit.rich()
	r.text = text
	return r


func _heading(text: String) -> void:
	_body.add_child(UiKit.label(text, 20, UiKit.ACCENT))


func _empty(text: String) -> void:
	_body.add_child(UiKit.label(text, 16, UiKit.MUTED, true))


static func _hex(c: Color) -> String:
	return c.to_html(false)


# --- tabs ----------------------------------------------------------------------------------

func _fill_quests() -> void:
	var ch := Journal.chapter(state)
	_heading(str(ch.get("title", state.pack.title)))
	var qs := Journal.quests(state)
	for q in qs:
		var st: Array = STATUS.get(q.status, STATUS.active)
		var v := _card(st[1] if q.status == "active" else Color("#4a3560"))
		v.add_child(_rich("[b]%s[/b]  [color=#%s][font_size=14]%s[/font_size][/color]" % [q.title, _hex(st[1]), st[0]]))
		if q.summary != "":
			v.add_child(UiKit.label(q.summary, 15, UiKit.MUTED, true))
		for s in q.steps:
			v.add_child(_rich(("[color=#%s]● [/color][color=#%s]%s[/color]" % [_hex(UiKit.HEROIC), _hex(UiKit.MUTED), s.text]) if s.done
				else "[color=#%s]○ [/color]%s" % [_hex(UiKit.ACCENT_2), s.text]))


func _fill_bonds() -> void:
	var list := Journal.bonds(state)
	_heading("同伴与旧识")
	if list.is_empty():
		_empty("还没有人和你走得这么近。")
	for b in list:
		var v := _card(UiKit.ACCENT if b.in_party else Color("#4a3560"))
		var row := UiKit.hbox(12)
		v.add_child(row)
		var side := 56 if compact else 72
		row.add_child(UiKit.portrait(state.pack, b.id, Vector2(side, side)))
		var info := UiKit.vbox(4)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UiKit.label(b.name, 20, UiKit.TEXT))
		var tags := "好感 %s · %s" % [Srd.fmt_mod(b.affinity), b.tier]
		if b.in_party:
			tags += " · 同行中"
		info.add_child(UiKit.label(tags, 15, UiKit.ACCENT_2))
		for l in b.lines:
			var head: String = l.kind_name if l.title == "" else "%s · %s" % [l.kind_name, l.title]
			v.add_child(_rich("[color=#%s][font_size=14]%s[/font_size][/color]\n[i]%s[/i]" % [_hex(UiKit.ACCENT), head, l.line]))
	var fs := Journal.factions(state)
	if fs.is_empty():
		return
	_heading("势力声望")
	for f in fs:
		var v := _card()
		var c: Color = UiKit.HEROIC if f.value >= 20 else (UiKit.EVIL if f.value <= -20 else UiKit.TEXT)
		v.add_child(_rich("[b]%s[/b]  [color=#%s]%s（%s）[/color]" % [f.name, _hex(c), f.tier, Srd.fmt_mod(f.value)]))
		if f.description != "":
			v.add_child(UiKit.label(f.description, 15, UiKit.MUTED, true))


func _fill_moral() -> void:
	var m := Journal.moral(state)
	_heading("善恶")
	var v := _card()
	v.add_child(_rich("[b]%s[/b]  善恶值 %s · 倾向：%s" % [m.alignment, Srd.fmt_mod(m.value), m.tendency]))
	v.add_child(_meter(m.value))
	var ends := UiKit.hbox()
	ends.add_child(UiKit.label("恶", 15, UiKit.EVIL))
	var mid := UiKit.label("≥+%d 善良，≤-%d 邪恶" % [Morality.ALIGN_THRESHOLD, Morality.ALIGN_THRESHOLD], 13, UiKit.MUTED)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ends.add_child(mid)
	ends.add_child(UiKit.label("善", 15, UiKit.HEROIC))
	v.add_child(ends)
	_heading("最近的抉择")
	if m.deeds.is_empty():
		_empty("你还没有做过让良心动摇的事。")
	for d in m.deeds:
		var good: bool = int(d.delta) > 0
		var dv := _card(UiKit.HEROIC if good else UiKit.EVIL)
		var where := str(state.pack.chapter(str(d.get("chapter", ""))).get("title", ""))
		dv.add_child(_rich("[color=#%s][b]%s[/b][/color]  %s" % [_hex(UiKit.HEROIC if good else UiKit.EVIL), Srd.fmt_mod(int(d.delta)), d.text]))
		if where != "":
			dv.add_child(UiKit.label(where, 13, UiKit.MUTED))


func _meter(value: int) -> Control:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 22)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.draw.connect(func():
		var w := bar.size.x
		var h := bar.size.y
		var steps := 24
		for i in steps:
			var t := float(i) / steps
			bar.draw_rect(Rect2(w * t, 4, w / steps + 1, h - 8), UiKit.EVIL.lerp(UiKit.HEROIC, t))
		for th in [-Morality.ALIGN_THRESHOLD, Morality.ALIGN_THRESHOLD]:
			bar.draw_rect(Rect2(w * Journal.meter(th) - 1, 2, 2, h - 4), Color("#ffffff80"))
		var x := w * Journal.meter(value)
		bar.draw_rect(Rect2(x - 4, 0, 8, h), UiKit.TEXT)
		bar.draw_rect(Rect2(x - 2, 2, 4, h - 4), UiKit.BG))
	return bar


func _fill_endings() -> void:
	_heading("结局图鉴")
	var rows := Journal.endings(state)
	if rows.is_empty():
		_empty("这本内容包没有登记结局。")
	for r in rows:
		var v := _card(UiKit.ACCENT if r.reached != "" else Color("#4a3560"))
		var got: int = r.entries.filter(func(e): return e.reached).size()
		v.add_child(_rich("[b]%s[/b]  [color=#%s][font_size=14]%s[/font_size][/color]" % [r.title, _hex(UiKit.MUTED),
			("已解锁 %d/%d" % [got, r.entries.size()]) if not r.entries.is_empty() else ("已完结" if r.reached != "" else "未完结")]))
		for e in r.entries:
			var path := str(PATH.get(e.path, ""))
			var tag := ("[color=#%s][font_size=13]%s[/font_size][/color] " % [_hex(UiKit.HEROIC if e.path == "hero" else UiKit.EVIL), path]) if path != "" else ""
			if e.reached:
				v.add_child(_rich("%s[b][color=#%s]%s[/color][/b]%s" % [tag, _hex(UiKit.ACCENT), e.title, ("\n[i]%s[/i]" % e.line) if e.line != "" else ""]))
			else:
				v.add_child(_rich("%s[color=#%s]？？？[/color]" % [tag, _hex(UiKit.MUTED)]))


func _fill_story() -> void:
	var sb := Journal.storybook(state)
	_heading(sb.title)
	var cov: Dictionary = sb.coverage
	if int(cov.scenes_total) > 0:
		_body.add_child(UiKit.label("这一章你走过 %d / %d 处场景。" % [cov.scenes_seen, cov.scenes_total], 15, UiKit.MUTED, true))
	var v := _card(UiKit.HEROIC)
	v.add_child(UiKit.label("你做过的事", 18, UiKit.HEROIC))
	if sb.done.is_empty():
		v.add_child(UiKit.label("这一章的故事才刚开始。", 15, UiKit.MUTED, true))
	for d in sb.done:
		v.add_child(_rich("[color=#%s]● [/color]%s" % [_hex(UiKit.HEROIC), d.text]))
	if not sb.ended:
		var o := _card(UiKit.ACCENT_2)
		o.add_child(UiKit.label("尚未触发的线索", 18, UiKit.ACCENT_2))
		for t in sb.open:
			o.add_child(_rich("[color=#%s][font_size=14]%s[/font_size][/color]\n%s" % [_hex(UiKit.ACCENT_2), t.label, t.hint]))
		var tail: Array = []
		if int(sb.hidden) > 0:
			tail.append("还有 %d 条线索尚未浮现。" % sb.hidden)
		if int(cov.forks) > 0:
			tail.append("有 %d 处路口，你只走过其中一边。" % cov.forks)
		if sb.open.is_empty() and tail.is_empty():
			tail.append("眼下没有悬着的线索。")
		o.add_child(UiKit.label("\n".join(tail), 15, UiKit.MUTED, true))
	if not sb.missed.is_empty():
		var m := _card()
		m.add_child(UiKit.label("错过的", 18, UiKit.MUTED))
		for t in sb.missed:
			m.add_child(_rich("[color=#%s][font_size=14]%s[/font_size][/color]%s" % [_hex(UiKit.MUTED), t.label,
				("\n[color=#%s]%s[/color]" % [_hex(UiKit.MUTED), t.hint]) if t.hint != "" else ""]))
	if sb.archive.is_empty():
		return
	_heading("前几章")
	for i in range(sb.archive.size() - 1, -1, -1):
		var p: Dictionary = sb.archive[i]
		var a := _card()
		a.add_child(_rich("[b]%s[/b]%s" % [str(p.get("title", "")),
			("  [color=#%s][font_size=14]%s[/font_size][/color]" % [_hex(UiKit.ACCENT), str(p.ending)]) if str(p.get("ending", "")) != "" else ""]))
		for t in p.get("done", []):
			a.add_child(_rich("[color=#%s]● [/color][color=#%s]%s[/color]" % [_hex(UiKit.HEROIC), _hex(UiKit.MUTED), str(t)]))
		if int(p.get("missed", 0)) > 0:
			a.add_child(UiKit.label("那一章还有 %d 条线索没有走到。" % int(p.missed), 14, UiKit.MUTED, true))


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


func _fill_log() -> void:
	var entries: Array = state.dialogue_log
	if entries.is_empty():
		_heading("对话记录")
		_empty("还没有人和你说过话。")
		return
	var chapter := ""
	var r: RichTextLabel = null
	for e in entries:
		var ch := str(e.get("chapter", ""))
		if r == null or ch != chapter:
			chapter = ch
			_heading(str(state.pack.chapter(ch).get("title", "对话记录")) if ch != "" else "对话记录")
			r = UiKit.rich()
			_body.add_child(r)
		else:
			r.append_text("\n\n")
		var text := str(e.get("text", ""))
		match str(e.get("kind", "line")):
			"choice":
				r.append_text("[color=#%s]【你】%s[/color]" % [_hex(UiKit.ACCENT), _esc(text)])
			"result":
				r.append_text("[color=#%s][i]%s[/i][/color]" % [_hex(UiKit.MUTED), _esc(text)])
			_:
				var who := str(e.get("who", ""))
				r.append_text(("[color=#%s][b]%s[/b][/color]\n" % [_hex(UiKit.ACCENT_2), who] if who != "" else "") + text)
