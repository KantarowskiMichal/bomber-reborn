shader_type canvas_item;
// The void (see Hole), drawn whole on the GPU, in the look the player picked
// (GameSettings.void_look):
//
// - Starfield: deep space - a faint nebula, stars twinkling in three layers
//   that drift at different speeds.
// - Glowing edge: dark, with a purple glow pulsing round the open sides (a
//   wave of light running along it) and motes slipping off into the dark.
// - Receding walls: a shaft - rings on its walls, bunching up with depth,
//   sliding down into the dark.
// - Plain dark pit: dark, its open sides glowing faintly - the old look.
//
// The pit is cut to its group's shape (open sides inset, outside corners
// rounded, a little floor in the inside corners), with the far (top) wall's
// shadow, a rim on the open sides and the light catching the near lip. The
// first three let the floor round the pit show (its paint too); the plain
// pit draws its own.
//
// Every hole shares this one material; a tile says which of its 8
// neighbours are void too through the UV of its rectangle (see Hole._draw).
// Stars, glow waves and nebula are placed in arena space, so a group of
// holes is one stretch of void.

#include "res://game/tiles/tile_shapes.gdshaderinc"

const int STARFIELD = 0;
const int GLOWING_EDGE = 1;
const int RECEDING_WALLS = 2;
const int PLAIN = 3;

const float INSET = 3.0;
const float RADIUS = 8.0;

// A GameSettings.VoidLook.
uniform int look = 0;

varying vec2 local;
varying vec2 world;
varying flat int sides;

void vertex() {
	local = VERTEX;
	// (in tile pixels, however the arena is scaled)
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / max(length(MODEL_MATRIX[0].xy), 1e-4);
	sides = int(UV.x + 0.5);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * value_noise(p);
		p = p * 2.03 + 17.0;
		a *= 0.5;
	}
	return v;
}

// Distance from the bits of floor in the inside corners - where both sides
// next to a corner join the void but the diagonal doesn't
// (TileConnections.inside_corners) - outside > 0.
float nubs_distance(vec2 p) {
	bool n = (sides & 1) != 0;
	bool e = (sides & 2) != 0;
	bool s = (sides & 4) != 0;
	bool w = (sides & 8) != 0;
	float dist = 1e5;
	if (n && w && (sides & 128) == 0) {
		dist = min(dist, box_distance(p, vec2(0.0, 0.0), vec2(INSET)));
	}
	if (n && e && (sides & 16) == 0) {
		dist = min(dist, box_distance(p, vec2(SIZE, 0.0), vec2(INSET)));
	}
	if (s && e && (sides & 32) == 0) {
		dist = min(dist, box_distance(p, vec2(SIZE, SIZE), vec2(INSET)));
	}
	if (s && w && (sides & 64) == 0) {
		dist = min(dist, box_distance(p, vec2(0.0, SIZE), vec2(INSET)));
	}
	return dist;
}

// How far into the pit `p` is from the floor round it (outside < 0) - from
// the open sides and the inside corners' floor alike, so it carries on
// across a group's tiles.
float depth_at(vec2 p) {
	return min(-surface_distance(p, sides, INSET, RADIUS), nubs_distance(p));
}

vec3 starfield(float depth, float t, float px) {
	vec3 col = mix(vec3(0.11, 0.07, 0.27), vec3(0.035, 0.025, 0.10), clamp(depth / 26.0, 0.0, 1.0));
	col += vec3(0.16, 0.07, 0.30) * smoothstep(0.5, 0.85, fbm(world / 80.0 + vec2(t * 0.02, t * 0.013)));
	// Nearest layer first: bigger, brighter, faster.
	for (int i = 0; i < 3; i++) {
		float layer = float(i);
		float cell = 14.0 + 8.0 * layer;
		vec2 drift = vec2(0.8, 0.5) * t * (7.0 - 2.5 * layer) + layer * 53.0;
		vec2 id = floor((world + drift) / cell);
		float h = hash12(id + layer * 19.0);
		if (h < 0.5) {
			continue;  // (only every other cell has a star)
		}
		vec2 star = (id + 0.2 + 0.6 * hash22(id + layer * 7.0)) * cell - drift;
		float dist = length(world - star);
		float twinkle = 0.55 + 0.45 * sin(t * (1.3 + 2.5 * h) + h * 50.0);
		float light = cover(dist - (1.3 - 0.35 * layer), px) * twinkle * (1.0 - 0.3 * layer);
		if (i == 0) {
			light += 0.3 * twinkle * exp(-dist / 1.8);
		}
		col += vec3(0.85, 0.82, 1.0) * light;
	}
	return col;
}

