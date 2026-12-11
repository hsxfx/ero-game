extends "res://tests/test_base.gd"
## Dialogue text must stay inside the framed kit's border: never in the rows of a corner piece,
## and the speaker name inside the name plate above the text.

const PACKS := ["ch01_elven_border_tavern", "ch02_ashen_ford", "ch03_saltmist_harbor"]


func _framed_packs() -> Array:
	var out: Array = []
	for id in PACKS:
		var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/" + id))
		if r.pack != null and UiKit.ui_texture(r.pack, "dialogue_frame") != null:
			out.append(r.pack)
	return out


func test_text_clears_frame_corners() -> void:
	var packs := _framed_packs()
	ok(not packs.is_empty(), "at least one pack ships a dialogue frame")
	for p in packs:
		for intimate in [false, true]:
			var sb = UiKit.dialogue_style(p, intimate)
			ok(sb is StyleBoxTexture, "%s: framed style" % p.id)
			ok(sb.content_margin_top >= sb.texture_margin_top, "%s: text starts below the top corner pieces" % p.id)
			ok(sb.content_margin_bottom >= sb.texture_margin_bottom, "%s: text ends above the bottom corner pieces" % p.id)
			ok(sb.content_margin_left >= 24 and sb.content_margin_right >= 24, "%s: side padding" % p.id)


func test_name_plate_sits_above_text() -> void:
	for p in _framed_packs():
		var plate := UiKit.dialogue_plate(p)
		if not plate.has_area():
			continue
		var sb = UiKit.dialogue_style(p, false)
		ok(plate.end.y <= sb.content_margin_top, "%s: plate is above the text area" % p.id)
		ok(plate.end.x <= sb.texture.get_width() - sb.texture_margin_right, "%s: plate inside the frame" % p.id)


func test_inset_defaults_to_nine_slice_plus_pad() -> void:
	for p in _framed_packs():
		var slot: Dictionary = p.art_slot("dialogue_frame.ui").slot
		var saved = slot.get("content_inset")
		slot.erase("content_inset")
		var sb = UiKit.dialogue_style(p, false)
		eq(sb.content_margin_left, sb.texture_margin_left + UiKit.FRAME_PAD, "%s: default left inset" % p.id)
		eq(sb.content_margin_top, sb.texture_margin_top + UiKit.FRAME_PAD, "%s: default top inset" % p.id)
		eq(sb.content_margin_bottom, sb.texture_margin_bottom + UiKit.FRAME_PAD, "%s: default bottom inset" % p.id)
		if saved != null:
			slot["content_inset"] = saved
		return
