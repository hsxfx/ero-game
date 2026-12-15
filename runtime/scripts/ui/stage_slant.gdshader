shader_type canvas_item;
// Slight / lean of already-rasterized glyphs (CSS skewX-style).
// CJK stays on the upright Noto outlines — no faux-italic outline warp.
uniform float slant = 0.12;

void vertex() {
	// +8px keeps the left edge inside the box after the / lean.
	VERTEX.x += 8.0 - VERTEX.y * slant;
}
