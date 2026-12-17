class_name BridgeLooks
## How the bridges (BridgeTile) look - each tile's config "style" (see
## LevelData.BRIDGE_STYLES) - in the game's style: rounded slate-blue
## steel and stone, lit top faces over darker fronts, soft rims and glows.
##
## Each draws one tile's deck over its pit from a snapshot of the tile's
## state (see BridgeTile._look_state):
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
const HAZARD := Color("f2b632")
const HAZARD_DARK := Color("2a2d3c")
const DANGER := Color("ff5a5a")
const SAFE := Color("7bd84a")
const HOT := Color("ff9a4a")
const CYAN := Color("4ae0f2")
const VIOLET := Color("6b5cff")
const VIOLET_LIGHT := Color("b3a8ff")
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
		"shutter":
			_shutter_look(c, s)
		"light":
			_light_look(c, s)
		_:
			_hover_look(c, s)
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


## Fills `shape` cut to `area` (Geometry2D.intersect_polygons) - leaving out
## slivers too thin to fill.
static func _fill_inside(c: Node2D, shape: PackedVector2Array, area: PackedVector2Array, color: Color) -> void:
	for part in Geometry2D.intersect_polygons(shape, area):
		var doubled := 0.0
		for i in part.size():
			doubled += part[i].cross(part[(i + 1) % part.size()])
		if absf(doubled) > 1.0 and not Geometry2D.triangulate_polygon(part).is_empty():
			c.draw_colored_polygon(part, color)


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


## Part of the segment a-b with x between x0 and x1 (empty if none).
static func _clip_x(a: Vector2, b: Vector2, x0: float, x1: float) -> PackedVector2Array:
	if a.x > b.x:
		var swap := a
		a = b
		b = swap
	if b.x <= x0 or a.x >= x1:
		return PackedVector2Array()
	var span := maxf(b.x - a.x, 0.001)
	return PackedVector2Array([a.lerp(b, clampf((x0 - a.x) / span, 0.0, 1.0)), a.lerp(b, clampf((x1 - a.x) / span, 0.0, 1.0))])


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


# =============================================================================
# BRITTLE: HOVER PAD - a pad on thrusters that sputters and drops (stands alone)
# =============================================================================

static func _hover_look(c: Node2D, s: Dictionary) -> void:
	var pad := Rect2(7, 8, 50, 42)
	var t: float = s["clock"]
	var k := maxf(float(s["crack"]), 0.0)
	var cracking: bool = float(s["crack"]) >= 0.0
	var scale := 1.0
	var sink := 0.0
	var dark := 0.0
	var alpha := 1.0
	var lights := CYAN
	if s["fall"] >= 0.0:
		var f := clampf(float(s["fall"]), 0.0, 1.0)
		scale = 1.0 - f * f * 0.65
		sink = f * f * 6.0
		dark = f
		alpha = 1.0 - maxf(f - 0.7, 0.0) / 0.3
		lights = DANGER
	elif s["rise"] >= 0.0:
		var r := _ease_out_back(clampf(float(s["rise"]), 0.0, 1.0))
		scale = 0.35 + 0.65 * r
		dark = 1.0 - clampf(float(s["rise"]), 0.0, 1.0)
	elif not s["up"]:
		# Gone: its thrusters' glow deep down, rising as it comes back.
		var hint: float = s["warn_back"]
		if hint > 0.0:
			_at(c, s)
			c.draw_circle(Vector2(32, 34), 6.0 + hint * 10.0, Color(CYAN, hint * 0.25))
			c.draw_circle(Vector2(32, 34), 2.0 + hint * 3.0, Color(CYAN, hint * 0.6))
		return
	var bob := sin(t * 2.2) * 1.5 if not cracking else 0.0
	var offset := Vector2(0, bob + sink + k * 3.0)
	if cracking:
		var blink := 0.5 + 0.5 * sin(t * (10.0 + k * 30.0))
		lights = CYAN.lerp(DANGER, blink)
	var center := pad.get_center()
	# Thruster glow on the void under it (smaller the higher it bobs).
	_at(c, s)
	var glow := (1.0 - dark) * (0.55 if not cracking else 0.3 + 0.4 * absf(sin(t * 25.0)))
	for x: float in [18.0, 46.0]:
		c.draw_circle(Vector2(x, 54), 7.0 - bob, Color(lights, 0.18 * glow))
		c.draw_circle(Vector2(x, 54), 3.0, Color(lights, 0.5 * glow))
	_at(c, s, Transform2D(0.0, Vector2(scale, scale), 0.0, center + offset))
	var outline := _rect_outline(Rect2(-pad.size * 0.5, pad.size), 0, 6.0)
	c.draw_colored_polygon(_moved(outline, Vector2(0, 8)), Color(0, 0, 0, 0.35 * alpha))
	c.draw_colored_polygon(_moved(outline, Vector2(0, 5)), Color(STEEL_FRONT.lerp(Color.BLACK, dark), alpha))
	c.draw_colored_polygon(outline, Color(STEEL_TOP.lerp(Color.BLACK, dark), alpha))
	c.draw_polyline(_closed(outline), Color(STEEL_RIM, STEEL_RIM.a * alpha), 1.5, true)
	for corner: Vector2 in [Vector2(-19, -15), Vector2(19, -15), Vector2(-19, 15), Vector2(19, 15)]:
		c.draw_circle(corner, 2.0, Color(BOLT.lerp(Color.BLACK, dark), alpha))
	c.draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 24, Color(lights, alpha * (1.0 - dark * 0.7)), 2.5, true)
	c.draw_circle(Vector2.ZERO, 3.5, Color(lights, alpha * 0.8 * (1.0 - dark)))
	# Sparks off it as it sputters.
	if cracking and k > 0.3:
		for i in 3:
			var phase := fmod(t * 4.0 + i * 0.33, 1.0)
			var from := Vector2(-22.0 + i * 22.0, 22)
			c.draw_line(from + Vector2(0, phase * 8), from + Vector2(phase * 4 - 2, phase * 8 + 3), Color(HOT, 1.0 - phase), 1.5, true)


