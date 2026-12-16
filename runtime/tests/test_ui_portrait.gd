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
	ok(_avatar_has_shoulders(img), "baron circle reaches collar, not an eye close-up")
	var vera := UiKit.avatar_texture(r.pack, "vera", 64)
	ok(vera != null, "vera avatar")
	if vera != null:
		var vimg := vera.get_image()
		ok(vimg.get_pixel(0, 0).a < 0.08, "vera corner transparent")
		ok(_avatar_has_features(vimg), "vera head crop has hair/eyes, not empty fill")
		ok(_avatar_has_shoulders(vimg), "vera circle reaches the cloak collar")
		ok(_faces_aligned(img, vimg), "baron and vera faces sit at a similar height in the circle")
	var eliana := UiKit.avatar_texture(r.pack, "eliana", 64)
	var falken := UiKit.avatar_texture(r.pack, "falken", 64)
	ok(eliana != null and falken != null, "eliana and falken avatars")
	if eliana != null and falken != null:
		var eimg := eliana.get_image()
		var fimg := falken.get_image()
		ok(_avatar_has_shoulders(eimg), "eliana circle reaches the collar")
		ok(_avatar_has_shoulders(fimg), "falken circle is hair-to-collar, not a full standing sheet")
		ok(_faces_aligned(eimg, fimg), "eliana and falken faces sit at a similar height")
		ok(_plates_match(eimg, fimg), "eliana and falken leftover paper is the same cream, not white vs grey")


func test_face_square_drops_nested_letterbox() -> void:
	var img := Image.create(200, 200, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.95, 0.91, 0.86))
	for y in range(50, 150):
		for x in range(40, 160):
			img.set_pixel(x, y, Color(0.82, 0.84, 0.87))
	for y in range(70, 148):
		for x in range(70, 130):
			img.set_pixel(x, y, Color(0.35, 0.18, 0.16))
	var crop := UiKit._face_square(img)
	ok(crop.get_width() == crop.get_height(), "square")
	ok(crop.get_width() <= 90, "inner plate is not the crop")
	ok(crop.get_width() >= 40, "does not zoom into a few pixels")
	var mid: Color = crop.get_pixel(crop.get_width() / 2, crop.get_height() / 2)
	ok(absf(mid.r - 0.35) < 0.08, "crop is the painted figure, not grey plate")
	ok(mid.v < 0.55, "figure fill, not paper")


func test_face_square_crops_tall_body_to_head() -> void:
	var img := Image.create(120, 300, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.96, 0.93, 0.88))
	for y in range(20, 280):
		for x in range(40, 80):
			img.set_pixel(x, y, Color(0.20, 0.22, 0.45))
	for y in range(20, 55):
		for x in range(44, 76):
			img.set_pixel(x, y, Color(0.72, 0.42, 0.28))
	var crop := UiKit._face_square(img)
	ok(crop.get_width() == crop.get_height(), "square")
	ok(crop.get_height() <= 140, "full-body sheet is not stuffed into the circle")
	ok(crop.get_height() >= 40, "head-and-shoulders, not an eye crop")
	var top: Color = crop.get_pixel(crop.get_width() / 2, 8)
	ok(absf(top.r - 0.72) < 0.12 or top.v < 0.5, "hair/head is at the top of the square")


func test_face_square_centers_offset_face() -> void:
	var img := Image.create(200, 120, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.97, 0.97, 0.95))
	for y in range(10, 110):
		for x in range(110, 190):
			img.set_pixel(x, y, Color(0.28, 0.16, 0.14))
	var crop := UiKit._face_square(img)
	var left := 0
	var right := 0
	var mid := crop.get_width() / 2
	for y in range(10, crop.get_height() - 10, 2):
		for x in range(4, crop.get_width() - 4, 2):
			var c: Color = crop.get_pixel(x, y)
			if c.a < 0.5 or c.v > 0.8:
				continue
			if x < mid:
				left += 1
			else:
				right += 1
	ok(left + right > 20, "has figure pixels")
	ok(absi(left - right) < (left + right) / 2, "face mass is near the circle centre")


