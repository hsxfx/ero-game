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
var _status: HBoxContainer
var _party: HBoxContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = 8
	offset_right = -8
	offset_top = 8
	add_theme_stylebox_override("panel", UiKit.style(Color("#2b1d38e0"), 10, Color("#4a3560"), 8))
	var h := UiKit.hbox(12)
	add_child(h)
	_status = UiKit.hbox(12)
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
	var pk := state.pack
	UiKit.clear(_status)
	_status.add_child(UiKit.label(pc.name, 15, UiKit.ACCENT_2))
	_status.add_child(UiKit.stat_chip(pk, "hp", "%d/%d" % [pc.hp, pc.max_hp], UiKit.TEXT, "Hit points"))
	_status.add_child(UiKit.stat_chip(pk, "charm", str(pc.charm), UiKit.TEXT, "Charm (+%d to Charisma checks)" % pc.charm_bonus()))
	_status.add_child(UiKit.stat_chip(pk, "stamina", "%d/%d" % [pc.stamina, pc.stamina_max], UiKit.TEXT, "Stamina"))
	_status.add_child(UiKit.stat_chip(pk, "moral_die", state.alignment_name(), UiKit.MUTED, "Alignment (shifts the moral die)"))
	var reps: Array = []
	for f in state.reputation:
		reps.append("%s %+d" % [str(pk.factions.get(f, {}).get("name", f)), int(state.reputation[f])])
	if not reps.is_empty():
		_status.add_child(UiKit.stat_chip(pk, "reputation", str(reps.size()), UiKit.TEXT, "Reputation: " + ", ".join(reps)))
	_status.add_child(UiKit.stat_chip(pk, "gold", str(state.gold), UiKit.HEROIC, "Gold"))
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