# =============================================================================
# TIMED (drawn as if the way over were left-right: the void's at the top and
# bottom - turned for up-down)
# =============================================================================

## The color of its time left: green while there's time, then amber to red
## (cyan while it's gone).
static func _time_color(s: Dictionary) -> Color:
	if not s["up"]:
		return CYAN
	var warn: float = s["warn_go"]
	return HAZARD.lerp(DANGER, warn) if warn > 0.0 else SAFE


## Blinking off just now (faster and faster before it changes).
static func _blinking(s: Dictionary) -> bool:
	var warn: float = s["warn_go"] if s["up"] else s["warn_back"]
	return warn > 0.0 and sin(float(s["clock"]) * (8.0 + warn * 30.0)) < 0.0


## A bar along an open side (`side`: N or S), its ends rounded where the
## bridge doesn't go on (`kin`).
static func _rail(c: Node2D, side: int, kin: int, height: float) -> Rect2:
	var rect := _surface_rect(kin, [2.0, 2.0, 2.0, 2.0])
	var y := rect.position.y if side == N else rect.end.y - height
	var rail := Rect2(rect.position.x, y, rect.size.x, height)
	var outline := _rect_outline(rail, kin & (E | W), height * 0.5)
	c.draw_colored_polygon(_moved(outline, Vector2(0, 2)), Color(0, 0, 0, 0.3))
	c.draw_colored_polygon(outline, STEEL_FRONT)
	_draw_runs(c, outline, STEEL_RIM, 1.0)
	return rail


## The time left, lit along the rails of the whole group (`group`) - this
## tile's part of it, on `rail`, at `y`.
static func _time_track(c: Node2D, s: Dictionary, rail: Rect2, group: Rect2, y: float, height: float,
		groove := false) -> void:
	var from := group.position.x + 4.0
	var end := group.end.x - 4.0
	var x0 := maxf(from, rail.position.x)
	var x1 := minf(end, rail.end.x)
	if groove and x1 > x0:
		c.draw_rect(Rect2(x0, y - height * 0.5, x1 - x0, height), Color(0, 0, 0, 0.5))
	if not s["running"] or _blinking(s):
		return
	x1 = minf(from + (end - from) * float(s["share"]), rail.end.x)
	if x1 <= x0:
		return
	var lit := Rect2(x0, y - height * 0.5, x1 - x0, height)
	var color := _time_color(s)
	if groove:
		c.draw_rect(lit.grow_individual(0.0, 1.5, 0.0, 1.5), Color(color, 0.25))
		c.draw_rect(lit, color)
	else:
		c.draw_rect(lit, Color(color, 0.8))