func test_face_square_unifies_grey_and_white_plates() -> void:
	var white := Image.create(120, 160, false, Image.FORMAT_RGBA8)
	white.fill(Color(0.96, 0.93, 0.91))
	for y in range(20, 100):
		for x in range(30, 90):
			white.set_pixel(x, y, Color(0.35, 0.18, 0.16))
	var grey := Image.create(120, 160, false, Image.FORMAT_RGBA8)
	grey.fill(Color(0.85, 0.86, 0.87))
	for y in range(20, 100):
		for x in range(30, 90):
			grey.set_pixel(x, y, Color(0.35, 0.18, 0.16))
	var cw := UiKit._face_square(white)
	var cg := UiKit._face_square(grey)
	var pw := _plate_sample(cw)
	var pg := _plate_sample(cg)
	ok(pw.a > 0.5 and pg.a > 0.5, "both crops keep leftover paper")
	ok(absf(pw.r - pg.r) < 0.08 and absf(pw.g - pg.g) < 0.08, "white sheet and grey plate become the same paper")
	ok(absf(pw.r - UiKit.AVATAR_PAPER.r) < 0.10, "unified paper is the HUD cream, not the grey plate")
	var paint: Color = cw.get_pixel(cw.get_width() / 2, cw.get_height() / 2)
	ok(absf(paint.r - 0.35) < 0.08, "figure paint is not recoloured")


func test_face_square_pins_shared_eye_line() -> void:
	var a := _head_with_eyes(200, 200, 60, 20, 80, 100, 28, 14)
	var b := _head_with_eyes(200, 220, 30, 70, 80, 100, 28, 14)
	var ca := UiKit._face_square(a)
	var cb := UiKit._face_square(b)
	ok(ca.get_width() == ca.get_height(), "offset-A crop is square")
	ok(cb.get_width() == cb.get_height(), "offset-B crop is square")
	var ya := _darkest_row(ca)
	var yb := _darkest_row(cb)
	ok(absi(ya - yb) <= 6, "eyes from two source placements land on the same row in the crop")
	var fa := float(ya) / float(maxi(ca.get_height(), 1))
	ok(fa > 0.28 and fa < 0.55, "pinned eye row sits in the upper-mid of the circle, not the hair or collar")
	var xa := _figure_cx(ca)
	ok(absi(xa - ca.get_width() / 2) <= ca.get_width() / 6, "face is horizontally centred")


func test_face_square_centers_mask_face() -> void:
	var img := Image.create(180, 240, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.96, 0.93, 0.88))
	for y in range(30, 140):
		for x in range(50, 130):
			img.set_pixel(x, y, Color(0.16, 0.15, 0.17))
	for y in range(58, 66):
		for x in range(68, 78):
			img.set_pixel(x, y, Color(0.55, 0.52, 0.50))
		for x in range(102, 112):
			img.set_pixel(x, y, Color(0.55, 0.52, 0.50))
	var crop := UiKit._face_square(img)
	ok(crop.get_width() == crop.get_height(), "mask crop is square")
	ok(crop.get_width() >= 40 and crop.get_width() <= 140, "mask is hair-to-collar, not an eye zoom")
	var cx := _figure_cx(crop)
	ok(absi(cx - crop.get_width() / 2) <= crop.get_width() / 5, "mask face is centred even without skin")
	var y_eye := int(float(crop.get_height()) * UiKit._EYE_Y)
	var holes := 0
	for y in range(maxi(0, y_eye - 8), mini(crop.get_height(), y_eye + 9)):
		for x in range(8, crop.get_width() - 8):
			var c := crop.get_pixel(x, y)
			if c.a > 0.5 and c.v > 0.40 and c.v < 0.72:
				holes += 1
	ok(holes > 8, "mask eye holes sit on the shared eye line")


