shader_type canvas_item;
// A conveyor belt (see Conveyor), drawn whole on the GPU - all but its
// arrows and rollers (conveyor_arrows.gdshader): the belt, straight or
// curved, with seams moving along it and rails with bolts down its sides.
// Every belt shares this one material; a belt's shape comes in the UV of its
// rectangle, and its clock (switched off it stands still - see TileClock)
// is its instance uniform.

#include "res://game/tiles/conveyor_path.gdshaderinc"

const float BELT_SPEED = 32.0;
const vec3 BACKGROUND = vec3(0.106, 0.122, 0.18);
const vec3 BELT_COLOR = vec3(0.169, 0.188, 0.259);
const float BELT_HALF_WIDTH = 23.0;
const vec4 SEAM_COLOR = vec4(0.0, 0.0, 0.0, 0.18);
const float SEAM_SPACING = 16.0;
const vec3 RAIL_COLOR = vec3(0.271, 0.306, 0.431);
const float RAIL_OFFSET = 27.5;
const float RAIL_WIDTH = 7.0;
const vec3 BOLT_COLOR = vec3(0.416, 0.463, 0.627);

// Wall-clock seconds (TileClock).
uniform float now = 0.0;
instance uniform vec2 clock = vec2(0.0, -1.0);

varying vec2 local;
varying flat vec2 dir;
varying flat vec2 entry;

void vertex() {
	local = VERTEX;
	int code = int(UV.x + 0.5);
	dir = side_vector(code & 3);
	entry = side_vector((code >> 2) & 3);
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);
	bool curve = is_curve(dir, entry);
	float length_ = path_length(dir, entry);
	vec3 place = belt_place(p, dir, entry);
	float s = place.x;
	float lateral = place.y;

	// Under it all; on a curve, only under the bend - the rest is floor.
	vec4 col = vec4(0.0);
	float under = curve ? cover(length(p - curve_pivot(dir, entry)) - (SIZE - 0.5), px) : 1.0;
	col = over(col, BACKGROUND, under);
	float on_belt = cover(abs(lateral) - BELT_HALF_WIDTH, px);
	col = over(col, BELT_COLOR, on_belt);

	// Seams across the belt, moving along.
	float time = tile_time(clock, now);
	float seams = max(1.0, round(length_ / SEAM_SPACING));
	float phase = fract(time * BELT_SPEED / SEAM_SPACING);
	for (int k = -1; k <= int(seams); k++) {
		float along = abs(s - (float(k) + phase) * length_ / seams) * place.z;
		col = over_color(col, SEAM_COLOR, cover(along - 1.0, px) * on_belt);
	}

	// Rails along both sides, with bolts.
	col = over(col, RAIL_COLOR, cover(abs(abs(lateral) - RAIL_OFFSET) - RAIL_WIDTH * 0.5, px));
	for (int i = 0; i < 4; i++) {
		float at = (i % 2 == 0 ? 0.125 : 0.625) * length_;
		vec2 bolt = path_point(at, (i < 2 ? -1.0 : 1.0) * RAIL_OFFSET, dir, entry);
		col = over(col, BOLT_COLOR, cover(length(p - bolt) - 1.6, px));
	}
	COLOR = unpremultiplied(col) * COLOR;
}