# --- Shutter: two steel halves that slide apart into rails along the void ---------
# Joined up, the bridges' shutters are one shutter: two halves meeting
# along the whole group's middle, pulled into the rails along its outside.

static func _shutter_look(c: Node2D, s: Dictionary) -> void:
	var kin: int = s["kin"]
	var group: Rect2 = s["group"]
	var open := 0.0  # 0: shut (up), 1: pulled into the rails
	if s["fall"] >= 0.0:
		var f := clampf(float(s["fall"]), 0.0, 1.0)
		open = f * f * (3.0 - 2.0 * f)
	elif s["rise"] >= 0.0:
		open = 1.0 - _ease_out_back(clampf(float(s["rise"]), 0.0, 1.0))
	elif not s["up"]:
		open = 1.0
	_at(c, s)
	var own := _surface_rect(kin, [2.0, 2.0, 2.0, 2.0])
	# The whole group's halves (this tile draws its part of them).
	var whole := group.grow(-2.0)
	var top := whole.position.y + 4.0
	var bottom := whole.end.y - 4.0
	var middle := (top + bottom) * 0.5
	var shut := 1.0 - clampf(open, 0.0, 1.0) + maxf(-open, 0.0) * 0.15
	var halves := [
		[Rect2(whole.position.x, top, whole.size.x, (middle - top) * shut), true],
		[Rect2(whole.position.x, bottom - (bottom - middle) * shut, whole.size.x, (bottom - middle) * shut), false],
	]
	for half: Array in halves:
		var full: Rect2 = half[0]
		var box := full.intersection(own)
		if full.size.y < 0.5 or box.size.x < 0.5 or box.size.y < 0.5:
			continue
		var joined := _runs_on(box, kin)
		var outline := _rect_outline(box, joined, 4.0)
		var colors := PackedColorArray()
		for p in outline:
			colors.append(STEEL_TOP_LIGHT.lerp(STEEL_TOP, clampf((p.y - top) / (bottom - top), 0.0, 1.0)))
		c.draw_polygon(outline, colors)
		_draw_runs(c, outline, STEEL_RIM, 1.5)
		var upper: bool = half[1]
		var stripe := Rect2(full.position.x + 3.0, full.end.y - 5.0 if upper else full.position.y, full.size.x - 6.0, 5.0)
		# Ribs (every 8 px, running on across joined tiles).
		var rib_from := maxf(full.position.y + 3.0 if upper else stripe.end.y + 2.0, box.position.y)
		var rib_to := minf(stripe.position.y - 2.0 if upper else full.end.y - 3.0, box.end.y)
		if rib_to > rib_from + 1.0:
			for x in range(0, int(SIZE), 8):
				if x > full.position.x + 3.0 and x < full.end.x - 3.0 and x >= box.position.x and x < box.end.x:
					c.draw_line(Vector2(x, rib_from), Vector2(x, rib_to), Color(STEEL_FRONT, 0.55), 1.5)
					c.draw_line(Vector2(x + 1.5, rib_from), Vector2(x + 1.5, rib_to), Color(1, 1, 1, 0.08), 1.0)
		# Hazard stripes along the edges that meet.
		var hazard := stripe.intersection(own)
		if full.size.y > 6.0 and hazard.size.x > 0.0 and hazard.size.y > 0.0:
			c.draw_rect(hazard, HAZARD_DARK)
			var area := PackedVector2Array([hazard.position, Vector2(hazard.end.x, hazard.position.y), hazard.end,
				Vector2(hazard.position.x, hazard.end.y)])
			for x in range(-8, int(SIZE) + 8, 8):
				var strip := PackedVector2Array([Vector2(x - 1.3, stripe.end.y), Vector2(x + 3.7, stripe.position.y),
					Vector2(x + 6.3, stripe.position.y), Vector2(x + 1.3, stripe.end.y)])
				_fill_inside(c, strip, area, HAZARD)
	# Light through the gap as it parts.
	if open > 0.02 and open < 0.98 and middle >= own.position.y and middle <= own.end.y:
		var left := own.position.x + (0.0 if kin & W else 2.0)
		var right := own.end.x - (0.0 if kin & E else 2.0)
		c.draw_line(Vector2(left, middle), Vector2(right, middle), Color(CYAN, 0.35 * sin(open * PI)), 2.0)
	# The rails they slide into, the time left lit along them all.
	for side: int in [N, S]:
		if kin & side == 0:
			var rail := _rail(c, side, kin, 7.0)
			_time_track(c, s, rail, group, rail.get_center().y, 2.0, true)


