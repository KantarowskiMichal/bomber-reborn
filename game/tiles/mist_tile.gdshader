shader_type canvas_item;
// A mist tile (see MistTile), drawn whole on the GPU: the haze in the cloud's
// shape, puffs drifting through in arena space, and each kind's details
// (gusts, bubbles, spirals, gas bubbles, sparks). Every mist tile shares
// this one material; a tile says which of its sides join the cloud and its
// kind through the UV of its rectangle (see MistTile._draw).

const float SIZE = 64.0;
const float INSET = 3.0;
const float RADIUS = 14.0;
const int SPEED = 0;
const int POISON = 1;
const int DAZE = 2;
const int GAS = 3;
const int STORM = 4;

// Each kind's look (MistTile.LOOKS): haze color, its opacity, breathing
// speed, puffs' drift speed, every other puff's darker color (alpha 0: none).
uniform vec3 haze_color[5];
uniform float haze_alpha[5];
uniform float breath_speed[5];
uniform float drift_speed[5];
uniform vec4 dark_color[5];
uniform vec3 spark_color = vec3(0.8, 0.9, 1.0);

varying vec2 local;
varying flat int sides;
varying flat int kind;
varying flat vec2 origin;

void vertex() {
	local = VERTEX;
	sides = int(UV.x + 0.5);
	kind = int(UV.y + 0.5);
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
}

int cell_hash(ivec2 cell) {
	uint h = uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u;
	h ^= h >> 13u;
	h *= 1540483477u;
	h ^= h >> 15u;
	return int(h & 2147483647u);
}

// Paints `rgb` at opacity `a` over `dst` (premultiplied).
vec4 over(vec4 dst, vec3 rgb, float a) {
	return vec4(rgb * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a));
}

// How much of this pixel a shape covers, from its distance (outside > 0).
float cover(float dist, float px) {
	return clamp(0.5 - dist / px, 0.0, 1.0);
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
	return length(p - a - ab * t);
}

