class_name CombatStage
extends Control
## Side-view battle stage above the combat roster: the fight's scene background, the party lined
## up on the left facing the foes on the right. Distance is the engagement model made visible:
## combatants locked in melee step up to the centre line, everyone else (archers, casters, the
## wounded who withdrew) stands back in the second rank, and two lines with nobody engaged stand
## apart. Purely presentational; tapping a foe picks it as the PC's target.
##
## Art per figure, best first: `full` body -> portrait bust -> own token -> drawn silhouette.
## Everything resolves through the pack's ArtResolver, so a missing file degrades, never fails.

signal target_clicked(cid: String)

const RANK_ORDER := {"tank": 0, "damage": 1, "control": 2, "support": 3, "healer": 4}
const PARTY_GLOW := Color("#5ac08a")
const FOE_GLOW := Color("#e05a6a")
## Approach rate (1/s) of a figure walking to a new spot.
const MOVE_RATE := 7.0

var pack: ContentPack
var cb: Combat
var selected := ""
var targetable := false
var _bg: TextureRect
var _figs := {}
var _layer: Control
var _links: Array = []
var _fh := 120.0
static var _vignette: GradientTexture2D


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.modulate = Color(0.62, 0.58, 0.68)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)
	var vig := TextureRect.new()
	vig.texture = vignette()
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vig)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.draw.connect(_draw_links)
	add_child(_layer)
	resized.connect(func(): _place(true))


static func vignette() -> GradientTexture2D:
	if _vignette == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.05, 0.03, 0.08, 0.0))
		g.set_color(1, Color(0.05, 0.03, 0.08, 0.9))
		g.add_point(0.55, Color(0.05, 0.03, 0.08, 0.15))
		_vignette = GradientTexture2D.new()
		_vignette.gradient = g
		_vignette.fill = GradientTexture2D.FILL_RADIAL
		_vignette.fill_from = Vector2(0.5, 0.42)
		_vignette.fill_to = Vector2(1.05, 1.0)
		_vignette.width = 128
		_vignette.height = 64
	return _vignette


## `bg_slot`: the combat node's scene_bg (else the chapter map background); "" keeps a dark stage.
func setup(p_cb: Combat, p_pack: ContentPack, bg_slot: String) -> void:
	cb = p_cb
	pack = p_pack
	for f in _figs.values():
		f.queue_free()
	_figs.clear()
	_bg.texture = pack.art.texture(bg_slot) if bg_slot != "" else null


func refresh(p_selected: String, p_targetable: bool) -> void:
	if cb == null:
		return
	selected = p_selected
	targetable = p_targetable
	var cur := cb.current()
	var seen := {}
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c == null or (c.dead and not c.is_party()):
			continue
		seen[cid] = true
		var f: Fig = _figs.get(cid)
		if f == null:
			f = Fig.new(self, c)
			_figs[cid] = f
			_layer.add_child(f)
		f.update(c, cur == c and cb.outcome == "", targetable and not c.is_party() and c.is_conscious(), selected == cid)
	for cid in _figs.keys():
		if not seen.has(cid):
			_figs[cid].leave()
			_figs.erase(cid)
	_place(false)


## Front-to-back order of one side: engaged first, then the party by role (tanks forward,
## healers at the back) and foes by turn order.
func _ranks(party: bool) -> Array:
	var out: Array = []
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c != null and _figs.has(cid) and c.is_party() == party:
			out.append(c)
	var idx := {}
	for i in out.size():
		idx[out[i].id] = i
	out.sort_custom(func(a: Creature, b: Creature) -> bool:
		var ea: bool = cb.is_engaged(a) and a.is_conscious()
		var eb: bool = cb.is_engaged(b) and b.is_conscious()
		if ea != eb:
			return ea
		if party:
			var ra := int(RANK_ORDER.get(CompanionAI.role_of(a), 2))
			var rb := int(RANK_ORDER.get(CompanionAI.role_of(b), 2))
			if ra != rb:
				return ra < rb
		return idx[a.id] < idx[b.id])
	return out


## Figure height: the stage height, or less when the larger side would not fit across half the
## width (portrait phones); everything else scales from it.
func fig_h() -> float:
	return _fh


func _fit(per_side: int) -> void:
	var by_w := size.x / 2.0 / (1.3 + 0.7 * maxf(per_side - 1, 0)) / 0.62
	_fh = maxf(minf(size.y - Fig.FOOT - 6.0, by_w), 40.0)


