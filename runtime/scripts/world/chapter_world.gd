class_name ChapterWorld
extends Node2D
## Placeholder exploration map for a pack chapter: colored hotspots, the PC (player-controlled)
## and companions that follow according to their mode. Keyboard (WASD/arrows + E/Space) or tap.
##
## Out-of-combat follow modes: follow = trail behind; defend = stick close at the PC's side;
## attack = range ahead toward the nearest hostile hotspot if any, else trail.

signal hotspot_activated(hotspot: Dictionary)

const SPEED := 260.0
const INTERACT_RANGE := 70.0
const PC_RADIUS := 16.0

var state: GameState
var chapter := {}
var pc_pos := Vector2(640, 600)
var target_pos := Vector2.INF
var comp_pos := {}
var trail: Array[Vector2] = []
var active := true
var map_size := Vector2(1280, 720)
var nearest: Dictionary = {}
var font: Font
var bg_tex: Texture2D


func setup(p_state: GameState) -> void:
	state = p_state
	chapter = state.pack.chapter(state.chapter_id)
	var m: Dictionary = chapter.get("map", {})
	var sz: Array = m.get("size", [1280, 720])
	map_size = Vector2(sz[0], sz[1])
	if state.map_position != Vector2.ZERO:
		pc_pos = state.map_position
	else:
		var sp: Array = m.get("spawn", [map_size.x / 2, map_size.y - 100])
		pc_pos = Vector2(sp[0], sp[1])
	comp_pos.clear()
	trail.clear()
	font = ThemeDB.fallback_font
	bg_tex = state.pack.art.texture(str(m.get("background", ""))) if str(m.get("background", "")) != "" else null
	queue_redraw()


func visible_hotspots() -> Array:
	var out: Array = []
	for h in chapter.get("map", {}).get("hotspots", []):
		if Effects.check_all(state, h.get("requires", [])):
			out.append(h)
	return out


func _rect(h: Dictionary) -> Rect2:
	var r: Array = h.rect
	return Rect2(r[0], r[1], r[2], r[3])


func _process(delta: float) -> void:
	if state == null:
		return
	if active:
		var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if dir != Vector2.ZERO:
			target_pos = Vector2.INF
		elif target_pos != Vector2.INF:
			var to := target_pos - pc_pos
			if to.length() < 6:
				target_pos = Vector2.INF
			else:
				dir = to.normalized()
		if dir != Vector2.ZERO:
			pc_pos = (pc_pos + dir * SPEED * delta).clamp(Vector2(PC_RADIUS, PC_RADIUS), map_size - Vector2(PC_RADIUS, PC_RADIUS))
			if trail.is_empty() or trail[0].distance_to(pc_pos) > 8:
				trail.push_front(pc_pos)
				if trail.size() > 80:
					trail.resize(80)
		state.map_position = pc_pos
	_update_companions(delta)
	nearest = _nearest_hotspot()
	queue_redraw()


func _update_companions(delta: float) -> void:
	var i := 0
	for c in state.companions():
		i += 1
		var mode: String = state.companion_modes.get(c.id, "follow")
		var goal: Vector2
		match mode:
			"defend":
				goal = pc_pos + Vector2(-28 if i % 2 == 1 else 28, 8)
			"attack":
				var hostile := _nearest_hostile()
				goal = (pc_pos + (hostile - pc_pos).limit_length(110)) if hostile != Vector2.INF else _trail_point(i * 7)
				goal += Vector2(0, 20 * (i - 1))
			_:
				goal = _trail_point(i * 7)
		var cur: Vector2 = comp_pos.get(c.id, pc_pos + Vector2(-30 * i, 20))
		comp_pos[c.id] = cur.lerp(goal, clampf(delta * 6.0, 0, 1))


func _trail_point(idx: int) -> Vector2:
	if trail.size() > idx:
		return trail[idx]
	return pc_pos + Vector2(-26 * (idx / 7.0), 18)


func _nearest_hostile() -> Vector2:
	var best := Vector2.INF
	for h in visible_hotspots():
		if h.get("hostile", false):
			var c := _rect(h).get_center()
			if best == Vector2.INF or c.distance_to(pc_pos) < best.distance_to(pc_pos):
				best = c
	return best


