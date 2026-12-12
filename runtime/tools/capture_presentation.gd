extends SceneTree
## Snapshot dialogue portraits and the two-sided combat stage.
##   godot --path runtime -s res://tools/capture_presentation.gd -- --out=/path/dir

var _out := "."


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	_go.call_deferred()


func _go() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.theme = UiKit.make_theme()
	root.add_child(host)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = UiKit.BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(bg)
	DirAccess.make_dir_recursive_absolute(_out)
	await _snap(host, _build_portrait, "portrait-dialogue-framed.png")
	await _snap(host, _build_combat, "combat-stage-distance.png")
	quit(0)


func _snap(host: Control, build: Callable, filename: String) -> void:
	for c in host.get_children():
		if c is ColorRect:
			continue
		c.queue_free()
	await process_frame
	build.call(host)
	for i in 4:
		await process_frame
	var path := _out.path_join(filename)
	root.get_viewport().get_texture().get_image().save_png(path)
	print("wrote ", path)


func _ch01() -> ContentPack:
	var path := ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern")
	return PackLoader.load_pack(path).pack as ContentPack


func _build_portrait(host: Control) -> void:
	var pack: ContentPack = _ch01()
	if pack == null:
		pack = PackLoader.load_pack("res://packs/placeholder").pack as ContentPack
	var who := "lyria" if not pack.character("lyria").is_empty() else "lyra"
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 48
	box.offset_right = -48
	box.offset_top = -320
	box.offset_bottom = -24
	box.add_theme_stylebox_override("panel", UiKit.dialogue_style(pack, false))
	host.add_child(box)
	var h := UiKit.hbox(18)
	box.add_child(h)
	h.add_child(UiKit.portrait(pack, who, Vector2(164, 164)))
	var v := UiKit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UiKit.label(str(pack.character(who).get("name", "")), 20, UiKit.ACCENT_2))
	var t := UiKit.rich()
	t.text = "结界灯的青光扫过肩头，凉意像被谁打量。门后传来竖琴声，还有一种说不上来的花香。"
	v.add_child(t)


func _build_combat(host: Control) -> void:
	var pack: ContentPack = PackLoader.load_pack("res://packs/placeholder").pack as ContentPack
	var s := GameState.new(pack)
	s.new_game()
	s.recruit("lyra")
	s.recruit("mirelle")
	var runner := SceneRunner.new(s, Dice.new(19))
	runner.start("brawl")
	var panel := CombatPanel.new()
	host.add_child(panel)
	var cb := runner.make_combat()
	panel.start(cb, s)
	var guard := 0
	while not cb.is_player_turn() and cb.outcome == "" and guard < 20:
		guard += 1
		cb.run_until_player()
	panel._refresh()
