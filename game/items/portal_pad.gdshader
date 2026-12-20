shader_type canvas_item;
// A portal (see PortalPad), drawn whole on the GPU: a swirling hole in the
// floor, seen at a slant (squashed to 3/4 its height), in its player's
// color. Every portal shares this one material; its color and clock are
// its instance uniforms, as a teleporter pad's.

#include "res://game/tiles/tile_shapes.gdshaderinc"

// Wall-clock seconds (TileClock).
uniform float now = 0.0;
instance uniform vec4 pad_color = vec4(1.0);
instance uniform vec2 clock = vec2(0.0, -1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	// In the hole's own (unsquashed) coordinates.
	vec2 q = (local - vec2(SIZE * 0.5)) / vec2(1.0, 0.75);
	float px = max(length(fwidth(q)) * 0.7071, 1e-3);
	float t = tile_time(clock, now);
	float dist = length(q);
	float pulse = 0.5 + 0.5 * sin(t * 5.0);
	vec3 color = pad_color.rgb;
	vec4 col = vec4(0.0);
	col = over(col, color, (0.25 + 0.15 * pulse) * cover(dist - SIZE * 0.44, px));
	col = over(col, vec3(0.04, 0.04, 0.08), 0.95 * cover(dist - SIZE * 0.34, px));
	// Arcs swirling round in it.
	float angle = atan(q.y, q.x);
	for (int i = 0; i < 3; i++) {
		float from = t * 3.0 + TAU * float(i) / 3.0;
		float radius = SIZE * (0.12 + 0.07 * float(i));
		float into = mod(angle - from, TAU);
		float off_arc = (into < 2.2 ? -min(into, 2.2 - into) : min(into - 2.2, TAU - into)) * radius;
		col = over(col, color + (1.0 - color) * 0.3, 0.9 * cover(max(abs(dist - radius) - 1.0, off_arc), px));
	}
	col = over(col, color, pad_color.a * cover(abs(dist - SIZE * 0.44) - 1.25, px));
	COLOR = unpremultiplied(col) * COLOR;
}
