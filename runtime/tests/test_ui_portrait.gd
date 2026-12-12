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