func test_face_square_ignores_source_letterbox_size() -> void:
	var a := _letterboxed_head(80, 80, 16)
	var b := _letterboxed_head(160, 200, 50)
	var ca := UiKit._face_square(a)
	var cb := UiKit._face_square(b)
	ok(absi(ca.get_width() - 48) <= 16, "tight sheet crops to the head")
	ok(absi(cb.get_width() - 60) <= 24, "padded sheet still crops to the head, not the paper")
	var pa := ca.get_pixel(ca.get_width() / 2, ca.get_height() / 2)
	var pb := cb.get_pixel(cb.get_width() / 2, cb.get_height() / 2)
	ok(absf(pa.r - pb.r) < 0.08 and absf(pa.g - pb.g) < 0.08, "same head fill regardless of letterbox")


func test_bust_is_oval_vignette() -> void:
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
		var w: int = img.get_width()
		var h: int = img.get_height()
		ok(img.get_pixel(0, 0).a < 0.08, "%s top-left outside the oval" % cid)
		ok(img.get_pixel(w - 1, 0).a < 0.08, "%s top-right outside the oval" % cid)
		ok(img.get_pixel(0, h - 1).a < 0.08, "%s bottom-left outside the oval" % cid)
		ok(img.get_pixel(w - 1, h - 1).a < 0.08, "%s bottom-right outside the oval" % cid)
		var hx: int = w / 2
		ok(img.get_pixel(hx, h / 2).a > 0.92, "%s oval interior stays opaque" % cid)
		ok(img.get_pixel(hx, int(h * 0.28)).a > 0.92, "%s face stays opaque" % cid)
		var rim := img.get_pixel(hx, int(h * 0.88)).a
		ok(rim > 0.04 and rim < 0.92, "%s lower rim is a soft vignette" % cid)
		ok(rim < img.get_pixel(hx, h / 2).a, "%s lower rim is more translucent than the interior" % cid)
		var face: Color = img.get_pixel(hx, int(h * 0.28))
		ok(absf(face.r - UiKit.OVAL_FILL.r) > 0.08 or absf(face.g - UiKit.OVAL_FILL.g) > 0.08, "%s face is not the fill color" % cid)
		var paperish := 0
		var inside := 0
		for y in range(0, h, 5):
			for x in range(0, w, 5):
				var c: Color = img.get_pixel(x, y)
				if c.a < 0.45:
					continue
				inside += 1
				var chroma := absf(c.r - c.g) + absf(c.g - c.b)
				if c.v > 0.90 and chroma < 0.10:
					paperish += 1
		ok(inside > 20, "%s oval has interior pixels" % cid)
		ok(paperish * 12 < inside, "%s oval is not a paper-white plate" % cid)
	var by_char := UiKit.bust_texture(r.pack, "vera")
	ok(by_char != null, "bust_texture accepts a 幕间 character id")


func test_oval_fill_replaces_paper_not_paint() -> void:
	var img := Image.create(64, 80, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.96, 0.93, 0.88))
	for y in range(24, 48):
		for x in range(20, 44):
			img.set_pixel(x, y, Color(0.35, 0.18, 0.22))
	var fill := Color(0.12, 0.22, 0.18)
	var out := UiKit.oval_frame(img, fill)
	ok(out.get_pixel(0, 0).a < 0.08, "outside oval is transparent")
	var paper: Color = out.get_pixel(32, 10)
	ok(paper.a > 0.5, "paper stays inside the oval")
	ok(absf(paper.r - fill.r) < 0.08 and absf(paper.g - fill.g) < 0.08, "paper rgb becomes the scene fill")
	ok(paper.v < 0.40, "oval fill is not paper white")
	var paint: Color = out.get_pixel(32, 36)
	ok(paint.a > 0.9, "paint stays opaque")
	ok(absf(paint.r - 0.35) < 0.05, "paint rgb is unchanged")
	var def := UiKit.oval_frame(img)
	var dpaper: Color = def.get_pixel(32, 10)
	ok(absf(dpaper.r - UiKit.OVAL_FILL.r) < 0.08, "default fill is the dark scene tone, not white")


