extends SceneTree
## Touch / orientation check: boots the real main scene in touch mode inside SubViewports sized
## like phones held upright and sideways, opens every screen (title, each new-game creation step,
## dialogue, character sheet, wiki, cloud sync, save / load, combat), and fails when a tap target is
## under 44 px tall, a control leaves the screen horizontally, a finger drag does not scroll a long text
## or list, or a drag scrolls a list on a layer underneath the one on top.
##
## Usage (from runtime/): godot --headless --path . -s res://tests/touch_check.gd -- [--pack=<dir>]

const SIZES := [Vector2i(720, 1280), Vector2i(720, 1560), Vector2i(1280, 720), Vector2i(1600, 720)]
const MIN_TAP := 44.0

var problems: Array[String] = []
var checked := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# Headless reports a tiny window, and canvas_items stretch then oversamples fonts to ~2x their real metrics.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	UiKit.touch = true
	SaveManager.save_dir = "user://touch_check_saves"
	for sz in SIZES:
		await _check_size(sz)
	if checked == 0:
		problems.append("no screens checked")
	for p in problems:
		print("  PROBLEM ", p)
	print("RESULT ", "OK" if problems.is_empty() else "FAIL")
	quit(0 if problems.is_empty() else 1)


func _check_size(sz: Vector2i) -> void:
	var vp := SubViewport.new()
	vp.size = sz
	vp.disable_3d = true
	vp.gui_embed_subwindows = true
	root.add_child(vp)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	vp.add_child(main)
	await _frames(4)
	var tag := "%dx%d" % [sz.x, sz.y]
	_check_screen(tag + " title", main.title, sz)

	main._new_game()
	await _frames(3)
	var creation: CreationPanel = main.creation
	if creation.visible:
		creation.select_origin("tiefling_bloodline")
		for i in CreationPanel.STEPS.size():
			await _frames(2)
			_check_screen("%s creation %s" % [tag, creation.step_key()], creation, sz)
			await _check_drag("%s creation %s" % [tag, creation.step_key()], vp, creation._scroll)
			creation._go_next()
		await _frames(4)
	if main.dialogue.visible:
		_check_screen(tag + " dialogue", main.dialogue, sz, true)
	main.dialogue.visible = false
	_check_screen(tag + " hud", main.hud, sz)
	var wv: Node2D = main.world
	if wv.position.y < main.hud.position.y + main.hud.size.y - 1 and main.is_compact():
		problems.append("%s: map starts under the top bar" % tag)

	main.sheet.open(_game().state)
	await _frames(3)
	_check_screen(tag + " sheet", main.sheet, sz)
	await _check_drag(tag + " sheet", vp, main.sheet._body)
	main.sheet.visible = false

	# Level 4: a pick set and the ability bump are both pending on the level-up tab.
	var st: GameState = _game().state
	st.gain_xp(maxi(2700 - st.xp, 0))
	for mode in ["asi", "feat"]:
		main.sheet.open(st, "levelup")
		main.sheet._level.asi_mode = mode
		main.sheet._level.refresh()
		await _frames(3)
		_check_screen("%s levelup %s" % [tag, mode], main.sheet, sz)
		await _check_drag("%s levelup %s" % [tag, mode], vp, main.sheet._level_box)
	main.sheet.open(st, "class")
	await _frames(3)
	_check_screen(tag + " class", main.sheet, sz)
	await _check_drag(tag + " class", vp, main.sheet._class_box)
	main.sheet.visible = false

	for i in 40:
		st.add_dialogue({"kind": "line", "name": "记事", "text": "触控滚动检查 %d" % i})
	main.journal.open(st, "log")
	await _frames(3)
	_check_screen(tag + " journal log", main.journal, sz)
	await _check_drag(tag + " journal log", vp, main.journal._scroll)
	main.journal.open(st, "story")
	await _frames(3)
	_check_screen(tag + " journal story", main.journal, sz)
	main.journal.visible = false
	await _check_layers(tag, vp, main.root_ui)

	main.wiki_panel.open()
	await _frames(3)
	_check_screen(tag + " wiki", main.wiki_panel, sz)
	main.wiki_panel.visible = false

	main.sync_panel.open()
	await _frames(3)
	_check_screen(tag + " sync", main.sync_panel, sz)
	main.sync_panel.visible = false

	# SavePanel.Mode SAVE / LOAD; naming the class here would compile it before the Game autoload exists.
	for m in [0, 1]:
		main.save_panel.open(m)
		await _frames(3)
		_check_screen(tag + (" save" if m == 0 else " load"), main.save_panel, sz)
		await _check_drag(tag + (" save" if m == 0 else " load"), vp, main.save_panel.find_children("*", "ScrollContainer", true, false)[0])
		main.save_panel.visible = false

	var game := _game()
	if not game.pack.shops.is_empty():
		main.shop_panel.open(game.state, str(game.pack.shops.keys()[0]))
		await _frames(3)
		_check_screen(tag + " shop", main.shop_panel, sz)
		main.shop_panel.visible = false

	for id in ["gear_steel_shortsword", "gear_padded_jack", "gear_wooden_buckler", "gear_lucky_coin", "gear_tonic_minor"]:
		if game.pack.items.has(id) and not game.state.inventory.has(id):
			game.state.inventory[id] = 1
	main.inventory_panel.open(game.state)
	await _frames(3)
	_check_screen(tag + " inventory", main.inventory_panel, sz)
	main.inventory_panel.visible = false

	main.party_panel.open(game.state)
	await _frames(3)
	_check_screen(tag + " party", main.party_panel, sz)
	main.party_panel.visible = false

	var enc_ids: Array = game.pack.encounters.keys()
	if not enc_ids.is_empty():
		# A 队伍 HUD button (party screen) must not let combat spill past 720.
		var party_btn := UiKit.button("队伍", func(): pass, 64)
		main.hud._buttons.add_child(party_btn)
		main.hud.refresh()
		game.runner.node = {"encounter": enc_ids[0]}
		main._on_combat_requested(str(enc_ids[0]), {})
		await _frames(3)
		var cr: Rect2 = main.combat.get_global_rect()
		print("  %-10s combat panel width=%.0f (cap 720)" % [tag, cr.size.x])
		_check_screen(tag + " combat", main.combat, sz)
	print("  %-10s compact=%s hud=%.0f map at %s x%.2f" % [tag, main.is_compact(), main.hud.size.y, wv.position.round(), wv.scale.x])
	vp.queue_free()
	await _frames(1)


