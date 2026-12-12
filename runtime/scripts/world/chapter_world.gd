class_name ChapterWorld
extends Node2D
## Chapter hub: a list of destinations (pack hotspots). Tap or press 1–9 to enter a scene.
## There is no character walking and no companion trail — play is scene/hub flow.

signal hotspot_activated(hotspot: Dictionary)

var state: GameState
var chapter := {}
var active := true
var map_size := Vector2(1280, 720)
var font: Font
var bg_tex: Texture2D
## Kept so layout code that used to pan a walkable map still has a centre point.
var pc_pos := Vector2(640, 360)


func setup(p_state: GameState) -> void:
	state = p_state
	chapter = state.pack.chapter(state.chapter_id)
	var m: Dictionary = chapter.get("map", {})
	var sz: Array = m.get("size", [1280, 720])
	map_size = Vector2(sz[0], sz[1])
	pc_pos = map_size * 0.5
	font = UiKit.ui_font()
	bg_tex = state.pack.art.texture(str(m.get("background", ""))) if str(m.get("background", "")) != "" else null
	queue_redraw()


func visible_hotspots() -> Array:
	var out: Array = []
	if state == null:
		return out
	for h in chapter.get("map", {}).get("hotspots", []):
		if Effects.check_all(state, h.get("requires", [])):
			out.append(h)
	return out


func _rect(h: Dictionary) -> Rect2:
	var r: Array = h.rect
	return Rect2(r[0], r[1], r[2], r[3])


func _process(_delta: float) -> void:
	if state != null and active:
		queue_redraw()


func _hotspot_at(p: Vector2) -> Dictionary:
	for h in visible_hotspots():
		if _rect(h).has_point(p):
			return h
	return {}


func _unhandled_input(event: InputEvent) -> void:
	if not active or state == null:
		return
	var spots := visible_hotspots()
	if event is InputEventKey and event.pressed and not event.echo:
		var n := -1
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			n = event.keycode - KEY_1
		elif event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
			n = event.keycode - KEY_KP_1
		elif event.is_action_pressed("interact") and not spots.is_empty():
			n = 0
		if n >= 0 and n < spots.size():
			get_viewport().set_input_as_handled()
			hotspot_activated.emit(spots[n])
			return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		var p: Vector2 = get_global_transform().affine_inverse() * event.position
		var h := _hotspot_at(p)
		if not h.is_empty():
			get_viewport().set_input_as_handled()
			hotspot_activated.emit(h)


func _draw() -> void:
	if state == null:
		return
	var m: Dictionary = chapter.get("map", {})
	draw_rect(Rect2(Vector2.ZERO, map_size), Color(str(m.get("background_color", "#3b2a24"))))
	if bg_tex != null:
		draw_texture_rect(bg_tex, Rect2(Vector2.ZERO, map_size), false, Color(1, 1, 1, 0.55))
	draw_string(font, Vector2(40, 48), "去处", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#ffe0f0"))
	var spots := visible_hotspots()
	if spots.is_empty():
		draw_string(font, Vector2(40, 96), "眼下没有可去之处。", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#e0d0c8"))
		return
	var i := 0
	for h in spots:
		i += 1
		var r := _rect(h)
		var col := Color(str(h.get("color", "#a080c0")))
		draw_rect(r, Color(col, 0.7))
		draw_rect(r, Color(col.lightened(0.3), 1.0), false, 2.0)
		var marker := UiKit.art_icon(state.pack, "hotspot_" + ("hostile" if h.get("hostile", false) else str(h.get("kind", "object"))))
		var tx := 12.0
		if marker != null:
			draw_texture_rect(marker, Rect2(r.position + Vector2(8, 8), Vector2(28, 28)), false)
			tx = 44.0
		var label := "%d  %s" % [i, str(h.get("label", h.id))]
		draw_string(font, r.position + Vector2(tx, 28), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - tx - 8, 18, Color.WHITE)
		draw_string(font, r.position + Vector2(tx, r.size.y - 12), "点击进入", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffe0f0"))
