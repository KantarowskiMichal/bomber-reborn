// What the bridge shaders (the hover pad, the shutter, hard light - see
// BridgeTile) share: the bridge's state, its colors, and the rails along
// the void a timed bridge has, with its time left lit along them.
//
// A bridge draws in "the drawing's frame": a timed one is drawn as if the
// way over were left-right - turned for up-down (`turned`; see
// BridgeTile._look_state, BridgeLooks).

#include "res://game/tiles/tile_shapes.gdshaderinc"

const int SIDE_N = 1;
const int SIDE_E = 2;
const int SIDE_S = 4;
const int SIDE_W = 8;

const vec3 STEEL_TOP = vec3(0.373, 0.424, 0.596);
const vec3 STEEL_TOP_LIGHT = vec3(0.447, 0.502, 0.671);
const vec3 STEEL_FRONT = vec3(0.165, 0.192, 0.314);
const vec4 STEEL_RIM = vec4(0.553, 0.604, 0.776, 0.55);
const vec3 BOLT = vec3(0.639, 0.686, 0.847);
const vec3 HAZARD = vec3(0.949, 0.714, 0.196);
const vec3 HAZARD_DARK = vec3(0.165, 0.176, 0.235);
const vec3 DANGER = vec3(1.0, 0.353, 0.353);
const vec3 SAFE = vec3(0.482, 0.847, 0.29);
const vec3 HOT = vec3(1.0, 0.604, 0.29);
const vec3 CYAN = vec3(0.29, 0.878, 0.949);
const vec3 VIOLET = vec3(0.42, 0.361, 1.0);
const vec3 VIOLET_LIGHT = vec3(0.702, 0.659, 1.0);

// Wall-clock seconds (TileClock): its moving details run on it.
uniform float now = 0.0;
// Flags (1: up, 2: the round's on, 4: turned), and the bridges next to it
// it joins up with (TileConnections bits, in the drawing's frame).
instance uniform vec2 shape = vec2(1.0, 0.0);
// Falling away, coming back, cracking: 0..1 through it (-1: not happening);
// and the share of its time (up or gone) left.
instance uniform vec4 motion = vec4(-1.0, -1.0, -1.0, 1.0);
// About to go, about to come back: 0..1 (0: not yet).
instance uniform vec2 warning = vec2(0.0);
// The cells of the bridges it's joined up with, it too, in the drawing's
// frame (from its own corner): position, size.
instance uniform vec4 group = vec4(0.0, 0.0, 64.0, 64.0);

bool is_up() {
	return (int(shape.x) & 1) != 0;
}

bool is_running() {
	return (int(shape.x) & 2) != 0;
}

bool is_turned() {
	return (int(shape.x) & 4) != 0;
}

int kin() {
	return int(shape.y);
}

// A point of the tile in the drawing's frame.
vec2 to_drawing(vec2 p) {
	return is_turned() ? vec2(p.y, SIZE - p.x) : p;
}

// The arena's coordinates turned like the drawing, less the drawing's own:
// drawing + frame = a place in them (for patterns running on across tiles).
vec2 drawing_frame(vec2 origin) {
	return is_turned() ? vec2(origin.y, -origin.x - SIZE) : origin;
}

float ease_out_back(float t) {
	float k = 1.70158;
	float u = t - 1.0;
	return 1.0 + (k + 1.0) * u * u * u + k * u * u;
}

// How much of the pixel at `p` the box from `lo` to `hi` covers (none if
// it's empty).
float in_box(vec2 p, vec2 lo, vec2 hi, float px) {
	return cover(box_distance(p, (lo + hi) * 0.5, (hi - lo) * 0.5), px);
}

// The part of the tile a surface covers - from x to z, y to w: inset by
// `insets` (left, top, right, bottom) on the sides not joined (`mask`).
vec4 surface_rect(int mask, vec4 insets) {
	return vec4((mask & SIDE_W) != 0 ? 0.0 : insets.x, (mask & SIDE_N) != 0 ? 0.0 : insets.y,
		(mask & SIDE_E) != 0 ? SIZE : SIZE - insets.z, (mask & SIDE_S) != 0 ? SIZE : SIZE - insets.w);
}

// The sides of `box` (lo, hi: part of a group's shape, in this tile) where
// it runs on into the next tile of the group.
int runs_on(vec2 lo, vec2 hi, int mask) {
	int joined = 0;
	if ((mask & SIDE_N) != 0 && lo.y <= 0.01) joined |= SIDE_N;
	if ((mask & SIDE_S) != 0 && hi.y >= SIZE - 0.01) joined |= SIDE_S;
	if ((mask & SIDE_W) != 0 && lo.x <= 0.01) joined |= SIDE_W;
	if ((mask & SIDE_E) != 0 && hi.x >= SIZE - 0.01) joined |= SIDE_E;
	return joined;
}

// The color of its time left: green while there's time, then amber to red
// (cyan while it's gone).
vec3 time_color() {
	if (!is_up()) {
		return CYAN;
	}
	return warning.x > 0.0 ? mix(HAZARD, DANGER, warning.x) : SAFE;
}

// Blinking off just now (faster and faster before it changes).
bool blinking() {
	float warn = is_up() ? warning.x : warning.y;
	return warn > 0.0 && sin(now * (8.0 + warn * 30.0)) < 0.0;
}

// A bar along an open side (`side`: SIDE_N or SIDE_S), `height` thick, its ends
// rounded where the bridge doesn't go on. Gives where it is (lo, hi).
vec4 rail_rect(int side, float height) {
	vec4 rect = surface_rect(kin(), vec4(2.0));
	float y = side == SIDE_N ? rect.y : rect.w - height;
	return vec4(rect.x, y, rect.z, y + height);
}

vec4 draw_rail(vec4 col, vec2 d, vec4 rail, float px) {
	int joined = kin() & (SIDE_E | SIDE_W);
	float r = (rail.w - rail.y) * 0.5;
	col = over(col, vec3(0.0), 0.3 * cover(rect_distance(d - vec2(0.0, 2.0), rail.xy, rail.zw, joined, r), px));
	col = over(col, STEEL_FRONT, cover(rect_distance(d, rail.xy, rail.zw, joined, r), px));
	return over_color(col, STEEL_RIM, cover(abs(open_rect_distance(d, rail.xy, rail.zw, joined, r)) - 0.5, px));
}

// The time left, lit along the rails of the whole group - this tile's part
// of it, on `rail`, at `y`, `height` thick; in a dark groove, or not.
vec4 draw_time_track(vec4 col, vec2 d, vec4 rail, float y, float height, bool groove, float px) {
	float from = group.x + 4.0;
	float end = group.x + group.z - 4.0;
	float x0 = max(from, rail.x);
	if (groove) {
		col = over(col, vec3(0.0), 0.5 * in_box(d, vec2(x0, y - height * 0.5), vec2(min(end, rail.z), y + height * 0.5), px));
	}
	if (!is_running() || blinking()) {
		return col;
	}
	float x1 = min(from + (end - from) * motion.w, rail.z);
	if (x1 <= x0) {
		return col;
	}
	vec3 color = time_color();
	if (groove) {
		col = over(col, color, 0.25 * in_box(d, vec2(x0, y - height * 0.5 - 1.5), vec2(x1, y + height * 0.5 + 1.5), px));
		return over(col, color, in_box(d, vec2(x0, y - height * 0.5), vec2(x1, y + height * 0.5), px));
	}
	return over(col, color, 0.8 * in_box(d, vec2(x0, y - height * 0.5), vec2(x1, y + height * 0.5), px));
}
