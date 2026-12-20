shader_type canvas_item;
// A conveyor belt's arrows and rollers (see Conveyor and ConveyorArrows),
// drawn on the GPU over all the belts: chevrons moving along it - over the
// edge into the next belt, flattening and darkening as they wrap round a
// roller - and the rollers it starts and ends with, over them. Every belt's
// arrows share this one material; the belt's shape comes in the UV of their
// rectangle (the tile, grown so arrows can run over its edge), and its clock
// and the stretch of belt the arrows show on are instance uniforms.

#include "res://game/tiles/conveyor_path.gdshaderinc"

const float BELT_SPEED = 32.0;
const vec3 BELT_COLOR = vec3(0.169, 0.188, 0.259);
const float BELT_HALF_WIDTH = 23.0;
const float RAIL_OFFSET = 27.5;
const float RAIL_WIDTH = 7.0;
const vec3 BOLT_COLOR = vec3(0.416, 0.463, 0.627);
const vec3 ARROW_COLOR = vec3(1.0, 0.702, 0.278);
const float ARROW_SPACING = 32.0;
const float ARROW_HALF_WIDTH = 12.0;
const float ARROW_HALF_LENGTH = 5.5;
const float ARROW_WIDTH = 6.0;
const vec3 ROLLER_COLOR = vec3(0.322, 0.365, 0.525);
const vec3 ROLLER_SHADE = vec3(0.165, 0.188, 0.267);
const vec3 ROLLER_SHINE = vec3(0.522, 0.569, 0.741);
const float ROLLER_WIDTH = 10.0;
const float WRAP_DISTANCE = 12.0;
const int END_CONTINUES = 1;  // (Conveyor.EndJoin.CONTINUES)

// Wall-clock seconds (TileClock).
uniform float now = 0.0;
instance uniform vec2 clock = vec2(0.0, -1.0);
// From where to where along the belt arrows show (Conveyor.arrow_span).
instance uniform vec2 span = vec2(0.0, 64.0);

varying vec2 local;
varying flat vec2 dir;
varying flat vec2 entry;
varying flat int start_joined;
varying flat int end_join;

void vertex() {
	local = VERTEX;
	int code = int(UV.x + 0.5);
	dir = side_vector(code & 3);
	entry = side_vector((code >> 2) & 3);
	start_joined = (code >> 4) & 1;
	end_join = code >> 5;
}

float chevron_distance(vec2 p, vec2 middle, vec2 forward, float half_length) {
	vec2 side = orth(forward);
	vec2 back = middle - forward * half_length;
	vec2 tip = middle + forward * half_length;
	return min(segment_distance(p, back + side * ARROW_HALF_WIDTH, tip),
		segment_distance(p, tip, back - side * ARROW_HALF_WIDTH)) - ARROW_WIDTH * 0.5;
}

// A roller across the belt at the tile's `side` edge, square to the tile:
// a drum - dark edges, lit in the middle with a shine along it - on axles.
vec4 roller(vec4 col, vec2 p, vec2 side, float px) {
	vec2 inward = -side;
	vec2 middle = vec2(HALF) + side * HALF + inward * ROLLER_WIDTH * 0.5;
	float reach = RAIL_OFFSET + RAIL_WIDTH * 0.5;
	vec2 q = vec2(dot(p - middle, orth(inward)), dot(p - middle, inward));
	col = over(col, ROLLER_SHADE, cover(box_distance(q, vec2(0.0), vec2(reach, ROLLER_WIDTH * 0.5)), px));
	col = over(col, ROLLER_COLOR, cover(box_distance(q, vec2(0.0), vec2(reach, ROLLER_WIDTH * 0.5 - 2.0)), px));
	col = over(col, ROLLER_SHINE, cover(box_distance(q, vec2(0.0, -1.0), vec2(reach, 0.75)), px));
	for (int end = -1; end <= 1; end += 2) {
		float axle = length(q - vec2(float(end) * reach, 0.0));
		col = over(col, ROLLER_SHADE, cover(axle - 3.0, px));
		col = over(col, BOLT_COLOR, cover(axle - 1.6, px));
	}
	return col;
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);
	float length_ = path_length(dir, entry);
	vec3 place = belt_place(p, dir, entry);
	// Arrows show only on this stretch of belt: cut off under the rollers.
	float shown = cover(max(span.x - place.x, place.x - span.y) * place.z, px)
		* cover(abs(place.y) - BELT_HALF_WIDTH, px);

	vec4 col = vec4(0.0);
	float time = tile_time(clock, now);
	float arrows = max(1.0, round(length_ / ARROW_SPACING));
	float phase = fract(time * BELT_SPEED / ARROW_SPACING);
	float start_roller = ROLLER_WIDTH * 0.5;
	float end_roller = length_ - ROLLER_WIDTH * 0.5;
	for (int k = 0; k < int(arrows); k++) {
		float s = (float(k) + phase) * length_ / arrows;
		// How far round a roller it has gone: 1 = flat on the belt, 0 = under it.
		float on_top = 1.0;
		if (start_joined == 0) {
			on_top = min(on_top, (s - start_roller) / WRAP_DISTANCE);
		}
		if (end_join != END_CONTINUES) {
			on_top = min(on_top, (end_roller - s) / WRAP_DISTANCE);
		}
		if (on_top <= 0.0) {
			continue;
		}
		on_top = min(on_top, 1.0);
		float half_length = ARROW_HALF_LENGTH * mix(0.15, 1.0, on_top);
		vec3 color = mix(ARROW_COLOR, BELT_COLOR, (1.0 - on_top) * 0.75);
		float dist = chevron_distance(p, path_point(s, 0.0, dir, entry), flow_at(s, dir, entry), half_length);
		col = over(col, color, cover(dist, px) * shown);
	}

	// Rollers, over the arrows going under them.
	if (start_joined == 0) {
		col = roller(col, p, entry, px);
	}
	if (end_join != END_CONTINUES) {
		col = roller(col, p, dir, px);
	}
	COLOR = unpremultiplied(col) * COLOR;
}
