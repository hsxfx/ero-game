class_name SettingsPanel
extends PanelContainer
## Settings screen (设置): difficulty, text speed, auto-advance, font size, skip-read-text and
## audio. Reading preferences live in the `Settings` autoload, audio in `AudioBus`; difficulty
## sets the default for new games and, during a run, changes that run (Game.set_difficulty).
## Rebuilt on every open at the current UI scale so it stays readable on phones: it fills the
## width in portrait, scrolls when taller than the screen, and option rows wrap.

signal closed

const PREVIEW := "旅店的炉火噼啪作响，琥珀色的光映在木杯边缘。她抬起眼，似乎在等你先开口。"

## While visible, the panel opens below this bar (the in-game top bar grows on narrow screens).
var top_bar: Control
var _box: VBoxContainer
var _scroll: ScrollContainer
var _k := 1.0
var _preview: RichTextLabel
var _preview_shown := 0.0
var _music: HSlider
var _sfx: HSlider
var _mute: CheckBox
var _music_value: Label
var _sfx_value: Label
var _now: Label
var _diff_note: Label


func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.style(Color("#2b1d38f2"), 14, Color("#4a3560"), 20))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	UiKit.drag_scroll(_scroll)
	_box = UiKit.vbox(14)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_box)


func _st() -> Node:
	return get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null  # zh-ok: autoload name


func _bus() -> Node:
	return get_tree().root.get_node_or_null("AudioBus") if is_inside_tree() else null  # zh-ok: autoload name


func _game() -> Node:
	return get_tree().root.get_node_or_null("Game") if is_inside_tree() else null  # zh-ok: autoload name


func _px(base: int) -> int:
	return roundi(base * _k)


func open() -> void:
	visible = true
	_k = UiKit.text_scale(self)
	_layout()
	_build()
	_preview_shown = 0.0
	UiKit.focus_later(_box.get_child(0).get_child(1) as Button)


func close() -> void:
	visible = false
	closed.emit()


## Centered card on landscape; near full screen on portrait or compact UI.
func _layout() -> void:
	var parent := get_parent() as Control
	var vp := parent.size if parent != null else get_viewport().get_visible_rect().size
	var top := 0.0
	if top_bar != null and top_bar.visible:
		top = top_bar.position.y + top_bar.size.y + 6.0
	var room := Vector2(vp.x, vp.y - top)
	var narrow := vp.y > vp.x or _k > 1.0
	var w := room.x - 16.0 if narrow else minf(720.0, room.x - 32.0)
	var h := room.y - 16.0 if narrow else minf(640.0, room.y - 24.0)
	_scroll.custom_minimum_size = Vector2(w - 40.0, h - 40.0)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2((vp.x - w) / 2.0, top + (room.y - h) / 2.0)
	size = Vector2(w, h)


