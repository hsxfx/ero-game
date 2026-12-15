extends "res://tests/test_base.gd"
## Dialogue portraits must not land as a hard square: framed, rounded, edge-faded.


func test_portrait_is_framed() -> void:
	var p := load_placeholder()
	var w := UiKit.portrait(p, "lyra", Vector2(150, 150))
	eq(w.name, "portrait_frame", "widget name")
	ok(bool(w.get_meta("framed")), "framed meta")
	ok(w is PanelContainer, "panel chrome")
	eq(w.custom_minimum_size, Vector2(150, 150), "keeps the requested size")
	var sb = w.get_theme_stylebox("panel")
	ok(sb is StyleBoxFlat, "stylebox")
	ok(sb.corner_radius_top_left >= 10, "rounded corners")
	ok(sb.border_color.is_equal_approx(UiKit.PORTRAIT_RING), "gold ring")
	w.free()


func test_portrait_texture_has_soft_corners() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern"))
	ok(r.pack != null, "ch01 loads")
	if r.pack == null:
		return
	var tex := UiKit.portrait_texture(r.pack, "lyria", 64)
	ok(tex != null, "masked texture")
	var img := tex.get_image()
	ok(img != null, "image")
	var corner := img.get_pixel(0, 0)
	ok(corner.a < 0.05, "corner is transparent, not a grey brick")
	var mid := img.get_pixel(32, 24)
	ok(mid.a > 0.6, "face stays opaque")


func test_placeholder_portrait_still_framed() -> void:
	var p := load_placeholder()
	var w := UiKit.portrait(p, "nobody-missing", Vector2(80, 80), "nobody.portrait")
	ok(w is PanelContainer, "placeholder is a framed panel")
	ok(bool(w.get_meta("framed")), "framed")
	w.free()


func test_hud_avatar_is_circle() -> void:
	var p := load_placeholder()
	var w := UiKit.avatar(p, "lyra", 32)
	eq(w.name, "avatar", "widget name")
	ok(bool(w.get_meta("avatar")), "avatar meta")
	eq(w.custom_minimum_size, Vector2(32, 32), "chip size")
	var sb = w.get_theme_stylebox("panel")
	ok(sb is StyleBoxFlat, "stylebox")
	ok(sb.corner_radius_top_left >= 15, "circular chrome")
	ok(sb.border_color.is_equal_approx(UiKit.PORTRAIT_RING), "gold ring")
	ok(sb.content_margin_left <= 2, "no heavy square pad")
	w.free()


func test_hud_avatar_crops_face_not_letterbox() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/crimson_00_prologue"))
	ok(r.pack != null, "crimson prologue loads")
	if r.pack == null:
		return
	var tex := UiKit.avatar_texture(r.pack, "pc_default", 64)
	ok(tex != null, "baron avatar")
	var img := tex.get_image()
	ok(img != null, "image")
	eq(img.get_width(), 64, "size")
	ok(img.get_pixel(0, 0).a < 0.08, "corner is transparent, not a square clip")
	ok(img.get_pixel(63, 0).a < 0.08, "top-right transparent")
	ok(img.get_pixel(0, 63).a < 0.08, "bottom-left transparent")
	ok(_avatar_has_features(img), "baron head crop has hair/eyes, not empty fill")
	var vera := UiKit.avatar_texture(r.pack, "vera", 64)
	ok(vera != null, "vera avatar")
	if vera != null:
		var vimg := vera.get_image()
		ok(vimg.get_pixel(0, 0).a < 0.08, "vera corner transparent")
		ok(_avatar_has_features(vimg), "vera head crop has hair/eyes, not empty fill")


func test_bust_mattes_sheet_and_crops_to_paint() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/crimson_00_prologue"))
	ok(r.pack != null, "crimson prologue loads")
	if r.pack == null:
		return
	for cid in ["pc_default", "tom", "vera"]:
		var tex := UiKit.bust_texture(r.pack, r.pack.character_art_id(cid, "bust"))
		ok(tex != null, "%s 立绘" % cid)
		if tex == null:
			continue
		var img := tex.get_image()
		ok(img != null, "%s image" % cid)
		ok(img.get_pixel(0, 0).a < 0.08, "%s top-left is not a beige sheet" % cid)
		ok(img.get_pixel(img.get_width() - 1, 0).a < 0.08, "%s top-right is not a beige sheet" % cid)
		var bottom_paint := 0
		for x in img.get_width():
			if img.get_pixel(x, img.get_height() - 1).a > 0.25 or img.get_pixel(x, img.get_height() - 2).a > 0.25:
				bottom_paint += 1
		ok(bottom_paint > img.get_width() / 8, "%s figure sits on the bottom edge" % cid)
		ok(img.get_pixel(img.get_width() / 2, img.get_height() / 2).a > 0.5, "%s paint remains" % cid)
	var vera := UiKit.bust_texture(r.pack, "vera")
	ok(vera != null, "bust_texture accepts a character id")


func test_dialogue_avatar_is_enlarged() -> void:
	var d := DialoguePanel.new()
	eq(d.AVATAR, 112.0, "bottom-left avatar is larger than the old 80px chip")
	d.free()


func _avatar_has_features(img: Image) -> bool:
	var dark := 0
	var opaque := 0
	for y in range(12, 52):
		for x in range(12, 52):
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			opaque += 1
			if c.v < 0.72:
				dark += 1
	return opaque > 200 and dark > opaque / 10
