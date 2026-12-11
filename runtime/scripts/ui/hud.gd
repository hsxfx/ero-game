class_name Hud
extends PanelContainer
## Top bar: PC status, morality, party follow-mode toggles, and menu buttons.

signal open_sheet
signal open_wiki
signal save_pressed
signal load_pressed
signal sync_pressed
signal menu_pressed

var state: GameState
var _status: Label
var _party: HBoxContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = 8
	offset_right = -8
	offset_top = 8
	add_theme_stylebox_override("panel", UiKit.style(Color("#2b1d38e0"), 10, Color("#4a3560"), 8))
	var h := UiKit.hbox(12)
	add_child(h)
	_status = UiKit.label("", 15)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(_status)
	_party = UiKit.hbox(4)
	_party.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_party)
	for pair in [["Sheet", open_sheet], ["Rules", open_wiki], ["Save", save_pressed], ["Load", load_pressed], ["Sync", sync_pressed], ["Menu", menu_pressed]]:
		var sig: Signal = pair[1]
		h.add_child(UiKit.button(pair[0], func(): sig.emit(), 64))


func bind(p_state: GameState) -> void:
	if state != null and state.changed.is_connected(refresh):
		state.changed.disconnect(refresh)
	state = p_state
	state.changed.connect(refresh)
	refresh()


func refresh() -> void:
	if state == null:
		return
	var pc := state.pc()
	_status.text = "%s  HP %d/%d  ♥Charm %d  ⚡Stamina %d/%d  %s  %dg" % [pc.name, pc.hp, pc.max_hp, pc.charm, pc.stamina, pc.stamina_max, state.alignment_name(), state.gold]
	UiKit.clear(_party)
	for c in state.companions():
		_party.add_child(UiKit.label(" %s:" % c.name.split(" ")[0], 14, UiKit.ACCENT_2))
		for m in Combat.MODES:
			var b := UiKit.button(m.substr(0, 1).to_upper(), func(): state.set_mode(c.id, m))
			b.tooltip_text = m.capitalize()
			b.toggle_mode = true
			b.button_pressed = state.companion_modes.get(c.id, "follow") == m
			b.custom_minimum_size = Vector2(34, 32)
			_party.add_child(b)
