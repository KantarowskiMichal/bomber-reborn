class_name BridgeLooks
## How the still bridges (BridgeTile) look - the stone slab and the glass
## pane (their config "style", see LevelData.BRIDGE_STYLES) - in the game's
## style: rounded slate-blue steel and stone, lit top faces over darker
## fronts, soft rims and glows. (The hover pad, the shutter and hard light,
## always on the move, are drawn by shaders: see BridgeTile.SHADER_LOOKS.)
##
## Each draws one tile's deck over its pit from a snapshot of the tile's
## state (see BridgeTile._look_state) - again only when it changes:
## - up, fall / rise / crack (0..1 through it, -1: not happening),
##   warn_go / warn_back (0..1: about to go / come back), share (of its
##   time up - or gone - left), running, clock
## - base: the tile's transform (timed bridges are drawn as if the way over
##   were left-right, turned for up-down; brittle ones never are)
## - kin: the bridges next to it that it joins up with (TileConnections
##   bits, in the drawing's turned frame), links: those of them up now
## - origin: where the tile is (for patterns running on across tiles),
##   salt: per cell
##
## Joining up: a brittle slab or glass pane joins the brittle bridges of the
## same style next to it into one floor, one window - where one of them has
## fallen, the edge left is broken off. A timed bridge joins the timed
## bridges of the same style next to it that go in step with it (always
## both there or both gone). The hover pad stands alone.

const SIZE := 64.0
const N := TileConnections.N
const E := TileConnections.E
const S := TileConnections.S
const W := TileConnections.W
const SIDES := N | E | S | W

const FLOOR_TOP := Color("323b5c")
const FLOOR_TOP_LIGHT := Color("3d4870")
const FLOOR_FRONT := Color("1b2033")
const FLOOR_LINE := Color("4a5578")
const STEEL_TOP := Color("5f6c98")
const STEEL_TOP_LIGHT := Color("7280ab")
const STEEL_FRONT := Color("2a3150")
const STEEL_RIM := Color(0.553, 0.604, 0.776, 0.55)
const BOLT := Color("a3afd8")
const HOT := Color("ff9a4a")
const ICE_LIGHT := Color("c8f0ff")
const GLASS_DARK := Color(0.33, 0.58, 0.74, 0.5)
const GLASS_LIGHT := Color(0.72, 0.9, 1.0, 0.62)

## Slab: its top's insets from open sides (left, top, right, bottom - room
## below for its front face), and how deep that face is.
const SLAB_INSETS := [5.0, 4.0, 5.0, 11.0]
const SLAB_DEPTH := 6.0
## Glass: the pane's inset from the frame's sides.
const PANE_INSETS := [7.0, 7.0, 7.0, 7.0]
## How far a broken-off edge reaches in.
const BREAK_DEPTH := 7.0


static func draw(style: String, c: Node2D, s: Dictionary) -> void:
	match style:
		"slab":
			_slab_look(c, s)
		"glass":
			_glass_look(c, s)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


# =============================================================================
# HELPERS
# =============================================================================

static func _at(c: Node2D, s: Dictionary, local := Transform2D.IDENTITY) -> void:
	c.draw_set_transform_matrix((s["base"] as Transform2D) * local)


## The part of the tile a surface covers: inset by `insets` (left, top,
## right, bottom) on the sides not joined to a neighbor (`mask`).
static func _surface_rect(mask: int, insets: Array) -> Rect2:
	var left: float = 0.0 if mask & W else insets[0]
	var top: float = 0.0 if mask & N else insets[1]
	var right: float = SIZE if mask & E else SIZE - insets[2]
	var bottom: float = SIZE if mask & S else SIZE - insets[3]
	return Rect2(left, top, right - left, bottom - top)


