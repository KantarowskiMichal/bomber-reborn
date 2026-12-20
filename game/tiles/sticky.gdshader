shader_type canvas_item;
// Sticky goo (see Sticky), drawn whole on the GPU: the puddle in its group's
// shape with a slow sheen rolling across it (in arena space, so it carries
// on across the puddle's tiles), its rim, and bubbles swelling and popping.
// Every goo tile shares this one material; a tile says which of its sides
// join the puddle through the UV of its rectangle (see Sticky._draw).

#include "res://game/tiles/tile_shapes.gdshaderinc"

const float INSET = 2.0;
const float RADIUS = 10.0;
const int BUBBLES = 3;
const vec3 FLOOR_COLOR = vec3(0.149, 0.176, 0.271);
const vec3 GOO_COLOR = vec3(0.541, 0.247, 0.722);
const vec3 GOO_LIGHT = vec3(0.718, 0.4, 0.878);
const vec4 RIM_COLOR = vec4(0.85, 0.6, 1.0, 0.55);
const vec4 BUBBLE_COLOR = vec4(0.85, 0.65, 1.0, 0.7);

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
	float surface = surface_distance(p, sides, INSET, RADIUS);
	float wave = 0.5 + 0.5 * sin((world.x - world.y) / 90.0 + TIME * 0.8);
	vec4 col = vec4(FLOOR_COLOR, 1.0);
	col = over(col, mix(GOO_COLOR, GOO_LIGHT, wave * 0.5), cover(surface, px));
	col = over_color(col, RIM_COLOR, cover(abs(surface) - 1.0, px));

	// Bubbles: swell, then pop with a little ring.
	for (int i = 0; i < BUBBLES; i++) {
		vec2 r1 = hash22(vec2(float(seed % 9973), float(i) * 7.31));
		vec2 r2 = hash22(vec2(float(i) * 3.17, float(seed % 7919)));
		vec2 at = vec2(12.0) + r1 * 40.0;
		float size = 3.0 + r2.x * 3.0;
		float cycle = 1.6 + r2.y * 1.4;
		float t = fract(TIME / cycle + hash12(vec2(float(seed % 6007), float(i))));
		float dist = length(p - at);
		if (t < 0.8) {
			float r = size * (t / 0.8);
			col = over(col, GOO_LIGHT, 0.8 * cover(dist - r, px));
			col = over_color(col, BUBBLE_COLOR, cover(abs(dist - r) - 0.6, px));
			col = over(col, vec3(1.0), 0.6 * cover(length(p - at + vec2(r * 0.35)) - r * 0.25, px));
		} else {
			float pop = (t - 0.8) / 0.2;
			col = over(col, BUBBLE_COLOR.rgb, BUBBLE_COLOR.a * (1.0 - pop) * cover(abs(dist - size * (1.0 + pop)) - 0.6, px));
		}
	}
	COLOR = unpremultiplied(col) * COLOR;
}