func _game() -> Node:
	return root.get_node("Game")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check_screen(tag: String, screen: Control, sz: Vector2i, insets_owned_elsewhere := false) -> void:
	if screen == null or not screen.is_visible_in_tree():
		problems.append("%s: not visible" % tag)
		return
	checked += 1
	var r := screen.get_global_rect()
	if not insets_owned_elsewhere and (r.position.x < -0.5 or r.end.x > sz.x + 0.5 or r.position.y < -0.5 or r.end.y > sz.y + 0.5):
		problems.append("%s: panel %s exceeds the %dx%d screen" % [tag, r, sz.x, sz.y])
	for c in _controls(screen):
		var rc: Rect2 = c.get_global_rect()
		if rc.size.y < MIN_TAP - 0.5:
			problems.append("%s: %s '%s' is only %.0f px tall" % [tag, c.get_class(), _text(c), rc.size.y])
		if rc.position.x < -0.5 or rc.end.x > sz.x + 0.5:
			problems.append("%s: %s '%s' off screen x=[%.0f, %.0f]" % [tag, c.get_class(), _text(c), rc.position.x, rc.end.x])


## A long text or list must follow a finger: a touch + upward drag through the viewport's input path.
## Skipped when the content fits.
func _check_drag(tag: String, vp: SubViewport, c: Control) -> void:
	if _scroll_room(c) <= 1:
		return
	var before := _scroll_pos(c)
	await _drag(vp, c.get_global_rect().get_center())
	if _scroll_pos(c) <= before:
		problems.append("%s: finger drag did not scroll (%.0f -> %.0f)" % [tag, before, _scroll_pos(c)])


## Two overlapping lists: the one opened later is on top and must take the drag even though the
## one underneath is smaller.
func _check_layers(tag: String, vp: SubViewport, parent: Control) -> void:
	var lists: Array[ScrollContainer] = []
	for r in [Rect2(40, 200, 300, 200), Rect2(20, 150, 500, 400)]:
		var sc := ScrollContainer.new()
		sc.position = r.position
		sc.size = r.size
		var tall := Control.new()
		tall.custom_minimum_size = Vector2(10, 2000)
		sc.add_child(tall)
		parent.add_child(sc)
		UiKit.drag_scroll(sc)
		lists.append(sc)
	await _frames(3)
	await _drag(vp, Vector2(150, 300))
	if lists[0].scroll_vertical != 0 or lists[1].scroll_vertical <= 0:
		problems.append("%s: drag went to the layer underneath (under %d, top %d)" % [tag, lists[0].scroll_vertical, lists[1].scroll_vertical])
	for sc in lists:
		sc.queue_free()


func _drag(vp: SubViewport, at: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.pressed = true
	t.position = at
	vp.push_input(t)
	for i in 6:
		var d := InputEventScreenDrag.new()
		d.position = at - Vector2(0, 20 * (i + 1))
		d.relative = Vector2(0, -20)
		vp.push_input(d)
	t = t.duplicate()
	t.pressed = false
	vp.push_input(t)
	await _frames(1)


func _scroll_room(c: Control) -> float:
	if c is ScrollContainer:
		var b := (c as ScrollContainer).get_v_scroll_bar()
		return b.max_value - b.page
	var bar: VScrollBar = c.call("get_v_scroll_bar")
	return bar.max_value - bar.page


func _scroll_pos(c: Control) -> float:
	if c is ScrollContainer:
		return float((c as ScrollContainer).scroll_vertical)
	return (c.call("get_v_scroll_bar") as VScrollBar).value


func _controls(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Control and (c as Control).is_visible_in_tree():
			if c is BaseButton or c is LineEdit:
				out.append(c)
			out.append_array(_controls(c))
	return out


func _text(c: Control) -> String:
	if c is Button:
		return (c as Button).text
	if c is LineEdit:
		return (c as LineEdit).placeholder_text
	return c.name