## Outline of `rect`, its corners rounded where both sides next to them are
## open (not in `joined`). Clockwise from the top-left.
static func _rect_outline(rect: Rect2, joined: int, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := [
		[rect.position, not joined & N and not joined & W, PI, Vector2(1, 1)],
		[Vector2(rect.end.x, rect.position.y), not joined & N and not joined & E, -PI / 2, Vector2(-1, 1)],
		[rect.end, not joined & S and not joined & E, 0.0, Vector2(-1, -1)],
		[Vector2(rect.position.x, rect.end.y), not joined & S and not joined & W, PI / 2, Vector2(1, -1)],
	]
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	for corner: Array in corners:
		if not corner[1] or r < 0.5:
			points.append(corner[0])
			continue
		var pivot: Vector2 = corner[0] + (corner[3] as Vector2) * r
		for step in 7:
			var point := pivot + Vector2.from_angle(corner[2] + PI / 2 * step / 6.0) * r
			# (Arcs meet where it's as thin as it's rounded: no point twice.)
			if points.is_empty() or not point.is_equal_approx(points[-1]):
				points.append(point)
	if points.size() > 1 and points[0].distance_to(points[-1]) < 0.01:
		points.remove_at(points.size() - 1)
	return points


static func _outline(mask: int, insets: Array, radius: float) -> PackedVector2Array:
	return _rect_outline(_surface_rect(mask, insets), mask, radius)


## The point lies on the tile's border on `side`.
static func _on_border(p: Vector2, side: int) -> bool:
	match side:
		N:
			return is_zero_approx(p.y)
		E:
			return is_equal_approx(p.x, SIZE)
		S:
			return is_equal_approx(p.y, SIZE)
	return is_zero_approx(p.x)


## The side of the tile's border the edge a-b lies along (0: none).
static func _side_of(a: Vector2, b: Vector2) -> int:
	for side: int in [N, E, S, W]:
		if _on_border(a, side) and _on_border(b, side):
			return side
	return 0


static func _inward(side: int) -> Vector2:
	match side:
		N:
			return Vector2.DOWN
		E:
			return Vector2.LEFT
		S:
			return Vector2.UP
	return Vector2.RIGHT


## `points` with their edges along the border on the `broken` sides broken
## off: ragged, reaching in up to `depth` (the same every frame: `salt`).
static func _jag(points: PackedVector2Array, broken: int, depth: float, salt: int) -> PackedVector2Array:
	if broken == 0:
		return points
	var out := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	var count := points.size()
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		var pulled := a
		for side: int in [N, E, S, W]:
			if broken & side and _on_border(a, side):
				pulled += _inward(side) * depth * 0.45
		out.append(pulled)
		var side := _side_of(a, b)
		if side & broken == 0:
			continue
		rng.seed = salt * 8 + side
		var steps := 7
		for k in range(1, steps):
			out.append(a.lerp(b, float(k) / steps) + _inward(side) * rng.randf_range(depth * 0.15, depth))
	return out


## A point broken in from one of the `broken` sides.
static func _near_side(p: Vector2, broken: int) -> bool:
	return (broken & N and p.y < BREAK_DEPTH + 0.5) or (broken & S and p.y > SIZE - BREAK_DEPTH - 0.5) \
		or (broken & W and p.x < BREAK_DEPTH + 0.5) or (broken & E and p.x > SIZE - BREAK_DEPTH - 0.5)


## The runs of an outline not along the tile's border (its open sides), as
## polylines - one closed loop for a tile joined to nothing.
static func _open_runs(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var count := points.size()
	var start := 0
	for i in count:
		if _side_of(points[i], points[(i + 1) % count]) != 0:
			start = (i + 1) % count
			break
	var runs: Array[PackedVector2Array] = []
	var run := PackedVector2Array()
	for k in count:
		var a := points[(start + k) % count]
		var b := points[(start + k + 1) % count]
		if _side_of(a, b) != 0:
			if run.size() > 1:
				runs.append(run)
			run = PackedVector2Array()
			continue
		if run.is_empty():
			run.append(a)
		run.append(b)
	if run.size() > 1:
		runs.append(run)
	return runs


static func _draw_runs(c: Node2D, points: PackedVector2Array, color: Color, width: float) -> void:
	for run in _open_runs(points):
		c.draw_polyline(run, color, width, true)


## Draws the parts of the polyline inside `shape` (so a crack doesn't run
## past a broken-off edge).
static func _line_inside(c: Node2D, line: PackedVector2Array, shape: PackedVector2Array, color: Color, width: float) -> void:
	for part in Geometry2D.intersect_polyline_with_polygon(line, shape):
		c.draw_polyline(part, color, width, true)




static func _arc_points(center: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in segments + 1:
		points.append(center + Vector2.from_angle(TAU * i / segments) * radius)
	return points


static func _moved(points: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p + by)
	return out


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var loop := points.duplicate()
	loop.append(points[0])
	return loop


static func _centroid(points: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in points:
		sum += p
	return sum / maxf(points.size(), 1.0)


## A polygon shaded in soft diagonal bands from `dark` to `light`, the bands
## running on across tiles (worked out from `origin`, the tile's place).
static func _shaded(c: Node2D, points: PackedVector2Array, origin: Vector2, dark: Color, light: Color,
		alpha := 1.0) -> void:
	var colors := PackedColorArray()
	for p in points:
		var at := origin + p
		var wave := 0.5 + 0.5 * sin((at.x + at.y) / 150.0 * PI)
		var color := dark.lerp(light, wave)
		colors.append(Color(color, color.a * alpha))
	c.draw_polygon(points, colors)


static func _ease_out_back(t: float) -> float:
	var k := 1.70158
	return 1.0 + (k + 1.0) * pow(t - 1.0, 3) + k * pow(t - 1.0, 2)


## 0..1 of piece `i` of `count` (from the middle out) at `t` (0..1) of an animation.
static func _piece(t: float, i: int, count: int, spread := 0.3) -> float:
	var order := absf(i - (count - 1) * 0.5) / maxf((count - 1) * 0.5, 0.001)
	return clampf((t - spread * order) / (1.0 - spread), 0.0, 1.0)


static func _jitter(s: Dictionary, amount: float, salt := 0.0) -> Vector2:
	var t: float = s["clock"]
	return Vector2(sin(t * 53.0 + salt), cos(t * 47.0 + salt * 1.7)) * amount




## Diagonal sheen lines (x + y the same all along them, in the arena - so
## they run on across joined tiles) over `rect`, every `spacing`.
static func _sheen(c: Node2D, rect: Rect2, origin: Vector2, spacing: float, color: Color, width: float,
		shift := 0.0) -> void:
	var offset := origin.x + origin.y
	var line := ceilf((rect.position.x + rect.position.y + offset - shift) / spacing) * spacing + shift - offset
	while line <= rect.end.x + rect.end.y:
		var x0 := maxf(rect.position.x, line - rect.end.y)
		var x1 := minf(rect.end.x, line - rect.position.y)
		if x1 > x0 + 1.0:
			c.draw_line(Vector2(x0, line - x0), Vector2(x1, line - x1), color, width, true)
		line += spacing


# =============================================================================
# BRITTLE: STONE SLAB - a slab of floor that cracks and breaks into chunks
# =============================================================================

## Where it will break: the middle, then a point on each side of `rect`
## (top, right, bottom, left).
static func _slab_breaks(rect: Rect2, salt: int) -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var mid := rect.get_center() + Vector2(rng.randf_range(-5, 5), rng.randf_range(-4, 4))
	var breaks: Array[Vector2] = [mid,
		Vector2(rect.position.x + rect.size.x * rng.randf_range(0.35, 0.65), rect.position.y),
		Vector2(rect.end.x, rect.position.y + rect.size.y * rng.randf_range(0.35, 0.65)),
		Vector2(rect.position.x + rect.size.x * rng.randf_range(0.35, 0.65), rect.end.y),
		Vector2(rect.position.x, rect.position.y + rect.size.y * rng.randf_range(0.35, 0.65))]
	return breaks


static func _slab_look(c: Node2D, s: Dictionary) -> void:
	var kin: int = s["kin"]
	var links: int = s["links"]
	var salt: int = s["salt"]
	var origin: Vector2 = s["origin"]
	var broken := kin & ~links & SIDES
	var rect := _surface_rect(kin, SLAB_INSETS)
	var outline := _jag(_outline(kin, SLAB_INSETS, 5.0), broken, BREAK_DEPTH, salt)
	var breaks := _slab_breaks(rect, salt)
	var front := links & S == 0
	if s["fall"] >= 0.0 or s["rise"] >= 0.0:
		_slab_chunks(c, s, rect, outline, breaks, front)
		return
	if not s["up"]:
		# Gone: its outline shows faintly before it's back.
		var hint: float = s["warn_back"]
		if hint > 0.0:
			_at(c, s)
			var pulse := 0.5 + 0.5 * sin(float(s["clock"]) * 10.0)
			c.draw_polyline(_closed(outline), Color(FLOOR_LINE, hint * (0.4 + 0.4 * pulse)), 1.5, true)
		return
	var crack: float = s["crack"]
	var k := maxf(crack, 0.0)
	_at(c, s, Transform2D(0.0, _jitter(s, 0.4 + k * k * 2.6, salt) if crack >= 0.0 else Vector2.ZERO))
	if front:
		c.draw_colored_polygon(_moved(outline, Vector2(0, SLAB_DEPTH + 3.0)), Color(0, 0, 0, 0.35))
		c.draw_colored_polygon(_moved(outline, Vector2(0, SLAB_DEPTH)), FLOOR_FRONT)
		# A layer line along its front.
		_draw_runs(c, _moved(outline, Vector2(0, SLAB_DEPTH * 0.55)), Color(FLOOR_LINE, 0.3), 1.0)
	_shaded(c, outline, origin, FLOOR_TOP, FLOOR_TOP_LIGHT)
	# Bevel: light along its open top and left edges; its outside rim.
	if kin & N == 0:
		c.draw_line(Vector2(rect.position.x + 4, rect.position.y + 2), Vector2(rect.end.x - 4, rect.position.y + 2),
			Color(1, 1, 1, 0.07), 2.0)
	if kin & W == 0:
		c.draw_line(Vector2(rect.position.x + 2, rect.position.y + 4), Vector2(rect.position.x + 2, rect.end.y - 4),
			Color(1, 1, 1, 0.05), 2.0)
	_draw_runs(c, outline, Color(1, 1, 1, 0.09), 1.5)
	# Seams where it joins the next slab (each one falls on its own).
	if links & E:
		c.draw_line(Vector2(SIZE - 0.75, rect.position.y), Vector2(SIZE - 0.75, rect.end.y), Color(0, 0, 0, 0.3), 1.5)
	if links & W:
		c.draw_line(Vector2(0.75, rect.position.y), Vector2(0.75, rect.end.y), Color(1, 1, 1, 0.06), 1.5)
	if links & S:
		c.draw_line(Vector2(rect.position.x, SIZE - 0.75), Vector2(rect.end.x, SIZE - 0.75), Color(0, 0, 0, 0.3), 1.5)
	if links & N:
		c.draw_line(Vector2(rect.position.x, 0.75), Vector2(rect.end.x, 0.75), Color(1, 1, 1, 0.06), 1.5)
	# Pits and grit in the stone.
	var rng := RandomNumberGenerator.new()
	rng.seed = salt + 17
	var inner := rect.grow(-8.0)
	for i in 8:
		var at := inner.position + Vector2(rng.randf() * inner.size.x, rng.randf() * inner.size.y)
		if i % 3 == 0:
			c.draw_circle(at, rng.randf_range(0.8, 1.4), Color(1, 1, 1, 0.07))
		else:
			c.draw_circle(at, rng.randf_range(1.0, 1.8), Color(FLOOR_FRONT, 0.45))
	# Hairline cracks where it will break - glowing hot as it gives way.
	var mid := breaks[0]
	var crack_color := FLOOR_LINE.lerp(HOT, k)
	for i in 4:
		var reach := 0.35 + 0.1 * (i % 2)
		if crack >= 0.0:
			reach = 0.35 + 0.65 * clampf(k * 1.5 - i * 0.1, 0.0, 1.0)
		var to: Vector2 = mid.lerp(breaks[i + 1], reach)
		var bend := mid.lerp(to, 0.5) + Vector2(2.0 if i % 2 == 0 else -2.0, 1.5)
		var line := PackedVector2Array([mid, bend, to])
		if k > 0.2:
			_line_inside(c, line, outline, Color(HOT, (k - 0.2) * 0.35), 4.0)
		_line_inside(c, line, outline, Color(0, 0, 0, 0.35), 2.2)
		_line_inside(c, line, outline, crack_color, 1.2)
	# Its broken-off edges: rubble-dark.
	if broken:
		for run in _open_runs(outline):
			for j in run.size() - 1:
				if _near_side(run[j], broken) and _near_side(run[j + 1], broken):
					c.draw_line(run[j], run[j + 1], Color(FLOOR_FRONT, 0.9), 2.0, true)
	# Grit trickling off it into the void.
	if k > 0.0:
		for g in int(2 + k * 6):
			var phase := fmod(float(s["clock"]) * 2.5 + g * 0.29, 1.0)
			var x := rect.position.x + fmod(g * 17.3, rect.size.x)
			var y := rect.end.y + (SLAB_DEPTH if front else 0.0)
			c.draw_circle(Vector2(x, y + phase * 8.0), 1.4, Color(0.6, 0.65, 0.8, 1.0 - phase))


## Falling away in four chunks (split along its cracks), or coming back.
static func _slab_chunks(c: Node2D, s: Dictionary, rect: Rect2, outline: PackedVector2Array,
		breaks: Array[Vector2], front: bool) -> void:
	var falling: bool = s["fall"] >= 0.0
	var t: float = s["fall"] if falling else s["rise"]
	var mid := breaks[0]
	var quads := [
		[rect.position, breaks[1], mid, breaks[4]],
		[breaks[1], Vector2(rect.end.x, rect.position.y), breaks[2], mid],
		[mid, breaks[2], rect.end, breaks[3]],
		[breaks[4], mid, breaks[3], Vector2(rect.position.x, rect.end.y)],
	]
	var order := [0, 3, 1, 2]
	for i in 4:
		var p := _piece(t, order[i], 4, 0.35)
		if (falling and p >= 1.0) or (not falling and p <= 0.0):
			continue
		var parts := Geometry2D.intersect_polygons(PackedVector2Array(quads[i]), outline)
		if parts.is_empty():
			continue
		var chunk: PackedVector2Array = parts[0]
		var center := _centroid(chunk)
		var out := (center - rect.get_center()).normalized()
		var drop := p * p if falling else 1.0 - _ease_out_back(p)
		var scale := 1.0 - drop * 0.6
		var spin := (0.6 if i % 2 == 0 else -0.6) * drop
		_at(c, s, Transform2D(spin, Vector2(scale, scale), 0.0, center + out * drop * 6.0 + Vector2(0, drop * 10.0)))
		var local := _moved(chunk, -center)
		var dark := clampf(drop, 0.0, 1.0) * 0.85
		var alpha := 1.0 if falling else clampf(p * 2.0, 0.0, 1.0)
		if front or drop > 0.05:
			c.draw_colored_polygon(_moved(local, Vector2(0, SLAB_DEPTH * 0.8)), Color(FLOOR_FRONT.lerp(Color.BLACK, dark), alpha))
		c.draw_colored_polygon(local, Color(FLOOR_TOP.lerp(Color.BLACK, dark), alpha))
		c.draw_polyline(_closed(local), Color(1, 1, 1, 0.08 * alpha * (1.0 - dark)), 1.0, true)


# =============================================================================
# BRITTLE: GLASS PANE - a window over the void, in a steel frame, that shatters
# =============================================================================

static func _glass_look(c: Node2D, s: Dictionary) -> void:
	var kin: int = s["kin"]
	var links: int = s["links"]
	var salt: int = s["salt"]
	var origin: Vector2 = s["origin"]
	var broken := kin & ~links & SIDES
	var pane_rect := _surface_rect(kin, PANE_INSETS)
	var pane := _jag(_outline(kin, PANE_INSETS, 3.0), broken, BREAK_DEPTH + 1.0, salt)
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var impact := pane_rect.get_center() + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))
	var crack: float = s["crack"]
	var k := maxf(crack, 0.0)
	if s["fall"] >= 0.0:
		_glass_shards(c, s, pane, impact)
	elif s["up"] or s["rise"] >= 0.0:
		var alpha := 1.0
		if s["rise"] >= 0.0:
			alpha = clampf(float(s["rise"]) * 1.5, 0.0, 1.0)
		_at(c, s, Transform2D(0.0, _jitter(s, k * k * 1.5, salt) if crack >= 0.0 else Vector2.ZERO))
		_shaded(c, pane, origin, GLASS_DARK.lerp(Color(0.85, 0.95, 1.0, 0.7), k * 0.4), GLASS_LIGHT, alpha)
		# Reflections, running on across joined panes.
		var clip := pane_rect.grow_individual(
			-2.0 - (BREAK_DEPTH if broken & W else 0.0), -2.0 - (BREAK_DEPTH if broken & N else 0.0),
			-2.0 - (BREAK_DEPTH if broken & E else 0.0), -2.0 - (BREAK_DEPTH if broken & S else 0.0))
		_sheen(c, clip, origin, 110.0, Color(1, 1, 1, 0.3 * alpha), 5.0)
		_sheen(c, clip, origin, 110.0, Color(1, 1, 1, 0.18 * alpha), 2.0, 12.0)
		# Its edge catching the light, and frost in its corners.
		_draw_runs(c, pane, Color(1, 1, 1, 0.35 * alpha), 1.2)
		rng.seed = salt + 5
		for corner: Vector2 in [pane_rect.position, Vector2(pane_rect.end.x, pane_rect.position.y),
				pane_rect.end, Vector2(pane_rect.position.x, pane_rect.end.y)]:
			if _near_side(corner, broken) or corner.x in [0.0, SIZE] or corner.y in [0.0, SIZE]:
				continue
			var toward := (pane_rect.get_center() - corner).normalized()
			for f in 3:
				c.draw_circle(corner + toward * rng.randf_range(3, 8) + Vector2(rng.randf_range(-2, 2), rng.randf_range(-2, 2)),
					rng.randf_range(0.6, 1.2), Color(1, 1, 1, 0.5 * alpha))
		# Panes joined up: a thin glazing bar between them.
		if links & E:
			c.draw_line(Vector2(SIZE - 0.75, pane_rect.position.y), Vector2(SIZE - 0.75, pane_rect.end.y), Color(STEEL_TOP, 0.9), 1.5)
		if links & S:
			c.draw_line(Vector2(pane_rect.position.x, SIZE - 0.75), Vector2(pane_rect.end.x, SIZE - 0.75), Color(STEEL_TOP, 0.9), 1.5)
		if links & W:
			c.draw_line(Vector2(0.75, pane_rect.position.y), Vector2(0.75, pane_rect.end.y), Color(STEEL_TOP_LIGHT, 0.9), 1.5)
		if links & N:
			c.draw_line(Vector2(pane_rect.position.x, 0.75), Vector2(pane_rect.end.x, 0.75), Color(STEEL_TOP_LIGHT, 0.9), 1.5)
		# Cracks running in from a broken-off edge.
		rng.seed = salt + 9
		for side: int in [N, E, S, W]:
			if broken & side == 0:
				continue
			var inward := _inward(side)
			var along := Vector2(absf(inward.y), absf(inward.x))
			for j in 2:
				var from := Vector2(32, 32) - inward * (32.0 - BREAK_DEPTH) + along * rng.randf_range(-18, 18)
				var to := from + inward * rng.randf_range(8, 16) + along * rng.randf_range(-6, 6)
				_line_inside(c, PackedVector2Array([from, from.lerp(to, 0.5) + along * 2.0, to]), pane, Color(1, 1, 1, 0.6 * alpha), 1.0)
		# A chip in it - and a web of cracks spreading out from it as it gives way.
		c.draw_circle(impact, 1.4, Color(1, 1, 1, 0.75 * alpha))
		if k > 0.0:
			var spokes := 7
			for i in spokes:
				var dir := Vector2.from_angle(TAU * i / spokes + 0.3)
				var reach := minf(pane_rect.size.x * 0.5 / maxf(absf(dir.x), 0.01), pane_rect.size.y * 0.5 / maxf(absf(dir.y), 0.01))
				_line_inside(c, PackedVector2Array([impact, impact + dir * reach * clampf(k * 1.3 - (i % 3) * 0.12, 0.0, 1.0)]),
					pane, Color(1, 1, 1, 0.85), 1.2)
			for ring: float in [8.0, 16.0]:
				if k * 24.0 > ring:
					_line_inside(c, _arc_points(impact, ring, 14), pane, Color(1, 1, 1, clampf((k * 24.0 - ring) / 8.0, 0.0, 0.7)), 1.0)
		if s["rise"] >= 0.0:
			c.draw_colored_polygon(pane, Color(1, 1, 1, 0.5 * (1.0 - alpha)))
	else:
		# Gone: frost creeping in from the frame before it's back.
		var hint: float = s["warn_back"]
		if hint > 0.0:
			_at(c, s)
			_draw_runs(c, pane, Color(ICE_LIGHT, 0.35 * hint), 2.0 + hint * 6.0)
	_at(c, s)
	_glass_frame(c, kin)


## The frame: steel round the outside of the joined panes - it stays,
## holding nothing, once they've shattered.
static func _glass_frame(c: Node2D, kin: int) -> void:
	var middle := _outline(kin, [3.5, 3.5, 3.5, 3.5], 6.0)
	_draw_runs(c, middle, STEEL_FRONT, 8.0)
	_draw_runs(c, middle, STEEL_TOP, 5.5)
	_draw_runs(c, _outline(kin, [1.5, 1.5, 1.5, 1.5], 7.5), STEEL_RIM, 1.2)
	_draw_runs(c, _outline(kin, [6.0, 6.0, 6.0, 6.0], 3.5), Color(0, 0, 0, 0.3), 1.0)
	for corner in TileConnections.inside_corners(kin):
		c.draw_circle(corner, 6.5, STEEL_FRONT)
		c.draw_circle(corner, 5.0, STEEL_TOP)
	for side: int in [N, E, S, W]:
		if kin & side == 0:
			c.draw_circle(Vector2(32, 32) - _inward(side) * 28.5, 1.6, BOLT)


## Shattering: shards from where it's chipped out to its edge, falling and spinning.
static func _glass_shards(c: Node2D, s: Dictionary, pane: PackedVector2Array, impact: Vector2) -> void:
	var t: float = s["fall"]
	var shards := 8
	for i in shards:
		var p := _piece(t, i, shards, 0.4)
		if p >= 1.0:
			continue
		# A wedge out from where it's chipped, cut to the pane.
		var from := TAU * i / shards + 0.3 + sin(i * 2.7) * 0.15
		var to := TAU * (i + 1) / shards + 0.3 + sin((i + 1) * 2.7) * 0.15
		var wedge := PackedVector2Array([impact, impact + Vector2.from_angle(from) * 120.0,
			impact + Vector2.from_angle((from + to) * 0.5) * 120.0, impact + Vector2.from_angle(to) * 120.0])
		var parts := Geometry2D.intersect_polygons(wedge, pane)
		if parts.is_empty():
			continue
		var shard: PackedVector2Array = parts[0]
		var center := _centroid(shard)
		var drop := p * p
		_at(c, s, Transform2D((1.5 if i % 2 else -1.5) * drop, Vector2.ONE * (1.0 - drop * 0.7), 0.0,
			center + (center - impact).normalized() * drop * 5.0 + Vector2(0, drop * 12.0)))
		var local := _moved(shard, -center)
		c.draw_colored_polygon(local, Color(GLASS_LIGHT.lerp(Color.BLACK, drop * 0.6), 0.75 * (1.0 - drop * 0.5)))
		c.draw_polyline(_closed(local), Color(1, 1, 1, 0.75 * (1.0 - drop)), 1.0, true)
		# Glints off the falling bits.
		if sin(float(s["clock"]) * 30.0 + i * 2.0) > 0.6:
			c.draw_circle(Vector2.ZERO, 1.5, Color(1, 1, 1, 1.0 - drop))
