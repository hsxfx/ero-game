extends SceneTree
## Headless ADV layout capture: 1080p-ish landscape and typical Android portrait.
## Usage (from runtime/): godot --headless --path . -s res://tests/adv_capture.gd -- --pack=../packs/crimson_00_prologue --out=/tmp/adv-shots

const SIZES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1080, 1920), Vector2i(720, 1280)]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var pack_path := "../packs/crimson_00_prologue"
	var out_dir := "/tmp/adv-shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack_path = a.substr(7)
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(pack_path) if pack_path.begins_with("res://") else pack_path)
	if r.pack == null:
		print("CAPTURE FAIL pack: %s" % str(r.errors))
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
		await _frames(12)
		if main.creation.visible:
			print("CAPTURE FAIL: creation opened on locked campaign")
			quit(1)
			return
		_shot(vp, out_dir, "%dx%d_start" % [sz.x, sz.y])
		shots += 1
		_shot_hud(vp, out_dir, "%dx%d_hud" % [sz.x, sz.y])
		shots += 1
		var spoken := false
		var narr := false
		var staged := false
		var steps := 0
		while game.runner != null and game.runner.active and steps < 40:
			steps += 1
			var v: Dictionary = game.runner.view()
			var pres := str(v.get("presentation", ""))
			var has_stage: bool = not v.get("stage_before", []).is_empty() or not v.get("stage_after", []).is_empty()
			if pres == "spoken" and not spoken:
				await _settle(main)
				_shot(vp, out_dir, "%dx%d_spoken" % [sz.x, sz.y])
				spoken = true
				shots += 1
			if pres == "spoken" and has_stage and not staged:
				await _settle(main)
				_shot(vp, out_dir, "%dx%d_stage" % [sz.x, sz.y])
				staged = true
				shots += 1
			if pres == "narration" and not narr and str(v.get("text", "")).length() > 40:
				await _settle(main)
				_shot(vp, out_dir, "%dx%d_narration" % [sz.x, sz.y])
				narr = true
				shots += 1
			if spoken and narr and staged:
				break
			var pick := 0
			for i in v.choices.size():
				if v.choices[i].enabled:
					pick = i
					break
			game.runner.choose(pick)
			await _frames(2)
		if not spoken or not narr or not staged:
			print("CAPTURE WARN %dx%d spoken=%s narr=%s staged=%s" % [sz.x, sz.y, spoken, narr, staged])
		vp.queue_free()
		await _frames(1)
	print("CAPTURE OK shots=%d out=%s" % [shots, out_dir])
	quit(0)


func _shot(vp: SubViewport, out_dir: String, name: String) -> void:
	var img: Image = vp.get_texture().get_image()
	if img == null:
		print("CAPTURE FAIL empty %s" % name)
		return
	img.save_png(out_dir.path_join(name + ".png"))
	print("wrote %s %dx%d" % [name, img.get_width(), img.get_height()])


func _shot_hud(vp: SubViewport, out_dir: String, name: String) -> void:
	var img: Image = vp.get_texture().get_image()
	if img == null:
		print("CAPTURE FAIL empty %s" % name)
		return
	var h := mini(maxi(img.get_height() / 6, 140), img.get_height())
	var crop := img.get_region(Rect2i(0, 0, img.get_width(), h))
	crop.save_png(out_dir.path_join(name + ".png"))
	print("wrote %s %dx%d" % [name, crop.get_width(), crop.get_height()])


func _settle(main: Node) -> void:
	for i in 24:
		await process_frame
		var d: DialoguePanel = main.dialogue
		if d != null and not d.revealing():
			await _frames(4)
			return
	await _frames(4)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
