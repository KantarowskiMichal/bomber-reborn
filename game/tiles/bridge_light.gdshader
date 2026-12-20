shader_type canvas_item;
// The hard light bridge (timed - see BridgeTile, BridgeLooks), drawn on the
// GPU: a glowing panel thrown between emitters along the void, a grid on it
// and shimmer drifting across. Joined up, the bridges' panels are one panel:
// it folds away into a line along the whole group's middle, and opens out
// of it again. Its grid and shimmer run on across the tiles (laid out in the
// arena's coordinates: `frame`), and the time left lights the emitters
// along it all; gone, it crackles between them before it's back.

#include "res://game/tiles/bridge_look.gdshaderinc"

// How far apart its grid lines are, and its shimmer bands (and how they lean).
const float LIGHT_GRID = 16.0;
const float SHIMMER_SPACING = 48.0;
const float SHIMMER_LEAN = 0.3;
const float SHIMMER_SPEED = 26.0;
const float SHIMMER_WIDTH = 5.0;

varying vec2 local;
varying flat vec2 frame;

void vertex() {
	local = VERTEX;
	frame = drawing_frame(tile_origin(MODEL_MATRIX));
}

// This tile's part of the panel: lo to hi.
vec4 draw_panel(vec4 col, vec2 d, vec2 lo, vec2 hi, float alpha, float px) {
	int joined = runs_on(lo, hi, kin());
	col = over(col, VIOLET, 0.42 * alpha * cover(rect_distance(d, lo, hi, joined, 4.0), px));
	vec2 grow_lo = vec2((joined & SIDE_W) != 0 ? 0.0 : 3.0, (joined & SIDE_N) != 0 ? 0.0 : 3.0);
	vec2 grow_hi = vec2((joined & SIDE_E) != 0 ? 0.0 : 3.0, (joined & SIDE_S) != 0 ? 0.0 : 3.0);
	col = over(col, VIOLET_LIGHT, 0.1 * alpha * cover(rect_distance(d, lo + grow_lo, hi - grow_hi, joined, 2.0), px));
	// Inside its glowing edge (right up to the tile's side where it runs on).
	vec2 in_lo = lo + grow_lo * (2.0 / 3.0);
	vec2 in_hi = hi - grow_hi * (2.0 / 3.0);
	float inside = in_box(d, in_lo, in_hi, px);
	// (the tiles' sides are grid lines too: the tile past them draws those)
	float grid = 0.0;
	float gy = round(d.y / LIGHT_GRID) * LIGHT_GRID;
	if (gy >= in_lo.y && gy <= in_hi.y && gy < SIZE && (gy > 0.0 || (joined & SIDE_N) != 0)) {
		grid = max(grid, cover(abs(d.y - gy) - 0.5, px));
	}
	float gx = round(d.x / LIGHT_GRID) * LIGHT_GRID;
	if (gx >= in_lo.x && gx <= in_hi.x && gx < SIZE && (gx > 0.0 || (joined & SIDE_W) != 0)) {
		grid = max(grid, cover(abs(d.x - gx) - 0.5, px));
	}
	col = over(col, VIOLET_LIGHT, 0.14 * alpha * grid * inside);
	// Shimmer: bands leaning across it, drifting along - each a line
	// x + lean * y = const in the arena's (turned) coordinates.
	vec2 at = d + frame;
	float u = at.x + SHIMMER_LEAN * at.y - mod(now * SHIMMER_SPEED, SHIMMER_SPACING);
	float band = abs(u - round(u / SHIMMER_SPACING) * SHIMMER_SPACING) / sqrt(1.0 + SHIMMER_LEAN * SHIMMER_LEAN);
	col = over(col, vec3(1.0), 0.16 * alpha * inside * cover(band - SHIMMER_WIDTH * 0.5, px));
	return over(col, VIOLET_LIGHT, 0.9 * alpha * cover(abs(open_rect_distance(d, lo, hi, joined, 4.0)) - 1.0, px));
}

