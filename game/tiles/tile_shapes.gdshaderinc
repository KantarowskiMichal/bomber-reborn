// Shapes and helpers the tile shaders share (mist, the void, goo, warp
// fields, teleporters, conveyors, bridges): a tile's local coordinates run
// from (0, 0) to (SIZE, SIZE).

const float SIZE = 64.0;  // (Grid.TILE_SIZE)

// How much of this pixel a shape covers, from its distance (outside > 0).
float cover(float dist, float px) {
	return clamp(0.5 - dist / px, 0.0, 1.0);
}

// Paints `rgb` at opacity `a` over `dst` (premultiplied).
vec4 over(vec4 dst, vec3 rgb, float a) {
	return vec4(rgb * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a));
}

// Paints `color` (its alpha times `a`) over `dst` (premultiplied).
vec4 over_color(vec4 dst, vec4 color, float a) {
	return over(dst, color.rgb, color.a * a);
}

// A premultiplied color as the shader's output (straight alpha).
vec4 unpremultiplied(vec4 col) {
	return vec4(col.a > 0.0 ? col.rgb / col.a : vec3(0.0), col.a);
}

// Distance from a box reaching `extent` each way from `center` (inside < 0).
float box_distance(vec2 p, vec2 center, vec2 extent) {
	vec2 d = abs(p - center) - extent;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
	return length(p - a - ab * t);
}

// Distance from the box from `lo` to `hi` (inside < 0), its corners rounded
// by `radius` where both sides next to them are open - not in `joined`
// (TileConnections N, E, S, W bits) - as BridgeLooks._rect_outline. The
// radius is kept to half the box's thinner side.
float rect_distance(vec2 p, vec2 lo, vec2 hi, int joined, float radius) {
	bool n = (joined & 1) != 0;
	bool e = (joined & 2) != 0;
	bool s = (joined & 4) != 0;
	bool w = (joined & 8) != 0;
	vec2 q = p - (lo + hi) * 0.5;
	bool round_corner = q.x < 0.0
		? (q.y < 0.0 ? !n && !w : !s && !w)
		: (q.y < 0.0 ? !n && !e : !s && !e);
	float r = round_corner ? min(radius, min(hi.x - lo.x, hi.y - lo.y) * 0.5) : 0.0;
	vec2 d = abs(q) - (hi - lo) * 0.5 + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

// The same box with the sides lying along the tile's border pushed far out
// past it: its outline then only runs along the other (open) sides - for
// drawing its rim (BridgeLooks._draw_runs, TileConnections.draw_rim).
float open_rect_distance(vec2 p, vec2 lo, vec2 hi, int joined, float radius) {
	vec2 far_lo = vec2(lo.x <= 0.01 ? -SIZE : lo.x, lo.y <= 0.01 ? -SIZE : lo.y);
	vec2 far_hi = vec2(hi.x >= SIZE - 0.01 ? SIZE * 2.0 : hi.x, hi.y >= SIZE - 0.01 ? SIZE * 2.0 : hi.y);
	return rect_distance(p, far_lo, far_hi, joined, radius);
}

// Distance from the surface of a tile that joins up with its neighbours
// (TileConnections.outline; inside < 0): inset by `inset` on the sides that
// don't join, `sides` (TileConnections N, E, S, W bits) being the ones that
// do, its corners rounded by `radius` where both sides next to them don't.
// (Joined sides reach well past the tile: it's cut off at the tile's edge
// instead, so neighbours meet without a seam.)
float surface_distance(vec2 p, int sides, float inset, float radius) {
	bool n = (sides & 1) != 0;
	bool e = (sides & 2) != 0;
	bool s = (sides & 4) != 0;
	bool w = (sides & 8) != 0;
	vec2 lo = vec2(w ? -SIZE : inset, n ? -SIZE : inset);
	vec2 hi = vec2(e ? SIZE * 2.0 : SIZE - inset, s ? SIZE * 2.0 : SIZE - inset);
	return rect_distance(p, lo, hi, sides, radius);
}

// A number for each cell of the arena, the same every frame.
int cell_hash(ivec2 cell) {
	uint h = uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u;
	h ^= h >> 13u;
	h *= 1540483477u;
	h ^= h >> 15u;
	return int(h & 2147483647u);
}

// 0..1 noise from a point (and two of them).
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Where a canvas item's (0, 0) is, in tile pixels however the arena's scaled.
vec2 tile_origin(mat4 model) {
	return model[3].xy / max(length(model[0].xy), 1e-4);
}

// The arena cell a tile drawn at `origin` (tile_origin) is in.
ivec2 tile_cell(vec2 origin) {
	return ivec2(floor(origin / SIZE + 0.5));
}

// A tile's own animation time (see TileClock): `clock` its instance uniform,
// `now` its material's.
float tile_time(vec2 clock, float now) {
	return clock.y >= 0.0 ? clock.y : now - clock.x;
}
