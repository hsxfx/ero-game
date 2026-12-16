extends SceneTree
## Close-up of the top bar avatars (circle crop, spacing with the cycle bar).
## Usage: godot --headless --path runtime -s res://tests/hud_capture.gd -- --out=/path

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := "/tmp/hud-shots"
	var pack_path := "../packs/crimson_00_prologue"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--pack="):
			pack_path = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var r := PackLoader.load_pack(ProjectSettings.globalize_path(pack_path) if pack_path.begins_with("res://") else pack_path)
	if r.pack == null:
		print("HUD CAPTURE FAIL pack")
		quit(1)
		return
	var faces: Array = [
		"pc_default", "vera", "selene", "eliana", "victoria",
		"tom", "bolin", "lindsay", "valentine", "malaco", "aurelian",
		"falken", "lorin", "sorren", "roland", "karen", "lilian", "caspar",
		"grey", "hall", "robin", "marcus", "elf_attendant", "elf_driver",
		"hawk", "raine", "bart", "jim", "horn", "extra_elf",
	]
	for cid in faces:
		var tex := UiKit.avatar_texture(r.pack, cid, 160)
		if tex != null:
			var slug: String = "baron" if cid == "pc_default" else cid
			tex.get_image().save_png(out_dir.path_join("avatar_%s.png" % slug))
			print("wrote avatar_%s" % slug)
	for sz in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1080, 1920), Vector2i(720, 1280)]:
		var vp := SubViewport.new()
		vp.size = sz
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var ui := Control.new()
		ui.size = Vector2(sz)
		ui.theme = UiKit.make_theme()
		vp.add_child(ui)
		var bg := ColorRect.new()
		bg.size = Vector2(sz)
		bg.color = Color("#1d1426")
		ui.add_child(bg)
		var s := GameState.new(r.pack)
		s.new_game()
		var hud := Hud.new()
		ui.add_child(hud)
		hud.bind(s)
		for i in 8:
			await process_frame
		var tex: Texture2D = vp.get_texture()
		if tex == null:
			print("HUD CAPTURE FAIL viewport %dx%d" % [sz.x, sz.y])
			vp.queue_free()
			await process_frame
			continue
		var img: Image = tex.get_image()
		if img == null:
			print("HUD CAPTURE FAIL image %dx%d" % [sz.x, sz.y])
			vp.queue_free()
			await process_frame
			continue
		var h := mini(maxi(int(hud.size.y) + 24, 120), img.get_height())
		img.get_region(Rect2i(0, 0, img.get_width(), h)).save_png(out_dir.path_join("%dx%d_hud.png" % [sz.x, sz.y]))
		print("wrote %dx%d_hud layout=%s h=%.0f" % [sz.x, sz.y, Hud.Layout.keys()[hud.layout], hud.size.y])
		vp.queue_free()
		await process_frame
	print("HUD CAPTURE OK")
	quit(0)