vec3 glowing_edge(vec2 p, float depth, float t) {
	vec3 col = mix(vec3(0.05, 0.03, 0.10), vec3(0.012, 0.01, 0.03), clamp(depth / 22.0, 0.0, 1.0));
	vec3 glow = vec3(0.62, 0.28, 1.0);
	float wave = 0.5 + 0.5 * sin((world.x - world.y) * 0.06 - t * 2.4);
	float pulse = 0.8 + 0.2 * sin(t * 1.8);
	col += glow * exp(-max(depth, 0.0) / 6.0) * pulse * (0.55 + 0.45 * wave) * 0.85;
	// Motes slipping off the edge into the dark: in lanes along the nearest
	// edge, each sliding in and fading. (Lanes run along the arena's x for a
	// top or bottom edge, its y for a side, so round a corner they keep
	// their spacing - just meeting on the diagonal.)
	vec2 inward = vec2(depth_at(p + vec2(0.5, 0.0)) - depth_at(p - vec2(0.5, 0.0)),
		depth_at(p + vec2(0.0, 0.5)) - depth_at(p - vec2(0.0, 0.5)));
	float along = abs(inward.x) > abs(inward.y) ? world.y : world.x;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float spacing = 22.0 + 9.0 * k;
		float lane = floor(along / spacing + k * 0.5);
		float h = hash12(vec2(lane, k * 13.0 + 3.0));
		float reach = 16.0;
		float down = mod(t * (5.0 + 5.0 * h) + h * reach, reach);
		float middle = (lane - k * 0.5 + 0.5) * spacing + (h - 0.5) * spacing * 0.4;
		float dist = length(vec2(along - middle, depth - down));
		col += vec3(0.85, 0.7, 1.0) * sin(PI * down / reach) * smoothstep(1.5, 0.3, dist);
	}
	return col;
}

vec3 receding_walls(float depth, float t) {
	vec3 col = mix(vec3(0.012, 0.015, 0.035), vec3(0.17, 0.2, 0.36), exp(-max(depth, 0.0) / 13.0) * 0.85);
	// Seen from above, rings evenly spaced down the walls bunch up towards
	// the middle (32 pixels in, as far in as a pit 1 tile wide goes).
	float d = clamp(depth, 0.0, 31.0);
	float phase = 3.0 * d / (32.0 - d) - t * 0.8;
	float width = fwidth(phase);
	float gap = min(fract(phase), 1.0 - fract(phase));
	float ring = 1.0 - smoothstep(0.0, width * 1.5, gap - width * 0.3);
	return mix(col, vec3(0.5, 0.58, 0.92), ring * exp(-max(depth, 0.0) / 13.0));
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);  // (one screen pixel, in tile pixels)
	bool n = (sides & 1) != 0;
	bool e = (sides & 2) != 0;
	bool s = (sides & 4) != 0;
	bool w = (sides & 8) != 0;
	// The pit's straight sides (TileConnections.surface_rect).
	vec2 lo = vec2(w ? 0.0 : INSET, n ? 0.0 : INSET);
	vec2 hi = vec2(e ? SIZE : SIZE - INSET, s ? SIZE : SIZE - INSET);
	float surface = surface_distance(p, sides, INSET, RADIUS);
	float nubs = nubs_distance(p);
	float depth = min(-surface, nubs);
	float t = TIME;

	vec3 pit;
	vec3 rim;
	vec3 lip;
	float lip_alpha;
	if (look == PLAIN) {
		// Darkening into the glow up its open sides.
		vec3 side_glow = vec3(0.082, 0.102, 0.169);
		pit = vec3(0.024, 0.027, 0.051);
		if (!w) {
			pit = mix(pit, side_glow, clamp(1.0 - (p.x - lo.x) / 12.0, 0.0, 1.0));
		}
		if (!e) {
			pit = mix(pit, side_glow, clamp(1.0 - (hi.x - p.x) / 12.0, 0.0, 1.0));
		}
		if (!s) {
			pit = mix(pit, side_glow, clamp(1.0 - (hi.y - p.y) / 12.0, 0.0, 1.0));
		}
		if (!n) {
			pit *= 1.0 - 0.85 * clamp(1.0 - (p.y - lo.y) / 20.0, 0.0, 1.0);
		}
		rim = vec3(0.231, 0.271, 0.4);
		lip = vec3(0.302, 0.353, 0.522);
		lip_alpha = 0.6;
	} else {
		if (look == GLOWING_EDGE) {
			pit = glowing_edge(p, depth, t);
			rim = vec3(0.8, 0.55, 1.0);
		} else if (look == RECEDING_WALLS) {
			pit = receding_walls(depth, t);
			rim = vec3(0.45, 0.52, 0.8);
		} else {
			pit = starfield(depth, t, px);
			rim = vec3(0.5, 0.45, 0.85);
		}
		if (!n) {
			pit *= 1.0 - 0.6 * clamp(1.0 - (p.y - lo.y) / 16.0, 0.0, 1.0);
		}
		lip = min(rim * 1.4, vec3(1.0));
		lip_alpha = 0.5;
	}

	// The pit (on the floor round it, or the plain pit's own), the rim on
	// its open sides, the near lip.
	float inside = cover(max(surface, -nubs), px);
	vec4 col = look == PLAIN ? vec4(mix(vec3(0.149, 0.176, 0.271), pit, inside), 1.0) : vec4(pit * inside, inside);
	float edge = cover(abs(surface) - 1.0, px);
	col = vec4(rim * edge, edge) + col * (1.0 - edge);
	if (!s) {
		float left = lo.x + (w ? 0.0 : RADIUS);
		float right = hi.x - (e ? 0.0 : RADIUS);
		float light = lip_alpha * cover(box_distance(p, vec2((left + right) * 0.5, hi.y - 2.0),
			vec2((right - left) * 0.5, 1.0)), px);
		col = vec4(lip * light, light) + col * (1.0 - light);
	}
	COLOR = vec4(col.a > 0.0 ? col.rgb / col.a : vec3(0.0), col.a) * COLOR;
}
