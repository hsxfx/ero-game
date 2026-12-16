extends SceneTree
## Self-check ADV / 幕间 choice overlay: wrap, blurbs, cancel, HUD clearance.
## Usage (from runtime/):
##   godot --headless --path . -s res://tests/choice_capture.gd -- --pack=../packs/crimson_00_prologue --out=/tmp/choice-shots

const SIZES := [Vector2i(1920, 1080), Vector2i(720, 1280)]

var problems: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var pack_path := "../packs/crimson_00_prologue"
	var out_dir := "/tmp/choice-shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack_path = a.substr(7)
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(pack_path) if pack_path.begins_with("res://") else pack_path)
	if r.pack == null:
		print("CHOICE CAPTURE FAIL pack: %s" % str(r.errors))
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var st: Node = root.get_node_or_null("Settings")
	if st != null:
		st.set_value("text_speed", "instant")
	var shots := 0
	for sz in SIZES:
		var vp := SubViewport.new()
		vp.size = sz
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.transparent_bg = false
		root.add_child(vp)
		var main: Node = load("res://scenes/main.tscn").instantiate()
		vp.add_child(main)
		await _frames(4)
		var game: Node = root.get_node("Game")
		if game.pack == null or game.pack.id != r.pack.id:
			game.select_campaign(r.pack.source_path if r.pack.source_path != "" else pack_path)
		main._new_game()
		await _frames(10)
		if main.creation.visible:
			print("CHOICE CAPTURE FAIL creation")
			quit(1)
			return
		var tag := "%dx%d" % [sz.x, sz.y]
		game.runner.start("s_0063")
		await _frames(12)
		_check_sheet(tag, "adv", main.dialogue)
		_shot(vp, out_dir, "%s_choice" % tag)
		shots += 1
		var dp: DialoguePanel = main.dialogue
		var nid := str(game.runner.node.get("id", ""))
		dp.select_option(0)
		await _frames(4)
		_shot(vp, out_dir, "%s_choice-selected" % tag)
		shots += 1
		dp.cancel_selection()
		await _frames(4)
		if str(game.runner.node.get("id", "")) != nid:
			problems.append("%s: cancel committed the choice" % tag)
		_shot(vp, out_dir, "%s_choice-cancel" % tag)
		shots += 1
		main.dialogue.visible = false
		if main.dialogue._sheet != null:
			main.dialogue._sheet.hide_sheet()
		main._on_intermission_requested("")
		await _frames(8)
		var im: IntermissionPanel = main.intermission
		var erotic: Array = Intermission.erotic(game.state)
		if not erotic.is_empty():
			im._select("affair")
			await _frames(3)
			im._play(erotic[0])
			await _frames(12)
			_check_sheet(tag, "affair", im._mini)
			_shot(vp, out_dir, "%s_choice-affair" % tag)
			shots += 1
			im._mini.select_option(0)
			await _frames(3)
			im._mini.cancel_selection()
			await _frames(3)
			if not im._play_box.visible:
				problems.append("%s: 幕间 cancel closed the scene" % tag)
			_shot(vp, out_dir, "%s_choice-affair-cancel" % tag)
			shots += 1
		vp.queue_free()
		await _frames(1)
	for p in problems:
		print("  PROBLEM ", p)
	if problems.is_empty():
		print("CHOICE CAPTURE OK shots=%d out=%s" % [shots, out_dir])
		quit(0)
	else:
		print("CHOICE CAPTURE FAIL %d problems" % problems.size())
		quit(1)


func _check_sheet(tag: String, slot: String, dp: DialoguePanel) -> void:
	if dp == null or not dp.awaiting_choice():
		problems.append("%s %s: choice sheet not open" % [tag, slot])
		return
	var sh: ChoiceSheet = dp._sheet
	if not sh.wraps_fully():
		problems.append("%s %s: option text clips or does not wrap" % [tag, slot])
	var empty := 0
	for c in sh._choices:
		if str(c.get("blurb", "")).strip_edges() == "":
			empty += 1
		if str(c.get("text", "")).contains("…") and str(c.get("text", "")).ends_with("…"):
			problems.append("%s %s: view text looks truncated: %s" % [tag, slot, str(c.text).substr(0, 24)])
	if empty == sh._choices.size() and sh._choices.size() > 0:
		problems.append("%s %s: every option missing a blurb" % [tag, slot])
	var hud_y := dp.hud_floor
	if sh.global_position.y + 1.0 < hud_y:
		problems.append("%s %s: sheet under HUD y=%.0f hud=%.0f" % [tag, slot, sh.global_position.y, hud_y])
	var full := ""
	for n in sh.find_children("*", "Label", true, false):
		full += (n as Label).text
	if full.contains("正剧"):
		problems.append("%s %s: meta copy" % [tag, slot])


func _shot(vp: SubViewport, out_dir: String, name: String) -> void:
	var img: Image = vp.get_texture().get_image()
	if img == null:
		problems.append("empty shot %s" % name)
		print("CHOICE CAPTURE FAIL empty %s" % name)
		return
	img.save_png(out_dir.path_join(name + ".png"))
	print("wrote %s %dx%d" % [name, img.get_width(), img.get_height()])


func _frames(n: int) -> void:
	for i in n:
		await process_frame
