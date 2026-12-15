extends SceneTree
## Self-check 幕间 layout: HUD clearance, every tab, nested talk/情事.
## Usage: godot --headless --path runtime -s res://tests/intermission_capture.gd -- --out=/path --pack=../packs/crimson_00_prologue

const SIZES := [Vector2i(1920, 1080), Vector2i(720, 1280)]
const TABS := ["rest", "prep", "train", "shop", "talk", "affair", "skit"]

var problems: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var pack_path := "../packs/crimson_00_prologue"
	var out_dir := "/tmp/im-shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack_path = a.substr(7)
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(pack_path) if pack_path.begins_with("res://") else pack_path)
	if r.pack == null:
		print("IM CAPTURE FAIL pack: %s" % str(r.errors))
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
			print("IM CAPTURE FAIL creation")
			quit(1)
			return
		main.dialogue.visible = false
		main._on_intermission_requested("")
		await _frames(8)
		var tag := "%dx%d" % [sz.x, sz.y]
		var im: IntermissionPanel = main.intermission
		var hud: Hud = main.hud
		_check_layout(tag, "rest", hud, im)
		_shot(vp, out_dir, "%s_rest" % tag)
		shots += 1
		if sz == Vector2i(1920, 1080):
			_shot(vp, out_dir, "intermission-hud-fixed")
			shots += 1
		for tab in TABS:
			if tab == "rest":
				continue
			im._select(tab)
			await _frames(6)
			_check_layout(tag, tab, hud, im)
			_shot(vp, out_dir, "%s_%s" % [tag, tab])
			shots += 1
		var talks := Intermission.talks(game.state)
		if not talks.is_empty():
			im._select("talk")
			await _frames(3)
			im._play(talks[0])
			await _frames(10)
			_check_layout(tag, "talk-play", hud, im)
			_check_play(tag, "talk-play", hud, im, main)
			_shot(vp, out_dir, "%s_talk_play" % tag)
			shots += 1
			im._stop_play()
			await _frames(4)
		var erotic := Intermission.erotic(game.state)
		if not erotic.is_empty():
			im._select("affair")
			await _frames(3)
			im._play(erotic[0])
			await _frames(10)
			_check_layout(tag, "affair-play", hud, im)
			_check_play(tag, "affair-play", hud, im, main)
			_shot(vp, out_dir, "%s_affair_play" % tag)
			shots += 1
			im._stop_play()
		vp.queue_free()
		await _frames(1)
	for p in problems:
		print("  PROBLEM ", p)
	if problems.is_empty():
		print("IM CAPTURE OK shots=%d out=%s" % [shots, out_dir])
		quit(0)
	else:
		print("IM CAPTURE FAIL %d problems" % problems.size())
		quit(1)


func _check_layout(tag: String, slot: String, hud: Hud, im: IntermissionPanel) -> void:
	var floor := hud.position.y + hud.size.y + 2.0
	if im._title.get_global_rect().position.y < floor:
		problems.append("%s %s: title under HUD y=%.0f hud=%.0f" % [tag, slot, im._title.get_global_rect().position.y, floor])
	if im._leave_btn.get_global_rect().position.y < floor:
		problems.append("%s %s: leave under HUD" % [tag, slot])
	if im._slots.get_global_rect().position.y < floor:
		problems.append("%s %s: tabs under HUD" % [tag, slot])
	for b in im._stage.get_children():
		if b is Control and (b as Control).get_global_rect().position.y < floor - 1.0:
			problems.append("%s %s: 立绘 under HUD" % [tag, slot])
	var blob := im._flavor.text + im._title.text + im._leave_btn.text
	if blob.contains("正剧") or blob.contains("下一句"):
		problems.append("%s %s: meta copy %s" % [tag, slot, blob])


func _check_play(tag: String, slot: String, hud: Hud, im: IntermissionPanel, main: Node) -> void:
	var floor := hud.position.y + hud.size.y + 2.0
	if not im._mini.visible:
		problems.append("%s %s: mini dialogue not visible" % [tag, slot])
		return
	var r: Rect2 = im._mini.get_global_rect()
	if r.position.y < floor:
		problems.append("%s %s: nested box under HUD y=%.0f hud=%.0f" % [tag, slot, r.position.y, floor])
	if main.dialogue.visible:
		problems.append("%s %s: ADV dialogue still visible" % [tag, slot])


func _shot(vp: SubViewport, out_dir: String, name: String) -> void:
	var img: Image = vp.get_texture().get_image()
	if img == null:
		print("IM CAPTURE FAIL empty %s" % name)
		return
	img.save_png(out_dir.path_join(name + ".png"))
	print("wrote %s %dx%d" % [name, img.get_width(), img.get_height()])


func _frames(n: int) -> void:
	for i in n:
		await process_frame
