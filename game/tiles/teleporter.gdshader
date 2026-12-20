shader_type canvas_item;
// A teleporter pad (see Teleporter), drawn whole on the GPU: a glowing ring
// with a swirl turning inside, a dashed ring turning the other way and a
// pulsing light in the middle, in the pad's own color. Every pad shares
// this one material; a pad's color and clock (switched off it stands still
// - see TileClock) are its instance uniforms.

#include "res://game/tiles/tile_shapes.gdshaderinc"

const int ARMS = 3;
const int DASHES = 10;
const vec3 PLATE_COLOR = vec3(0.11, 0.129, 0.2);

// Wall-clock seconds (TileClock).
uniform float now = 0.0;
instance uniform vec4 pad_color = vec4(1.0);
instance uniform vec2 clock = vec2(0.0, -1.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);
	float t = tile_time(clock, now);
	vec2 center = vec2(SIZE * 0.5);
	vec2 rel = p - center;
	float dist = length(rel);
	float pulse = 0.5 + 0.5 * sin(t * 4.0);
	vec3 color = pad_color.rgb;
	vec4 col = vec4(PLATE_COLOR, 1.0);
	col = over(col, color, (0.12 + 0.1 * pulse) * cover(dist - SIZE * 0.42, px));
	col = over(col, color * 0.4, 0.9 * cover(dist - SIZE * 0.3, px));

	// The swirl: arms curling in towards the middle, turning.
	float arm_dist = 1e5;
	for (int arm = 0; arm < ARMS; arm++) {
		vec2 last = center;
		for (int i = 0; i < 10; i++) {
			float s = float(i) / 9.0;
			float angle = -t * 3.0 + float(arm) * TAU / float(ARMS) + s * 2.6;
			vec2 point = center + vec2(cos(angle), sin(angle)) * SIZE * 0.28 * (1.0 - s * 0.85);
			if (i > 0) {
				arm_dist = min(arm_dist, segment_distance(p, last, point));
			}
			last = point;
		}
	}
	col = over(col, color + (1.0 - color) * 0.3, 0.85 * cover(arm_dist - 1.25, px));

	// Dashed outer ring turning the other way.
	float period = TAU / float(DASHES);
	float into = mod(atan(rel.y, rel.x) - t * 1.2, period);
	float dash = period * 0.55;
	// (how far from the dash along the ring - inside it < 0)
	float off_dash = (into < dash ? -min(into, dash - into) : min(into - dash, period - into)) * SIZE * 0.4;
	col = over(col, color, pad_color.a * cover(max(abs(dist - SIZE * 0.4) - 1.5, off_dash), px));

	col = over(col, vec3(1.0), 0.8 * cover(dist - (3.0 + pulse * 2.0), px));
	COLOR = unpremultiplied(col) * COLOR;
}