func test_dialogue_drops_avatar_when_bust_shown() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/crimson_00_prologue"))
	ok(r.pack != null, "crimson prologue loads")
	if r.pack == null:
		return
	var d := DialoguePanel.new()
	d.pack = r.pack
	eq(d.BUST_H, 700.0, "standing 立绘 is larger")
	var sid: String = r.pack.character_art_id("tom", "bust")
	var v := {
		"type": "dialogue", "presentation": "spoken", "speaker": "tom",
		"speaker_name": "汤姆", "text": "你好。", "tags": [], "choices": [],
		"portrait": "", "bust": sid, "stage_before": [], "stage_after": [],
	}
	d._render(v)
	ok(d._bust.visible, "right-side 立绘 is on")
	ok(d._bust.texture != null, "立绘 has a texture")
	ok(not d._portrait_box.visible, "bottom-left dialogue avatar is gone")
	eq(d._portrait_box.get_child_count(), 0, "no portrait widget in the box")
	d.free()


func test_oval_upload_is_rgba8_aligned() -> void:
	var img := Image.create(63, 81, false, Image.FORMAT_RGB8)
	img.fill(Color(0.96, 0.93, 0.88))
	for y in range(30, 50):
		for x in range(20, 40):
			img.set_pixel(x, y, Color(0.4, 0.2, 0.25))
	var out := UiKit.oval_frame(img, Color(0.12, 0.22, 0.18))
	eq(out.get_format(), Image.FORMAT_RGBA8, "RGBA8 ImageTexture source")
	ok(out.get_width() % 4 == 0, "GLES width multiple of 4")
	ok(out.get_height() % 4 == 0, "GLES height multiple of 4")
	var corner: Color = out.get_pixel(0, 0)
	ok(corner.a < 0.01 and corner.r == 0.0 and corner.g == 0.0 and corner.b == 0.0, "outside oval is zero rgba, not leftover RGB")


func test_bust_texture_is_rgba8_image_texture() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/crimson_00_prologue"))
	ok(r.pack != null, "crimson prologue loads")
	if r.pack == null:
		return
	var tex := UiKit.bust_texture(r.pack, r.pack.character_art_id("vera", "bust"))
	ok(tex is ImageTexture, "立绘 is an ImageTexture")
	var img := tex.get_image()
	ok(img != null, "readable")
	eq(img.get_format(), Image.FORMAT_RGBA8, "RGBA8")
	ok(img.get_width() % 4 == 0 and img.get_height() % 4 == 0, "aligned for GLES")
	var c: Color = img.get_pixel(0, 0)
	ok(c.a < 0.01 and c.r == 0.0 and c.g == 0.0 and c.b == 0.0, "transparent corner has zero RGB")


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


func _avatar_has_shoulders(img: Image) -> bool:
	var n := 0
	var dark := 0
	var y0 := int(img.get_height() * 0.72)
	for y in range(y0, img.get_height() - 4):
		for x in range(16, img.get_width() - 16):
			var c := img.get_pixel(x, y)
			if c.a < 0.45:
				continue
			n += 1
			if c.v < 0.62:
				dark += 1
	return n > 40 and dark > 8


func _faces_aligned(a: Image, b: Image) -> bool:
	return absi(_face_row(a) - _face_row(b)) <= 8


func _plates_match(a: Image, b: Image) -> bool:
	var pa := _plate_sample(a)
	var pb := _plate_sample(b)
	if pa.a < 0.4 or pb.a < 0.4:
		return true
	return absf(pa.r - pb.r) < 0.10 and absf(pa.g - pb.g) < 0.10 and absf(pa.v - pb.v) < 0.10


