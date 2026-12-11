class_name AudioPanel
extends PanelContainer
## Audio settings: music and sound-effect volume, mute, and what is playing now (placeholder
## tracks are marked). Values live in AudioBus and persist to user://audio_settings.cfg.

signal closed

var _music: HSlider
var _sfx: HSlider
var _mute: CheckBox
var _music_value: Label
var _sfx_value: Label
var _now: Label


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(560, 0)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	add_theme_stylebox_override("panel", UiKit.style(Color("#2b1d38f2"), 14, Color("#4a3560"), 20))
	var v := UiKit.vbox(14)
	add_child(v)
	var top := UiKit.hbox()
	var t := UiKit.label("音频设置", 24, UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UiKit.button("关闭", close, 90))
	v.add_child(top)
	_music = _slider()
	_music_value = UiKit.label("", 16, UiKit.MUTED)
	v.add_child(_row("音乐", _music, _music_value))
	_sfx = _slider()
	_sfx_value = UiKit.label("", 16, UiKit.MUTED)
	v.add_child(_row("音效", _sfx, _sfx_value))
	_mute = CheckBox.new()
	_mute.text = "静音"
	_mute.add_theme_font_size_override("font_size", 18)
	v.add_child(_mute)
	_now = UiKit.label("", 14, UiKit.MUTED, true)
	v.add_child(_now)
	v.add_child(UiKit.label("尚未完成的曲目会以程序生成的占位音播放。", 13, UiKit.MUTED, true))
	v.add_child(UiKit.button("试听音效", func(): UiKit.ui_sfx("dice"), 140))
	_music.value_changed.connect(_on_setting.bind("music"))
	_sfx.value_changed.connect(_on_setting.bind("sfx"))
	_mute.toggled.connect(func(on: bool): _on_setting(1.0 if on else 0.0, "mute"))


func _on_setting(x: float, what: String) -> void:
	var bus := _bus()
	if bus != null:
		match what:
			"music":
				bus.set_music_volume(x / 100.0)
			"sfx":
				bus.set_sfx_volume(x / 100.0)
			"mute":
				bus.set_muted(x > 0.5)
	_sync_labels()


func _slider() -> HSlider:
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.custom_minimum_size = Vector2(300, 32)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_ALL
	return s


func _row(caption: String, field: Control, value: Label) -> HBoxContainer:
	var h := UiKit.hbox(12)
	var l := UiKit.label(caption, 18, UiKit.TEXT)
	l.custom_minimum_size.x = 64
	h.add_child(l)
	h.add_child(field)
	value.custom_minimum_size.x = 56
	h.add_child(value)
	return h


func _bus() -> Node:
	return get_tree().root.get_node_or_null("AudioBus") if is_inside_tree() else null  # zh-ok: autoload name


func open() -> void:
	visible = true
	var bus := _bus()
	if bus != null:
		_music.set_value_no_signal(roundf(bus.music_volume * 100.0))
		_sfx.set_value_no_signal(roundf(bus.sfx_volume * 100.0))
		_mute.set_pressed_no_signal(bus.muted)
	_sync_labels()
	UiKit.focus_later(_music)


func close() -> void:
	visible = false
	closed.emit()


func _sync_labels() -> void:
	_music_value.text = "%d%%" % int(_music.value)
	_sfx_value.text = "%d%%" % int(_sfx.value)
	_music.editable = not _mute.button_pressed
	_sfx.editable = not _mute.button_pressed
	var bus := _bus()
	_now.text = "正在播放　" + (bus.now_playing() if bus != null else "当前没有播放")
