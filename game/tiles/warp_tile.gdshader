shader_type canvas_item;
// A warp field (see WarpTile), drawn whole on the GPU: the field in its
// group's shape with light rippling across it (in arena space, so it
// carries on across the field's tiles), sparks drifting up through it, and
// its rim pulsing. Every warp tile shares this one material; a tile says
// which of its sides join the field through the UV of its rectangle.

#include "res://game/tiles/tile_shapes.gdshaderinc"

const float INSET = 2.0;
const float RADIUS = 8.0;
const int SPARKS = 4;
const vec3 FLOOR_COLOR = vec3(0.149, 0.176, 0.271);
const vec3 DEEP = vec3(0.114, 0.071, 0.314);
const vec3 GLOW = vec3(0.42, 0.361, 1.0);
const vec4 RIM_COLOR = vec4(0.7, 0.65, 1.0, 0.8);

varying vec2 local;
varying vec2 world;
varying flat int sides;
varying flat int seed;

void vertex() {
	local = VERTEX;
	vec2 origin = tile_origin(MODEL_MATRIX);
	world = origin + VERTEX;
	sides = int(UV.x + 0.5);
	seed = cell_hash(tile_cell(origin));
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);
	float t = TIME;
	float surface = surface_distance(p, sides, INSET, RADIUS);
	float wave = 0.5 + 0.5 * sin(world.x / 40.0 + t * 2.2) * sin(world.y / 47.0 - t * 1.7);
	vec4 col = vec4(FLOOR_COLOR, 1.0);
	col = over(col, mix(DEEP, GLOW, wave * 0.75), cover(surface, px));

	// Sparks drifting up through it.
	for (int i = 0; i < SPARKS; i++) {
		float rise = fract(t * 0.35 + float(i) / float(SPARKS) + float(seed % 97) / 97.0);
		float x = mod(float((seed >> i) % 53) + 6.0, SIZE - 12.0) + 6.0;
		vec2 at = vec2(x + sin(t * 3.0 + float(i)) * 4.0, SIZE * (1.0 - rise));
		col = over(col, vec3(0.85, 0.85, 1.0), sin(rise * PI) * cover(length(p - at) - 1.8, px));
	}

	float pulse = 0.6 + 0.4 * sin(t * 3.0);
	col = over_color(col, RIM_COLOR, pulse * cover(abs(surface) - 1.25, px));
	COLOR = unpremultiplied(col) * COLOR;
}