func _place(snap: bool) -> void:
	if cb == null or size.x <= 0:
		return
	_fit(maxi(_ranks(true).size(), _ranks(false).size()))
	var sw := fig_h() * 0.62
	var any_engaged := false
	for cid in cb.order:
		var c := cb.by_id(cid)
		if c != null and c.is_conscious() and cb.is_engaged(c):
			any_engaged = true
	_links.clear()
	for party in [true, false]:
		var line := _ranks(party)
		var engaged := line.filter(func(c): return c.is_conscious() and cb.is_engaged(c)).size()
		var front := sw * (0.34 if any_engaged else 0.95)
		var back := sw * 0.5 if engaged > 0 and engaged < line.size() else 0.0
		var avail := size.x / 2.0 - front - back - sw * 0.45
		var step := clampf(avail / maxf(line.size() - 1, 1), sw * 0.3, sw * 0.9)
		for i in line.size():
			var c: Creature = line[i]
			var off := front + i * step + (back if i >= engaged else 0.0)
			var x := size.x / 2.0 + (-off if party else off)
			var f: Fig = _figs[c.id]
			f.home = Vector2(x, 0)
			f.fit_name(minf(step if line.size() > 1 else sw * 1.2, front * 2.0) if i == 0 else step)
			f.z_index = line.size() - i
			if snap or f.fresh:
				f.at = f.home
				f.fresh = false
	for cid in cb.order:
		var a := cb.by_id(cid)
		if a == null or not a.is_party() or not a.is_conscious():
			continue
		for o in cb.engaged_with(a):
			if _figs.has(a.id) and _figs.has(o.id):
				_links.append([_figs[a.id], _figs[o.id]])
	_layer.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := false
	var k := 1.0 - exp(-MOVE_RATE * delta)
	for f in _figs.values():
		if f.tick(delta, k):
			moving = true
	if moving or not _links.is_empty():
		_layer.queue_redraw()


## Thin red ties between melee pairs, at chest height, so who is locked with whom reads at a glance.
func _draw_links() -> void:
	var y := size.y - Fig.FOOT - fig_h() * 0.45
	for pair in _links:
		var a: Fig = pair[0]
		var b: Fig = pair[1]
		var p := Vector2(a.at.x, y)
		var q := Vector2(b.at.x, y)
		_layer.draw_line(p, q, Color(0.95, 0.35, 0.4, 0.55), 2.0, true)
		_layer.draw_circle((p + q) / 2.0, 3.5, Color(0.95, 0.35, 0.4, 0.8))


func pick(cid: String) -> void:
	target_clicked.emit(cid)