## The sides of `box` (part of a group's shape, in this tile) where it runs
## on into the next tile of the group.
static func _runs_on(box: Rect2, kin: int) -> int:
	var joined := 0
	if kin & N and box.position.y <= 0.01:
		joined |= N
	if kin & S and box.end.y >= SIZE - 0.01:
		joined |= S
	if kin & W and box.position.x <= 0.01:
		joined |= W
	if kin & E and box.end.x >= SIZE - 0.01:
		joined |= E
	return joined


# --- Hard light: a glowing panel thrown between emitters along the void ------------
# Joined up, the bridges' panels are one panel: it folds away into a line
# along the whole group's middle, and opens out of it again. Its grid and
# shimmer run on across the tiles (they're laid out in the arena's
# coordinates: `frame`), and the time left lights the emitters along it all.

## How far apart its grid lines are, and its shimmer bands (and how they lean).
const LIGHT_GRID := 16.0
const SHIMMER_SPACING := 48.0
const SHIMMER_LEAN := 0.3
const SHIMMER_SPEED := 26.0
const SHIMMER_WIDTH := 5.0


static func _light_look(c: Node2D, s: Dictionary) -> void:
	var t: float = s["clock"]
	var kin: int = s["kin"]
	var frame: Vector2 = s["frame"]
	var group: Rect2 = s["group"]
	var height := 1.0  # of the panel (it folds into a line along its middle)
	var alpha := 1.0
	if s["fall"] >= 0.0:
		var f := clampf(float(s["fall"]) * 1.4, 0.0, 1.0)
		height = 1.0 - f * f
		alpha = 1.0 - maxf(f - 0.6, 0.0) / 0.4
	elif s["rise"] >= 0.0:
		height = _ease_out_back(clampf(float(s["rise"]), 0.0, 1.0))
	elif not s["up"]:
		height = 0.0
	var warn: float = s["warn_go"] if s["up"] else 0.0
	if warn > 0.0:
		alpha *= 0.6 + 0.4 * (0.5 + 0.5 * cos(t * (8.0 + warn * 34.0)))
	_at(c, s)
	# The whole group's panel, and this tile's part of it.
	var panel := group.grow_individual(-4.0, -8.0, -4.0, -8.0)
	var own := _surface_rect(kin, [4.0, 8.0, 4.0, 8.0])
	var back: float = s["warn_back"] if not s["up"] else 0.0
	if height <= 0.0:
		if back > 0.0:
			_light_crackle(c, t, back, own, frame)
	else:
		var middle := panel.get_center().y
		var band := Rect2(panel.position.x, middle - panel.size.y * 0.5 * height, panel.size.x, panel.size.y * height)
		var shown := band.intersection(own)
		if shown.size.x > 0.1 and shown.size.y > 0.1:
			_light_panel(c, s, shown, kin, frame, alpha)
		if (s["fall"] >= 0.0 or s["rise"] >= 0.0) and middle >= own.position.y and middle <= own.end.y:
			c.draw_line(Vector2(own.position.x, middle), Vector2(own.end.x, middle), Color(1, 1, 1, 0.8 * (1.0 - height)), 2.0, true)
	# The emitters along the void, the time left lit along them all.
	for side: int in [N, S]:
		if kin & side:
			continue
		var rail := _rail(c, side, kin, 6.0)
		var y := rail.get_center().y
		for nx in range(8, int(SIZE), 16):
			var lit := 0.55 + 0.45 * sin(t * 3.0 + (nx + frame.x) * 0.1) if s["up"] else 0.25 + back * 0.75
			c.draw_circle(Vector2(nx, y), 4.0, Color(VIOLET, 0.25 * lit))
			c.draw_circle(Vector2(nx, y), 1.8, Color(VIOLET_LIGHT, lit))
		_time_track(c, s, rail, group, y + (2.0 if side == N else -2.0), 1.5)