func _plate_sample(img: Image) -> Color:
	var acc := Color(0, 0, 0, 0)
	var n := 0
	var w := img.get_width()
	var h := img.get_height()
	for y in range(4, h - 4, 2):
		for x in range(4, w - 4, 2):
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var chroma := absf(c.r - c.g) + absf(c.g - c.b)
			if c.v > 0.82 and chroma < 0.16 and c.s < 0.14:
				acc += c
				n += 1
	if n < 4:
		return Color(0, 0, 0, 0)
	acc /= float(n)
	acc.a = 1.0
	return acc


func _face_row(img: Image) -> int:
	## High-contrast row nearest the shared eye line (not hair, not collar).
	var h := img.get_height()
	var target := int(float(h) * UiKit._EYE_Y)
	var y0 := int(h * 0.22)
	var y1 := int(h * 0.58)
	var scores: Array = []
	var best_s := 0.0
	for y in range(y0, y1):
		var acc := 0.0
		var n := 0
		var prev := 0.0
		var have := false
		for x in range(10, img.get_width() - 10):
			var c := img.get_pixel(x, y)
			if c.a < 0.5 or c.v > 0.86:
				continue
			var lum: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			if have:
				acc += absf(lum - prev)
				n += 1
			prev = lum
			have = true
		var s: float = acc / float(n) if n >= 6 else 0.0
		scores.append(Vector2(y, s))
		if s > best_s:
			best_s = s
	var best_y := target
	var best_d := 100000
	var floor_s: float = best_s * 0.72
	for e in scores:
		if e.y < floor_s:
			continue
		var d: int = absi(int(e.x) - target)
		if d < best_d:
			best_d = d
			best_y = int(e.x)
	return best_y


func _head_with_eyes(w: int, h: int, hx: int, hy: int, hw: int, hh: int, eye_dy: int, eye_gap: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.96, 0.93, 0.88))
	for y in range(hy, hy + hh):
		for x in range(hx, hx + hw):
			img.set_pixel(x, y, Color(0.72, 0.48, 0.36))
	var ey: int = hy + eye_dy
	var ecx: int = hx + hw / 2
	for y in range(ey, ey + 5):
		for x in range(ecx - eye_gap - 4, ecx - eye_gap + 4):
			if x >= 0 and x < w and y >= 0 and y < h:
				img.set_pixel(x, y, Color(0.12, 0.08, 0.08))
		for x in range(ecx + eye_gap - 4, ecx + eye_gap + 4):
			if x >= 0 and x < w and y >= 0 and y < h:
				img.set_pixel(x, y, Color(0.12, 0.08, 0.08))
	return img


func _darkest_row(img: Image) -> int:
	var best_y := int(float(img.get_height()) * UiKit._EYE_Y)
	var best := 999.0
	var y0 := int(img.get_height() * 0.20)
	var y1 := int(img.get_height() * 0.62)
	for y in range(y0, y1):
		var acc := 0.0
		var n := 0
		for x in range(8, img.get_width() - 8):
			var c := img.get_pixel(x, y)
			if c.a < 0.5 or c.v > 0.82:
				continue
			acc += 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			n += 1
		if n < 6:
			continue
		var m := acc / float(n)
		if m < best:
			best = m
			best_y = y
	return best_y


func _figure_cx(img: Image) -> int:
	var sx := 0
	var n := 0
	for y in range(8, img.get_height() - 8, 2):
		for x in range(4, img.get_width() - 4, 2):
			var c := img.get_pixel(x, y)
			if c.a < 0.5 or c.v > 0.82:
				continue
			sx += x
			n += 1
	return sx / n if n > 0 else img.get_width() / 2


func _letterboxed_head(w: int, h: int, pad: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.96, 0.93, 0.88))
	for y in range(pad, h - pad):
		for x in range(pad, w - pad):
			img.set_pixel(x, y, Color(0.40, 0.22, 0.18))
	return img