## One combatant: art standing on a ground shadow, a turn / target ring at its feet, and a slim
## health bar with the short name under it. Positioned by its centre-bottom (`at`).
class Fig:
	extends Control

	const FOOT := 30.0

	var stage: CombatStage
	var cid := ""
	var party := false
	var at := Vector2.ZERO
	var home := Vector2.ZERO
	var fresh := true
	var art: Control
	var art_tex: TextureRect
	var hp_bar: ProgressBar
	var name_l: Label
	var full_name := ""
	var kind := "silhouette"
	var tint := Color("#6a5a7a")
	var current := false
	var target := false
	var can_pick := false
	var down := false
	var last_hp := -1
	var flash := 0.0
	var leaving := false

	func _init(p_stage: CombatStage, c: Creature) -> void:
		stage = p_stage
		cid = c.id
		party = c.is_party()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pack := stage.pack
		var char_id := c.id.split("#")[0]
		var full_id := pack.character_art_id(char_id, "full")
		var por_id := pack.character_art_id(char_id, "portrait")
		var tok_id := pack.character_art_id(char_id, "token")
		var full_r := pack.art_slot(full_id)
		var por_r := pack.art_slot(por_id)
		var tok_r := pack.art_slot(tok_id)
		var tex: Texture2D = null
		if str(full_r.fallback) in ["exact", "default"]:
			tex = pack.art.texture(full_id)
			kind = "full"
		if tex == null and str(por_r.fallback) != "placeholder":
			tex = pack.art.texture(por_id)
			kind = "bust"
		if tex == null and str(tok_r.fallback) in ["exact", "default"]:
			tex = pack.art.texture(tok_id)
			kind = "token"
		if tex == null:
			kind = "silhouette"
			var pc := str(por_r.get("placeholder_color", ""))
			tint = Color(pc) if pc != "" else (Color("#4f7f6a") if party else Color("#7f4f5a"))
		elif kind == "token":
			art_tex = TextureRect.new()
			art_tex.texture = tex
			art_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		else:
			art_tex = SoftArt.rect(tex, 0.12 if kind == "full" else 0.3, 0.1 if kind == "full" else 0.35, true, 0.0 if kind == "full" else 0.25)
		art = art_tex if art_tex != null else Control.new()
		art.mouse_filter = Control.MOUSE_FILTER_STOP
		art.gui_input.connect(_on_input)
		add_child(art)
		hp_bar = ProgressBar.new()
		hp_bar.show_percentage = false
		hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_bar.add_theme_stylebox_override("background", UiKit.style(Color(0.08, 0.05, 0.1, 0.85), 3, Color.TRANSPARENT, 0))
		hp_bar.add_theme_stylebox_override("fill", UiKit.style(CombatStage.PARTY_GLOW if party else Color("#d04a6a"), 3, Color.TRANSPARENT, 0))
		add_child(hp_bar)
		full_name = c.name.split(" ")[0].split("·")[0]
		name_l = UiKit.label(full_name, 12, UiKit.TEXT)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.08))
		name_l.add_theme_constant_override("outline_size", 4)
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(name_l)
		modulate.a = 0.0

	func update(c: Creature, is_cur: bool, pickable: bool, is_target: bool) -> void:
		current = is_cur
		can_pick = pickable
		target = is_target
		down = not c.is_conscious()
		if last_hp >= 0 and c.hp < last_hp:
			flash = 1.0
		last_hp = c.hp
		hp_bar.max_value = maxi(c.max_hp, 1)
		hp_bar.value = maxi(c.hp, 0)
		art.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if pickable else Control.CURSOR_ARROW
		tooltip_text = "%s  生命 %d/%d" % [c.name, maxi(c.hp, 0), c.max_hp]
		art.tooltip_text = tooltip_text
		queue_redraw()

	## Shortens the name to the room before the next figure, keeping its last character
	## (the 甲 / 乙 that tells look-alike foes apart).
	func fit_name(room: float) -> void:
		var fit := maxi(int(room / 12.5), 3)
		name_l.text = full_name if full_name.length() <= fit else full_name.substr(0, fit - 2) + "…" + full_name.right(1)

	func leave() -> void:
		leaving = true
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 0.0, 0.35)
		tw.tween_callback(queue_free)

	func _on_input(e: InputEvent) -> void:
		var tap: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed)
		if tap and can_pick:
			stage.pick(cid)
			art.accept_event()

	## Moves toward `home`, fades in, decays the hit flash; true while still moving.
	func tick(delta: float, k: float) -> bool:
		var moving := at.distance_to(home) > 0.5
		at = at.lerp(home, k) if moving else home
		if not leaving:
			modulate.a = minf(modulate.a + delta * 4.0, 1.0)
		var shake := 0.0
		if flash > 0.0:
			flash = maxf(flash - delta * 2.5, 0.0)
			shake = sin(flash * 40.0) * 5.0 * flash
			SoftArt.set_flash(art_tex, flash * 0.6)
		_layout(shake)
		return moving

	func _layout(shake: float) -> void:
		var h := stage.fig_h()
		var ground := stage.size.y - FOOT
		var w := h * 0.75
		size = Vector2(w, stage.size.y)
		position = Vector2(at.x - w / 2.0 + shake, 0)
		var sink := h * 0.08 if down else 0.0
		var lift := -4.0 if current else 0.0
		match kind:
			"full":
				art.size = Vector2(w, h)
			"bust":
				art.size = Vector2(h * 0.72, h * 0.8)
			"token":
				art.size = Vector2(h * 0.55, h * 0.55)
			_:
				art.size = Vector2(h * 0.5, h * 0.8)
		var foot_gap := h * 0.12 if kind == "token" else 0.0
		art.position = Vector2((w - art.size.x) / 2.0, ground - art.size.y - foot_gap + sink + lift)
		art.modulate = Color(0.5, 0.5, 0.56, 0.75) if down else Color.WHITE
		var bw := clampf(w * 0.7, 40.0, 120.0)
		hp_bar.size = Vector2(bw, 6)
		hp_bar.custom_minimum_size = Vector2(0, 6)
		hp_bar.position = Vector2((w - bw) / 2.0, ground + 4.0)
		name_l.size = Vector2(w + 40.0, 16.0)
		name_l.position = Vector2(-20.0, ground + 11.0)
		queue_redraw()

	func _draw() -> void:
		var h := stage.fig_h()
		var w := h * 0.75
		var foot := Vector2(w / 2.0, stage.size.y - FOOT)
		var r := w * 0.36
		draw_set_transform(foot, 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.45))
		if current:
			draw_arc(Vector2.ZERO, r * 1.05, 0, TAU, 48, UiKit.ACCENT, 4.0, true)
		elif target:
			draw_arc(Vector2.ZERO, r * 1.05, 0, TAU, 48, CombatStage.FOE_GLOW, 4.0, true)
		elif can_pick:
			draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(CombatStage.FOE_GLOW, 0.45), 2.0, true)
		draw_set_transform(Vector2.ZERO)
		if kind == "silhouette":
			var fill := Color(0.06, 0.04, 0.08, 0.9)
			var rim := Color(tint.lightened(0.25), 0.7 if not down else 0.35)
			var a: Rect2 = Rect2(art.position, art.size)
			var head := a.size.x * 0.24
			var hc := Vector2(a.get_center().x, a.position.y + head)
			draw_circle(hc, head + 1.5, rim)
			draw_circle(hc, head, fill)
			var body := Rect2(a.position.x + a.size.x * 0.1, a.position.y + head * 2.15, a.size.x * 0.8, a.size.y - head * 2.15)
			var sb := UiKit.style(fill, int(a.size.x * 0.32))
			sb.border_color = rim
			sb.set_border_width_all(2)
			sb.border_width_bottom = 0
			draw_style_box(sb, body)
		if target:
			var f2 := UiKit.ui_font()
			var top := art.position.y - 6.0
			draw_string(f2, Vector2(0, top), "◎ 目标", HORIZONTAL_ALIGNMENT_CENTER, w, 13, CombatStage.FOE_GLOW)