func _build() -> void:
	UiKit.clear(_box)
	var st := _st()
	var top := UiKit.hbox()
	var t := UiKit.label("设置", _px(26), UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(_btn("关闭", close))
	_box.add_child(top)
	if st == null:
		_box.add_child(UiKit.label("设置服务不可用。", _px(16), UiKit.MUTED))
		return
	var game := _game()
	var cur: String = game.state.difficulty if game != null and game.state != null else st.difficulty
	_section("难度")
	_choices(Difficulty.IDS, Difficulty.NAMES, cur, func(id):
		st.set_value("difficulty", id)
		if game != null and game.state != null:
			game.set_difficulty(id)
		_diff_note.text = _diff_text(id))
	_diff_note = _note(_diff_text(cur))
	_section("文本速度")
	_choices(st.TEXT_SPEED_IDS, st.TEXT_SPEED_NAMES, st.text_speed, func(id):
		st.set_value("text_speed", id)
		_preview_shown = 0.0)
	_preview = UiKit.rich()
	_preview.text = PREVIEW
	_box.add_child(_preview)
	_note("点击对话框可立即显示整段文字。")
	_section("自动推进")
	_toggle("开启自动推进", st.auto_advance, func(on): st.set_value("auto_advance", on))
	_choices(st.AUTO_DELAY_IDS, st.AUTO_DELAY_NAMES, st.auto_delay, func(id): st.set_value("auto_delay", id), "停顿")
	_note("只会自动选择唯一的“继续”；检定、道德抉择、战斗与亲密场景始终等你操作。")
	_section("字号")
	_choices(st.FONT_SCALE_IDS, st.FONT_SCALE_NAMES, st.font_size, func(id):
		st.set_value("font_size", id)
		_sync_preview_font())
	_section("跳过已读文本")
	_toggle("已读过的段落直接显示并快速推进", st.skip_read, func(on): st.set_value("skip_read", on))
	_note("已读记录跨存档保存在本机；未读内容、选择与检定不会被跳过。")
	_audio_section()
	_box.add_child(_btn("恢复默认", func():
		st.reset()
		var bus := _bus()
		if bus != null:
			bus.set_music_volume(0.8)
			bus.set_sfx_volume(0.8)
			bus.set_muted(false)
		if game != null and game.state != null:
			game.set_difficulty(st.difficulty)
		_build()))
	_sync_preview_font()


func _diff_text(id: String) -> String:
	var s: String = Difficulty.BLURBS[Difficulty.valid(id)]
	var game := _game()
	if game != null and game.state != null:
		s += "（对当前冒险立即生效，并作为新游戏的默认难度）"
	return s


func _section(caption: String) -> void:
	var l := UiKit.label(caption, _px(19), UiKit.ACCENT_2)
	_box.add_child(l)


func _note(text: String) -> Label:
	var l := UiKit.label(text, _px(14), UiKit.MUTED, true)
	_box.add_child(l)
	return l


func _btn(text: String, cb: Callable) -> Button:
	var b := UiKit.button(text, cb)
	b.add_theme_font_size_override("font_size", _px(18))
	b.custom_minimum_size = Vector2(_px(84), maxi(_px(40), UiKit.tap_h()))
	return b


## A wrapping row of toggle buttons; exactly one is pressed.
func _choices(ids: Array, names: Dictionary, current: String, on_pick: Callable, caption := "") -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", _px(8))
	row.add_theme_constant_override("v_separation", _px(8))
	if caption != "":
		var l := UiKit.label(caption, _px(16), UiKit.TEXT)
		l.custom_minimum_size.y = maxi(_px(40), UiKit.tap_h())
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
	var group := ButtonGroup.new()
	for id in ids:
		var b := _btn(str(names[id]), func(): on_pick.call(id))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = id == current
		b.set_meta("option", id)
		row.add_child(b)
	_box.add_child(row)


func _toggle(text: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_size_override("font_size", _px(18))
	c.custom_minimum_size.y = UiKit.tap_h()
	c.toggled.connect(cb)
	_box.add_child(c)
	return c


func _sync_preview_font() -> void:
	var st := _st()
	if _preview != null and st != null:
		UiKit.rich_font_size(_preview, roundi(18 * st.font_scale() * _k))
		_preview_shown = 0.0


func _process(delta: float) -> void:
	if not visible or _preview == null:
		return
	var st := _st()
	if st == null:
		return
	var cps: float = st.chars_per_second()
	var total := _preview.get_total_character_count()
	if cps <= 0.0:
		_preview.visible_characters = -1
		return
	_preview_shown += delta * cps
	# Hold the full line for a moment, then replay so the speed can be compared.
	if _preview_shown > total + cps * 1.5:
		_preview_shown = 0.0
	_preview.visible_characters = mini(int(_preview_shown), total)


# --- audio -------------------------------------------------------------------------------------

func _audio_section() -> void:
	_section("音频")
	var bus := _bus()
	_music = _slider()
	_music_value = UiKit.label("", _px(16), UiKit.MUTED)
	_box.add_child(_row("音乐", _music, _music_value))
	_sfx = _slider()
	_sfx_value = UiKit.label("", _px(16), UiKit.MUTED)
	_box.add_child(_row("音效", _sfx, _sfx_value))
	_mute = _toggle("静音", false, func(on: bool): _on_audio(1.0 if on else 0.0, "mute"))
	if bus != null:
		_music.set_value_no_signal(roundf(bus.music_volume * 100.0))
		_sfx.set_value_no_signal(roundf(bus.sfx_volume * 100.0))
		_mute.set_pressed_no_signal(bus.muted)
	_music.value_changed.connect(_on_audio.bind("music"))
	_sfx.value_changed.connect(_on_audio.bind("sfx"))
	_now = _note("")
	_note("尚未完成的曲目会以程序生成的占位音播放。")
	_box.add_child(_btn("试听音效", func(): UiKit.ui_sfx("dice")))
	_sync_audio()


func _on_audio(x: float, what: String) -> void:
	var bus := _bus()
	if bus != null:
		match what:
			"music":
				bus.set_music_volume(x / 100.0)
			"sfx":
				bus.set_sfx_volume(x / 100.0)
			"mute":
				bus.set_muted(x > 0.5)
	_sync_audio()


func _slider() -> HSlider:
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.custom_minimum_size = Vector2(_px(160), maxi(_px(32), UiKit.tap_h(32)))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_ALL
	return s


func _row(caption: String, field: Control, value: Label) -> HBoxContainer:
	var h := UiKit.hbox(12)
	var l := UiKit.label(caption, _px(18), UiKit.TEXT)
	l.custom_minimum_size.x = _px(56)
	h.add_child(l)
	h.add_child(field)
	value.custom_minimum_size.x = _px(56)
	h.add_child(value)
	return h


func _sync_audio() -> void:
	_music_value.text = "%d%%" % int(_music.value)
	_sfx_value.text = "%d%%" % int(_sfx.value)
	_music.editable = not _mute.button_pressed
	_sfx.editable = not _mute.button_pressed
	var bus := _bus()
	_now.text = "正在播放　" + (bus.now_playing() if bus != null else "当前没有播放")
