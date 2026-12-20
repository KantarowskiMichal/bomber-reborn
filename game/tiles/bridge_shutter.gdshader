shader_type canvas_item;
// The shutter bridge (timed - see BridgeTile, BridgeLooks), drawn on the
// GPU: two ribbed steel halves with hazard stripes along the edges that
// meet, sliding apart into rails along the void, the time left lit along
// them. Joined up, the bridges' shutters are one shutter: two halves
// meeting along the whole group's middle - each tile draws its part.

#include "res://game/tiles/bridge_look.gdshaderinc"

varying vec2 local;

void vertex() {
	local = VERTEX;
}

// One half (`full`: x, y to z, w - the whole group's, `upper` or the lower
// one) - its part in this tile (`own`).
vec4 draw_half(vec4 col, vec2 d, vec4 full, bool upper, vec4 own, float top, float bottom, float px) {
	vec2 lo = max(full.xy, own.xy);
	vec2 hi = min(full.zw, own.zw);
	if (full.w - full.y < 0.5 || hi.x - lo.x < 0.5 || hi.y - lo.y < 0.5) {
		return col;
	}
	int mask = kin();
	int joined = runs_on(lo, hi, mask);
	float shade = clamp((d.y - top) / (bottom - top), 0.0, 1.0);
	col = over(col, mix(STEEL_TOP_LIGHT, STEEL_TOP, shade), cover(rect_distance(d, lo, hi, joined, 4.0), px));
	col = over_color(col, STEEL_RIM, cover(abs(open_rect_distance(d, lo, hi, joined, 4.0)) - 0.75, px));
	vec4 stripe = vec4(full.x + 3.0, upper ? full.w - 5.0 : full.y, full.z - 3.0, upper ? full.w : full.y + 5.0);
	// Ribs (every 8 px, running on across joined tiles).
	float rib_from = max(upper ? full.y + 3.0 : stripe.w + 2.0, lo.y);
	float rib_to = min(upper ? stripe.y - 2.0 : full.w - 3.0, hi.y);
	if (rib_to > rib_from + 1.0) {
		for (int i = 0; i < 2; i++) {
			float x = round((d.x - (i == 0 ? 0.0 : 1.5)) / 8.0) * 8.0;
			if (x > full.x + 3.0 && x < full.z - 3.0 && x >= lo.x && x < hi.x && x >= 0.0 && x < SIZE) {
				float along = cover(max(rib_from - d.y, d.y - rib_to), px);
				if (i == 0) {
					col = over(col, STEEL_FRONT, 0.55 * along * cover(abs(d.x - x) - 0.75, px));
				} else {
					col = over(col, vec3(1.0), 0.08 * along * cover(abs(d.x - x - 1.5) - 0.5, px));
				}
			}
		}
	}
	// Hazard stripes along the edges that meet.
	vec2 hazard_lo = max(stripe.xy, own.xy);
	vec2 hazard_hi = min(stripe.zw, own.zw);
	if (full.w - full.y > 6.0 && hazard_hi.x > hazard_lo.x && hazard_hi.y > hazard_lo.y) {
		float inside = in_box(d, hazard_lo, hazard_hi, px);
		col = over(col, HAZARD_DARK, inside);
		// (leaning strips, 2.6 px wide across, every 8)
		float u = d.x - (stripe.w - d.y);
		float strip = (abs(u - round(u / 8.0) * 8.0) - 1.3) * 0.7071;
		col = over(col, HAZARD, inside * cover(strip, px));
	}
	return col;
}

void fragment() {
	vec2 p = local;
	vec2 d = to_drawing(p);
	float px = max(fwidth(p.x), 1e-3);
	int mask = kin();
	float open = 0.0;  // 0: shut (up), 1: pulled into the rails
	if (motion.x >= 0.0) {
		float f = clamp(motion.x, 0.0, 1.0);
		open = f * f * (3.0 - 2.0 * f);
	} else if (motion.y >= 0.0) {
		open = 1.0 - ease_out_back(clamp(motion.y, 0.0, 1.0));
	} else if (!is_up()) {
		open = 1.0;
	}
	vec4 own = surface_rect(mask, vec4(2.0));
	// The whole group's halves (this tile draws its part of them).
	vec4 whole = vec4(group.xy + 2.0, group.xy + group.zw - 2.0);
	float top = whole.y + 4.0;
	float bottom = whole.w - 4.0;
	float middle = (top + bottom) * 0.5;
	float shut = 1.0 - clamp(open, 0.0, 1.0) + max(-open, 0.0) * 0.15;
	vec4 col = vec4(0.0);
	col = draw_half(col, d, vec4(whole.x, top, whole.z, top + (middle - top) * shut), true, own, top, bottom, px);
	col = draw_half(col, d, vec4(whole.x, bottom - (bottom - middle) * shut, whole.z, bottom), false, own, top, bottom, px);
	// Light through the gap as it parts.
	if (open > 0.02 && open < 0.98 && middle >= own.y && middle <= own.w) {
		float left = own.x + ((mask & SIDE_W) != 0 ? 0.0 : 2.0);
		float right = own.z - ((mask & SIDE_E) != 0 ? 0.0 : 2.0);
		col = over(col, CYAN, 0.35 * sin(open * PI) * in_box(d, vec2(left, middle - 1.0), vec2(right, middle + 1.0), px));
	}
	// The rails they slide into, the time left lit along them all.
	for (int i = 0; i < 2; i++) {
		int side = i == 0 ? SIDE_N : SIDE_S;
		if ((mask & side) == 0) {
			vec4 rail = rail_rect(side, 7.0);
			col = draw_rail(col, d, rail, px);
			col = draw_time_track(col, d, rail, (rail.y + rail.w) * 0.5, 2.0, true, px);
		}
	}
	COLOR = unpremultiplied(col) * COLOR;
}
