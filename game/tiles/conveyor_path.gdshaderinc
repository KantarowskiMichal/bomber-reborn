// A belt's path through its tile, as Conveyor's path math (path_point,
// flow_at...): straight across from the entry side, or on a curve a quarter
// circle round the tile corner between the entry side and the exit side.
// The belt's shape comes in the UV of its rectangle (see Conveyor.shape_code).

#include "res://game/tiles/tile_shapes.gdshaderinc"

const float HALF = 32.0;  // (SIZE / 2: also a curve's radius)

// Up, right, down, left (as Conveyor.SIDES).
vec2 side_vector(int code) {
	return code == 0 ? vec2(0.0, -1.0) : code == 1 ? vec2(1.0, 0.0) : code == 2 ? vec2(0.0, 1.0) : vec2(-1.0, 0.0);
}

// Vector2.orthogonal.
vec2 orth(vec2 v) {
	return vec2(v.y, -v.x);
}

// Vector2.rotated.
vec2 rotate(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

bool is_curve(vec2 dir, vec2 entry) {
	return entry != -dir;
}

float path_length(vec2 dir, vec2 entry) {
	return is_curve(dir, entry) ? PI * 0.5 * HALF : SIZE;
}

vec2 entry_middle(vec2 entry) {
	return vec2(HALF) + entry * HALF;
}

vec2 curve_pivot(vec2 dir, vec2 entry) {
	return vec2(HALF) + (entry + dir) * HALF;
}

// Which way a curve turns: 1 for a positive angle (towards (-y, x)), or -1.
float curve_turn(vec2 dir, vec2 entry) {
	return dot(orth(entry_middle(entry) - curve_pivot(dir, entry)), dir - entry) < 0.0 ? 1.0 : -1.0;
}

// Where `p` is on the belt: x = how far along its middle line (0 = the
// entry side), y = how far to the side (as path_point's lateral), and z =
// how far it goes for a step along the middle line (1 on a straight belt;
// on a curve, nearer the corner less - for measuring across in pixels).
vec3 belt_place(vec2 p, vec2 dir, vec2 entry) {
	vec2 from = entry_middle(entry);
	if (!is_curve(dir, entry)) {
		return vec3(dot(p - from, dir), dot(p - from, orth(dir)), 1.0);
	}
	vec2 start = from - curve_pivot(dir, entry);
	vec2 radial = p - curve_pivot(dir, entry);
	float turn = curve_turn(dir, entry);
	float angle = atan(start.x * radial.y - start.y * radial.x, dot(start, radial));
	float r = length(radial);
	return vec3(turn * angle * HALF, turn * (r - HALF), r / HALF);
}

// Conveyor.path_point.
vec2 path_point(float s, float lateral, vec2 dir, vec2 entry) {
	vec2 from = entry_middle(entry);
	if (!is_curve(dir, entry)) {
		return from + dir * s + orth(dir) * lateral;
	}
	float turn = curve_turn(dir, entry);
	vec2 radial = rotate(from - curve_pivot(dir, entry), turn * s / HALF);
	return curve_pivot(dir, entry) + normalize(radial) * (HALF + turn * lateral);
}

// The way the belt runs `s` along its middle line (Conveyor.flow_at there).
vec2 flow_at(float s, vec2 dir, vec2 entry) {
	if (!is_curve(dir, entry)) {
		return dir;
	}
	float turn = curve_turn(dir, entry);
	vec2 radial = normalize(rotate(entry_middle(entry) - curve_pivot(dir, entry), turn * s / HALF));
	return turn * vec2(-radial.y, radial.x);
}
