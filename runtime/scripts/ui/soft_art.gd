class_name SoftArt
extends RefCounted
## Character art without hard square edges: a feathered rounded mask (fading out toward the
## bottom) and, optionally, the flat studio backdrop the art was drawn on keyed out to transparent.
## The backdrop color is sampled from the image's top corners on the GPU, so nothing is decoded
## on the CPU and VRAM-compressed / atlas (cropped `full`) textures work the same.
##
## Masking is in control-local pixels, so the art must fill its rect (STRETCH_KEEP_ASPECT_COVERED).

const CODE := """
shader_type canvas_item;
uniform vec2 rect_size = vec2(100.0);
uniform vec2 key_uv_a = vec2(0.01, 0.01);
uniform vec2 key_uv_b = vec2(0.99, 0.01);
uniform float key_on = 1.0;
uniform float key_core = 0.3;
uniform float edge = 0.25;
uniform float bottom = 0.25;
uniform float flash = 0.0;
varying vec2 local;

void vertex() {
	local = VERTEX;
}

float keep(vec3 c, vec3 k) {
	return smoothstep(0.035, 0.09, distance(c, k));
}

void fragment() {
	vec4 m = COLOR;
	vec4 c = texture(TEXTURE, UV);
	vec2 p = clamp(local / rect_size, 0.0, 1.0);
	vec2 d = abs(p - 0.5) * 2.0;
	float r = pow(pow(d.x, 4.0) + pow(d.y, 4.0), 0.25);
	float a = 1.0 - smoothstep(1.0 - edge, 1.0, r);
	if (bottom > 0.0) {
		a *= smoothstep(0.0, bottom, 1.0 - p.y);
	}
	if (key_on > 0.5) {
		float k = min(keep(c.rgb, texture(TEXTURE, key_uv_a).rgb), keep(c.rgb, texture(TEXTURE, key_uv_b).rgb));
		a *= mix(1.0, k, smoothstep(key_core, key_core + 0.3, r));
	}
	c.rgb = mix(c.rgb, vec3(1.0, 0.35, 0.35), flash);
	COLOR = vec4(c.rgb, c.a * a) * m;
}
"""

static var _shader: Shader


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	return _shader


## `edge`: feather width as a fraction of the half-size; `bottom`: extra fade-out height at the
## foot; `key_core`: mask radius (0 centre .. 1 edge) inside which the backdrop is never keyed,
## so light clothes and hair in the middle of the figure stay opaque; key = false skips keying.
static func rect(tex: Texture2D, edge: float = 0.25, bottom: float = 0.25, key: bool = true, key_core: float = 0.3) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var mat := ShaderMaterial.new()
	mat.shader = shader()
	mat.set_shader_parameter("edge", edge)
	mat.set_shader_parameter("bottom", bottom)
	mat.set_shader_parameter("key_on", 1.0 if key else 0.0)
	mat.set_shader_parameter("key_core", key_core)
	var uv := key_uvs(tex)
	mat.set_shader_parameter("key_uv_a", uv[0])
	mat.set_shader_parameter("key_uv_b", uv[1])
	tr.material = mat
	# The rect is often unlaid-out when the material is created; keep the mask in sync every frame.
	var sync := func(): mat.set_shader_parameter("rect_size", tr.size.max(Vector2.ONE))
	tr.resized.connect(sync)
	tr.draw.connect(sync)
	sync.call()
	return tr


## UVs (in the texture actually bound to the shader) of two pixels just inside the top corners.
## An AtlasTexture is drawn from its atlas, so its region's corners are mapped into atlas space.
static func key_uvs(tex: Texture2D) -> Array:
	if tex is AtlasTexture and (tex as AtlasTexture).atlas != null:
		var at := tex as AtlasTexture
		var full := Vector2(at.atlas.get_size()).max(Vector2.ONE)
		var r := at.region
		return [(r.position + Vector2(3, 3)) / full, (r.position + Vector2(r.size.x - 3, 3)) / full]
	return [Vector2(0.01, 0.01), Vector2(0.99, 0.01)]


static func set_flash(tr: TextureRect, amount: float) -> void:
	if tr != null and tr.material is ShaderMaterial:
		(tr.material as ShaderMaterial).set_shader_parameter("flash", amount)