// The haze's shape: inset on the sides that don't join the cloud, corners
// rounded where both sides next to them don't (TileConnections.outline).
float haze_distance(vec2 p) {
	bool n = (sides & 1) != 0;
	bool e = (sides & 2) != 0;
	bool s = (sides & 4) != 0;
	bool w = (sides & 8) != 0;
	// (joined sides reach well past the tile: it's cut off at the tile's edge
	// instead, so neighbours meet without a seam)
	vec2 lo = vec2(w ? -SIZE : INSET, n ? -SIZE : INSET);
	vec2 hi = vec2(e ? SIZE * 2.0 : SIZE - INSET, s ? SIZE * 2.0 : SIZE - INSET);
	vec2 q = p - (lo + hi) * 0.5;
	bool round_corner = q.x < 0.0
		? (q.y < 0.0 ? !n && !w : !s && !w)
		: (q.y < 0.0 ? !n && !e : !s && !e);
	float r = round_corner ? RADIUS : 0.0;
	vec2 d = abs(q) - (hi - lo) * 0.5 + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float storm_flash(float time, int seed) {
	ivec2 region = ivec2(floor(origin / (SIZE * 3.0)));
	float beat = time * 0.7 + float(cell_hash(region) % 100) / 100.0 * 7.0 - float(seed % 1000) / 100.0;
	float phase = mod(beat, 3.0);
	return phase < 0.12 ? clamp(1.0 - phase / 0.12, 0.0, 1.0) : 0.0;
}

// Speed mist: thin gusts streaking across.
vec4 streaks(vec4 col, vec2 p, float px, float time, int seed) {
	for (int i = 0; i < 3; i++) {
		float t = fract(time * 1.4 + float(i) / 3.0 + float((seed >> i) % 17) / 17.0);
		float y = INSET + 6.0 + float((seed >> (i * 3)) % 41) + 4.0 * sin(time * 2.0 + float(i));
		float x = -12.0 + t * (SIZE + 24.0);
		float len = 10.0 + 8.0 * sin(t * PI);
		vec2 from = vec2(clamp(x - len, INSET, SIZE - INSET), min(y, SIZE - INSET - 2.0));
		vec2 to = vec2(clamp(x, INSET, SIZE - INSET), from.y);
		if (to.x - from.x > 1.0) {
			col = over(col, vec3(1.0), 0.55 * sin(t * PI) * cover(segment_distance(p, from, to) - 0.75, px));
		}
	}
	return col;
}

// Poison mist: bubbles swelling up out of the fog and popping.
vec4 bubbles(vec4 col, vec2 p, float px, float time, int seed) {
	vec3 green = vec3(0.75, 1.0, 0.4);
	for (int i = 0; i < 2; i++) {
		float t = fract(time * 0.45 + float(i) / 2.0 + float(seed % 13) / 13.0);
		float x = INSET + 10.0 + float((seed >> (i * 4)) % 38);
		vec2 at = vec2(x + 3.0 * sin(time * 3.0 + float(i)), SIZE - INSET - 8.0 - t * (SIZE * 0.6));
		float radius = 1.5 + 3.0 * t;
		if (t < 0.9) {
			col = over(col, green, 0.6 * cover(abs(length(p - at) - radius) - 0.6, px));
		} else {
			float pop = (t - 0.9) / 0.1;
			for (int k = 0; k < 4; k++) {
				float angle = TAU * float(k) / 4.0 + 0.4;
				vec2 speck = at + vec2(cos(angle), sin(angle)) * (radius + 4.0 * pop);
				col = over(col, green, 0.6 * (1.0 - pop) * cover(length(p - speck) - 1.0, px));
			}
		}
	}
	return col;
}

// Daze mist: little spirals slowly turning, each its own way round.
vec4 spirals(vec4 col, vec2 p, float px, float time, int seed) {
	for (int i = 0; i < 2; i++) {
		vec2 at = vec2(INSET + 14.0 + float((seed >> (i * 5)) % 30), INSET + 14.0 + float((seed >> (i * 5 + 2)) % 30));
		if (length(p - at) > 12.0) {
			continue;
		}
		float turn = time * (i == 0 ? 1.6 : -1.2) + float(i);
		float best = 1e5;
		vec2 last = at + vec2(cos(turn), sin(turn)) * 1.5;
		for (int k = 1; k < 18; k++) {
			float t = float(k) / 17.0;
			float angle = turn + t * TAU * 1.6;
			vec2 point = at + vec2(cos(angle), sin(angle)) * (1.5 + t * 8.0);
			best = min(best, segment_distance(p, last, point));
			last = point;
		}
		col = over(col, vec3(1.0, 0.85, 1.0), (0.45 + 0.15 * sin(time * 2.0 + float(i))) * cover(best - 0.7, px));
	}
	return col;
}

// Gas mist: bubbles of gas welling up and swelling as they rise, then
// thinning away.
vec4 wisps(vec4 col, vec2 p, float px, float time, int seed) {
	vec3 pale = vec3(0.95, 1.0, 0.55);
	for (int i = 0; i < 3; i++) {
		float t = fract(time * 0.25 + float(i) / 3.0 + float(seed % 11) / 11.0);
		float x = INSET + 10.0 + float((seed >> (i * 4)) % 38);
		vec2 at = vec2(x + 2.5 * sin(time * 1.5 + float(i) * 2.0), SIZE - INSET - 8.0 - t * (SIZE * 0.55));
		float alpha = 0.5 * sin(t * PI);
		float radius = 2.0 + 3.5 * t;
		float dist = length(p - at) - radius;
		col = over(col, pale, alpha * 0.35 * cover(dist, px));
		col = over(col, pale, alpha * cover(abs(dist) - 0.6, px));
	}
	return col;
}

// Storm mist: little sparks crackling across, here and gone.
vec4 sparks(vec4 col, vec2 p, float px, float time, int seed) {
	for (int i = 0; i < 2; i++) {
		float t = fract(time * 1.1 + float(i) * 0.5 + float(seed % 7) / 7.0);
		if (t > 0.25) {
			continue;
		}
		vec2 from = vec2(INSET + 8.0 + float((seed >> (i * 3)) % 28), INSET + 8.0 + float((seed >> (i * 3 + 4)) % 42));
		float fade = 1.0 - t / 0.25;
		float dist = min(segment_distance(p, from, from + vec2(-3.0, 5.0)),
			min(segment_distance(p, from + vec2(-3.0, 5.0), from + vec2(2.0, 7.0)),
				segment_distance(p, from + vec2(2.0, 7.0), from + vec2(-2.0, 13.0))));
		col = over(col, vec3(0.5, 0.65, 1.0), 0.45 * fade * cover(dist - 2.0, px));
		col = over(col, spark_color, fade * cover(dist - 0.75, px));
	}
	return col;
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);  // (one screen pixel, in tile pixels)
	ivec2 cell = ivec2(floor((origin + vec2(1.0)) / SIZE));
	int seed = cell_hash(cell);
	float time = TIME + float(seed % 1000) / 100.0;
	int k = clamp(kind, 0, 4);
	vec3 color = haze_color[k];
	float breath = 0.5 + 0.5 * sin(time * breath_speed[k]);
	vec4 col = vec4(0.0);

	// The haze, breathing a little (and a thundercloud flickering).
	float haze = haze_alpha[k] + 0.05 * breath;
	if (k == STORM) {
		haze += 0.25 * storm_flash(time, seed);
	}
	bool in_tile = p.x >= 0.0 && p.y >= 0.0 && p.x < SIZE && p.y < SIZE;
	if (in_tile) {
		col = over(col, color, haze * cover(haze_distance(p), px));
	}

	// Puffs rolling through: placed in arena space, so they carry on across
	// a cloud's tiles, kept to the tile's surface.
	for (int i = 0; i < 4; i++) {
		float lane = float(i) / 4.0;
		vec2 at = vec2(
			mod(origin.x + time * drift_speed[k] + lane * 97.0 + float(seed % 31), SIZE),
			mod(lane * SIZE + 9.0 * sin(time * 0.7 + float(i) + origin.x * 0.01), SIZE));
		at = clamp(at, vec2(INSET + 6.0), vec2(SIZE - INSET - 6.0));
		float reach = 11.0 + 5.0 * sin(time * 0.9 + float(i) * 1.7);
		bool dark = dark_color[k].a > 0.0 && i % 2 == 0;
		float alpha = 0.1 + 0.05 * breath + (k == STORM && i % 2 == 0 ? 0.15 : 0.0);
		col = over(col, dark ? dark_color[k].rgb : color, alpha * cover(length(p - at) - reach, px));
	}

	if (k == POISON) {
		col = bubbles(col, p, px, time, seed);
	} else if (k == DAZE) {
		col = spirals(col, p, px, time, seed);
	} else if (k == GAS) {
		col = wisps(col, p, px, time, seed);
	} else if (k == STORM) {
		col = sparks(col, p, px, time, seed);
	} else {
		col = streaks(col, p, px, time, seed);
	}

	COLOR = vec4(col.a > 0.0 ? col.rgb / col.a : vec3(0.0), col.a) * COLOR;
}