// Gone, about to be back: crackling between the emitters - each bolt runs
// on across the tiles it crosses (`own`: lo, hi).
vec4 draw_crackle(vec4 col, vec2 d, float back, vec4 own, float px) {
	for (int i = 0; i < 3; i++) {
		float x = 12.0 + float(i) * 20.0;
		float across = x + frame.x;
		if (sin(now * 40.0 + across * 0.7) <= 0.3) {
			continue;
		}
		// The bolt bends every 8 px down (and at its ends).
		float dist = 1e5;
		float step = floor(d.y / 8.0) * 8.0;
		for (int j = -1; j <= 1; j++) {
			float ya = clamp(step + float(j) * 8.0, own.y, own.w);
			float yb = clamp(step + float(j + 1) * 8.0, own.y, own.w);
			if (yb <= ya) {
				continue;
			}
			vec2 a = vec2(x + sin(now * 60.0 + (ya + frame.y) * 0.35 + across) * 3.0 * back, ya);
			vec2 b = vec2(x + sin(now * 60.0 + (yb + frame.y) * 0.35 + across) * 3.0 * back, yb);
			dist = min(dist, segment_distance(d, a, b));
		}
		col = over(col, VIOLET_LIGHT, back * 0.8 * cover(dist - 0.6, px));
	}
	return col;
}

void fragment() {
	vec2 p = local;
	vec2 d = to_drawing(p);
	float px = max(fwidth(p.x), 1e-3);
	float t = now;
	int mask = kin();
	float height = 1.0;  // of the panel (it folds into a line along its middle)
	float alpha = 1.0;
	bool moving = motion.x >= 0.0 || motion.y >= 0.0;
	if (motion.x >= 0.0) {
		float f = clamp(motion.x * 1.4, 0.0, 1.0);
		height = 1.0 - f * f;
		alpha = 1.0 - max(f - 0.6, 0.0) / 0.4;
	} else if (motion.y >= 0.0) {
		height = ease_out_back(clamp(motion.y, 0.0, 1.0));
	} else if (!is_up()) {
		height = 0.0;
	}
	float warn = is_up() ? warning.x : 0.0;
	if (warn > 0.0) {
		alpha *= 0.6 + 0.4 * (0.5 + 0.5 * cos(t * (8.0 + warn * 34.0)));
	}
	// The whole group's panel, and this tile's part of it.
	vec4 panel = vec4(group.xy + vec2(4.0, 8.0), group.xy + group.zw - vec2(4.0, 8.0));
	vec4 own = surface_rect(mask, vec4(4.0, 8.0, 4.0, 8.0));
	float back = is_up() ? 0.0 : warning.y;
	vec4 col = vec4(0.0);
	if (height <= 0.0) {
		if (back > 0.0) {
			col = draw_crackle(col, d, back, own, px);
		}
	} else {
		float middle = (panel.y + panel.w) * 0.5;
		float half_height = (panel.w - panel.y) * 0.5 * height;
		vec2 lo = max(vec2(panel.x, middle - half_height), own.xy);
		vec2 hi = min(vec2(panel.z, middle + half_height), own.zw);
		if (hi.x - lo.x > 0.1 && hi.y - lo.y > 0.1) {
			col = draw_panel(col, d, lo, hi, alpha, px);
		}
		if (moving && middle >= own.y && middle <= own.w) {
			col = over(col, vec3(1.0), 0.8 * (1.0 - height) * in_box(d, vec2(own.x, middle - 1.0), vec2(own.z, middle + 1.0), px));
		}
	}
	// The emitters along the void, the time left lit along them all.
	for (int i = 0; i < 2; i++) {
		int side = i == 0 ? SIDE_N : SIDE_S;
		if ((mask & side) != 0) {
			continue;
		}
		vec4 rail = rail_rect(side, 6.0);
		col = draw_rail(col, d, rail, px);
		float y = (rail.y + rail.w) * 0.5;
		for (int n = 0; n < 4; n++) {
			float nx = 8.0 + float(n) * 16.0;
			float lit = is_up() ? 0.55 + 0.45 * sin(t * 3.0 + (nx + frame.x) * 0.1) : 0.25 + back * 0.75;
			float dist = length(d - vec2(nx, y));
			col = over(col, VIOLET, 0.25 * lit * cover(dist - 4.0, px));
			col = over(col, VIOLET_LIGHT, min(lit, 1.0) * cover(dist - 1.8, px));
		}
		col = draw_time_track(col, d, rail, y + (side == SIDE_N ? 2.0 : -2.0), 1.5, false, px);
	}
	COLOR = unpremultiplied(col) * COLOR;
}
