class_name SceneBackdrop
extends Control
## Full-screen scene background with a crossfade. ADV packs swap scene_bg / CG without a hard cut:
## the outgoing plate eases out while the incoming plate eases in. Missing art uses the slot's
## placeholder colour instead of snapping to empty.

const FADE := 0.48

var _slot := ""
var _tex: Texture2D
var _color := Color(0, 0, 0, 0)
var _fill_cache := Color(0, 0, 0, 0)
var _front_tex: TextureRect
var _back_tex: TextureRect
var _front_fill: ColorRect
var _back_fill: ColorRect
var _dim: ColorRect
var _tween: Tween

var texture: Texture2D:
	get:
		return _tex


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_fill = _fill(Color(0, 0, 0, 0))
	_front_fill = _fill(Color(0, 0, 0, 0))
	_back_tex = _plate()
	_front_tex = _plate()
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.04, 0.02, 0.06, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back_fill)
	add_child(_back_tex)
	add_child(_front_fill)
	add_child(_front_tex)
	add_child(_dim)


func has_backdrop() -> bool:
	return _tex != null or _color.a > 0.01


## Colour of the stage plate where 立绘 sit, for oval paper fill. Never white.
func sample_fill() -> Color:
	if _fill_cache.a > 0.01:
		return _fill_cache
	var c := UiKit.OVAL_FILL
	if _tex != null:
		c = UiKit.sample_scene_fill(_tex)
	elif _color.a > 0.01:
		c = Color(_color)
		c.a = 1.0
		if c.v > 0.72:
			c = c.darkened(0.45)
	_fill_cache = c
	return c


func show_slot(pack: ContentPack, slot_id: String) -> void:
	if slot_id == _slot:
		return
	UiKit.ui_sfx("transition")
	if slot_id == "":
		clear()
		return
	_slot = slot_id
	var tex: Texture2D = pack.art.texture(slot_id) if pack != null else null
	var col := Color(0, 0, 0, 0)
	if tex == null and pack != null:
		var hex := str(pack.art.resolve(slot_id).get("placeholder_color", ""))
		col = Color(hex) if hex != "" else Color("#1a0c12")
		col.a = 1.0
	_crossfade(tex, col)


func clear(animate := true) -> void:
	_slot = ""
	if not animate:
		_tex = null
		_color = Color(0, 0, 0, 0)
		_front_tex.texture = null
		_back_tex.texture = null
		_front_tex.modulate.a = 0.0
		_back_tex.modulate.a = 0.0
		_front_fill.color.a = 0.0
		_back_fill.color.a = 0.0
		_dim.color.a = 0.0
		_fill_cache = Color(0, 0, 0, 0)
		return
	_crossfade(null, Color(0, 0, 0, 0))


func _plate() -> TextureRect:
	var t := TextureRect.new()
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate.a = 0.0
	return t


func _fill(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _crossfade(tex: Texture2D, col: Color) -> void:
	_back_tex.texture = _front_tex.texture
	_back_tex.modulate = _front_tex.modulate
	_back_fill.color = _front_fill.color
	_front_tex.texture = tex
	_front_tex.modulate.a = 0.0
	_front_fill.color = Color(col, 0.0)
	_tex = tex
	_color = col
	_fill_cache = Color(0, 0, 0, 0)
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_dim, "color:a", 0.22, FADE * 0.45)
	_tween.tween_property(_back_tex, "modulate:a", 0.0, FADE)
	_tween.tween_property(_back_fill, "color:a", 0.0, FADE)
	if tex != null:
		_tween.tween_property(_front_tex, "modulate:a", 1.0, FADE)
	if col.a > 0.01:
		_tween.tween_property(_front_fill, "color:a", 1.0, FADE)
	_tween.chain().tween_property(_dim, "color:a", 0.0, FADE * 0.55)