## This tile's part of the panel: `shown`, in it.
static func _light_panel(c: Node2D, s: Dictionary, shown: Rect2, kin: int, frame: Vector2, alpha: float) -> void:
	var t: float = s["clock"]
	# Joined where it runs on into the next tile.
	var joined := _runs_on(shown, kin)
	var outline := _rect_outline(shown, joined, 4.0)
	c.draw_colored_polygon(outline, Color(VIOLET, 0.42 * alpha))
	var inner := shown.grow_individual(0.0 if joined & W else -3.0, 0.0 if joined & N else -3.0,
		0.0 if joined & E else -3.0, 0.0 if joined & S else -3.0)
	c.draw_colored_polygon(_rect_outline(inner, joined, 2.0), Color(VIOLET_LIGHT, 0.1 * alpha))
	# Inside its glowing edge (right up to the tile's side where it runs on).
	var left := shown.position.x + (0.0 if joined & W else 2.0)
	var right := shown.end.x - (0.0 if joined & E else 2.0)
	var top := shown.position.y + (0.0 if joined & N else 2.0)
	var bottom := shown.end.y - (0.0 if joined & S else 2.0)
	var grid_color := Color(VIOLET_LIGHT, 0.14 * alpha)
	for k in 4:
		var at := k * LIGHT_GRID  # (the tiles' sides are grid lines too: the tile past them draws those)
		if at >= top and at <= bottom and (at > 0.0 or joined & N):
			c.draw_line(Vector2(left, at), Vector2(right, at), grid_color, 1.0)
		if at >= left and at <= right and (at > 0.0 or joined & W):
			c.draw_line(Vector2(at, top), Vector2(at, bottom), grid_color, 1.0)
	# Shimmer: bands leaning across it, drifting along - each a line
	# x + lean * y = const in the arena's (turned) coordinates.
	# (Strips cut along the tile's sides - so they meet the next tile's
	# exactly - not lines, whose ends are cut square across them.)
	var half_width := SHIMMER_WIDTH * 0.5 * sqrt(1.0 + SHIMMER_LEAN * SHIMMER_LEAN)
	var area := PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(right, bottom), Vector2(left, bottom)])
	var phase := fposmod(t * SHIMMER_SPEED, SHIMMER_SPACING)
	var low := left + SHIMMER_LEAN * (top + frame.y) + frame.x - half_width
	var high := right + SHIMMER_LEAN * (bottom + frame.y) + frame.x + half_width
	var line := floorf((low - phase) / SHIMMER_SPACING) * SHIMMER_SPACING + phase
	while line <= high:
		var x_top := line - SHIMMER_LEAN * (top + frame.y) - frame.x
		var x_bottom := line - SHIMMER_LEAN * (bottom + frame.y) - frame.x
		var strip := PackedVector2Array([Vector2(x_top - half_width, top), Vector2(x_top + half_width, top),
			Vector2(x_bottom + half_width, bottom), Vector2(x_bottom - half_width, bottom)])
		_fill_inside(c, strip, area, Color(1, 1, 1, 0.16 * alpha))
		line += SHIMMER_SPACING
	_draw_runs(c, outline, Color(VIOLET_LIGHT, 0.9 * alpha), 2.0)


## Gone, about to be back: crackling between the emitters - each bolt runs
## on across the tiles it crosses.
static func _light_crackle(c: Node2D, t: float, back: float, own: Rect2, frame: Vector2) -> void:
	for x: float in [12.0, 32.0, 52.0]:
		var across := x + frame.x
		if sin(t * 40.0 + across * 0.7) <= 0.3:
			continue
		var bolt := PackedVector2Array()
		var y := own.position.y
		while true:
			bolt.append(Vector2(x + sin(t * 60.0 + (y + frame.y) * 0.35 + across) * 3.0 * back, y))
			if y >= own.end.y:
				break
			y = minf(floorf(y / 8.0) * 8.0 + 8.0, own.end.y)
		c.draw_polyline(bolt, Color(VIOLET_LIGHT, back * 0.8), 1.2, true)