func _nearest_hotspot() -> Dictionary:
	var best := {}
	var best_d := INTERACT_RANGE
	for h in visible_hotspots():
		var r := _rect(h).grow(4)
		var closest := pc_pos.clamp(r.position, r.end)
		var d := closest.distance_to(pc_pos)
		if d <= best_d:
			best_d = d
			best = h
	return best


func _unhandled_input(event: InputEvent) -> void:
	if not active or state == null:
		return
	if event.is_action_pressed("interact") and not nearest.is_empty():
		get_viewport().set_input_as_handled()
		hotspot_activated.emit(nearest)
	elif (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		var p: Vector2 = get_global_transform().affine_inverse() * event.position
		for h in visible_hotspots():
			if _rect(h).has_point(p):
				if not nearest.is_empty() and nearest.id == h.id:
					hotspot_activated.emit(h)
					return
				target_pos = _rect(h).get_center().clamp(Vector2.ZERO, map_size)
				target_pos = pc_pos.move_toward(target_pos, pc_pos.distance_to(target_pos) - 30)
				return
		target_pos = p


func _draw() -> void:
	if state == null:
		return
	var m: Dictionary = chapter.get("map", {})
	draw_rect(Rect2(Vector2.ZERO, map_size), Color(str(m.get("background_color", "#3b2a24"))))
	if bg_tex != null:
		draw_texture_rect(bg_tex, Rect2(Vector2.ZERO, map_size), false, Color(1, 1, 1, 0.55))
	for x in range(0, int(map_size.x), 80):
		draw_line(Vector2(x, 0), Vector2(x, map_size.y), Color(1, 1, 1, 0.03))
	for y in range(0, int(map_size.y), 80):
		draw_line(Vector2(0, y), Vector2(map_size.x, y), Color(1, 1, 1, 0.03))
	for h in visible_hotspots():
		var r := _rect(h)
		var col := Color(str(h.get("color", "#a080c0")))
		var is_near: bool = not nearest.is_empty() and nearest.id == h.id
		draw_rect(r, Color(col, 0.55 if not is_near else 0.85))
		draw_rect(r, Color(col.lightened(0.3), 1.0), false, 3.0 if is_near else 1.5)
		var marker := UiKit.art_icon(state.pack, "hotspot_" + ("hostile" if h.get("hostile", false) else str(h.get("kind", "object"))))
		var tx := 8.0
		if marker != null:
			draw_texture_rect(marker, Rect2(r.position + Vector2(6, 6), Vector2(26, 26)), false)
			tx = 36.0
		draw_string(font, r.position + Vector2(tx, 24), str(h.get("label", h.id)), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - tx - 4, 15, Color.WHITE)
		if is_near:
			draw_string(font, r.position + Vector2(8, r.size.y - 10), "[E] / 点击", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffe0f0"))  # zh-ok: keyboard key
	for c in state.companions():
		var p: Vector2 = comp_pos.get(c.id, pc_pos)
		var slot := state.pack.art_slot(state.pack.character_art_id(c.id, "portrait"))
		var col := Color(str(slot.placeholder_color)) if str(slot.placeholder_color) != "" else Color("#8fd3c7")
		draw_circle(p, 12, col)
		draw_arc(p, 14, 0, TAU, 24, Color.WHITE, 1.5)
		var mode: String = state.companion_modes.get(c.id, "follow")
		draw_string(font, p + Vector2(-30, -18), "%s·%s" % [c.name.split(" ")[0], Zh.mode(mode)], HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color("#e0f0ee"))
	draw_circle(pc_pos, PC_RADIUS, UiKit.ACCENT)
	draw_arc(pc_pos, PC_RADIUS + 3, 0, TAU, 32, Color.WHITE, 2.0)
	draw_string(font, pc_pos + Vector2(-40, -24), state.pc().name, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color.WHITE)
	if target_pos != Vector2.INF:
		draw_arc(target_pos, 8, 0, TAU, 16, Color(1, 1, 1, 0.5), 2.0)
