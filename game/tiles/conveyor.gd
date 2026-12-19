class_name Conveyor
extends Node2D
## Conveyor belt tile, drawn in code. Purely visual - the Arena moves bombs
## along conveyors; things lying on the belt (bodies, stains) and players in
## free movement follow its path (see path math below).
##
## Belts join up with each other (the Arena tells each one via connect_belt):
## - where a belt is fed from the side by another belt, it curves: the belt,
##   its rails and its arrows bend round in a quarter circle from the side
##   it's fed from to the way it runs, and whatever rides on it follows the
##   curve instead of being pushed into the rail,
## - in a straight line (or into a curve) the joins are seamless and the
##   arrows carry straight on into the next belt,
## - a belt that nothing feeds starts with a roller (a drum the belt wraps
##   round), and one that doesn't run on into another belt ends with one -
##   also where it runs into another belt's side. Rollers sit square at the
##   tile's edge, also on curves. Arrows wrap round them: they flatten and
##   darken as they go under a roller, and come out from under the start
##   roller the same way. Rollers are drawn over the arrows (with them, in
##   ConveyorArrows), so where an arrow is cut off is hidden.
## On a curve only the belt itself is drawn: the rest of the tile shows the
## floor.
##
## The surface (seams and arrows) moves at BELT_SPEED. Arrows and seams are
## spaced so a whole number fits in every tile, which keeps them lined up
## across joins. The arrows are drawn by ConveyorArrows, one layer above all
## the belts, so an arrow crossing into the next belt isn't covered by it.

## How fast the belt's surface moves, in pixels per second.
const BELT_SPEED := 32.0
const BACKGROUND := Color("1b1f2e")
const BELT_COLOR := Color("2b3042")
const BELT_HALF_WIDTH := 23.0
const SEAM_COLOR := Color(0, 0, 0, 0.18)
const SEAM_SPACING := 16.0
const RAIL_COLOR := Color("454e6e")
const RAIL_OFFSET := 27.5
const RAIL_WIDTH := 7.0
const BOLT_COLOR := Color("6a76a0")
const ARROW_COLOR := Color("ffb347")
const ARROW_SPACING := 32.0
const ARROW_HALF_WIDTH := 12.0
const ARROW_HALF_LENGTH := 5.5
const ARROW_WIDTH := 6.0
const ROLLER_COLOR := Color("525d86")
const ROLLER_SHADE := Color("2a3044")
const ROLLER_SHINE := Color("8591bd")
const ROLLER_WIDTH := 10.0
## Arrows start flattening this far (pixels along the belt) from a roller.
const WRAP_DISTANCE := 12.0
## How far past a joined end an arrow may run (into the next belt).
const JOIN_OVERLAP := 12.0

## How the end of a belt joins what's after it.
enum EndJoin {
	ROLLER,     ## Nothing after it: ends with a roller.
	CONTINUES,  ## Runs on into the next belt.
	SIDE,       ## Runs into the side of another belt.
}

## Which way the belt runs.
var direction := Vector2i.DOWN
## The side things come in from (a unit vector from the tile's center). The
## side opposite `direction` for a straight belt; a perpendicular side for a
## curve.
var entry := Vector2i.UP
## A belt runs into this one's start (from its entry side).
var start_joined := false
## How this belt's end joins what's after it.
var end_join := EndJoin.ROLLER


## Running (false: switched off - wired to a button, see
## Wiring.is_switched_off): the belt stands still, dimmed.
var powered := true:
	set(value):
		if value == powered:
			return
		var now := Time.get_ticks_msec() / 1000.0
		if value:
			_stopped_for += now - _stopped_at
		else:
			_stopped_at = now
		powered = value
		modulate = Color.WHITE if powered else Color(0.6, 0.6, 0.66)
		queue_redraw()

## When it was switched off, and for how long in all it's stood still
## (so it picks up where it stopped).
var _stopped_at := 0.0
var _stopped_for := 0.0


func _ready() -> void:
	GameClock.shown_only(self)


func _process(_delta: float) -> void:
	queue_redraw()  # the surface is always moving


## How far it's run (seconds of running, for its moving surface and arrows).
func belt_time(now: float) -> float:
	return (_stopped_at if not powered else now) - _stopped_for


func set_direction(dir: Vector2i) -> void:
	direction = dir
	entry = -dir
	queue_redraw()


## How this belt joins its neighbors (worked out by the Arena).
func connect_belt(entry_side: Vector2i, joined_at_start: bool, joined_at_end: EndJoin) -> void:
	entry = entry_side
	start_joined = joined_at_start
	end_join = joined_at_end
	queue_redraw()


func is_curve() -> bool:
	return Conveyor.is_curve_path(direction, entry)


# =============================================================================
# PATH MATH - shared with the Arena (tile-local coordinates, 0..TILE_SIZE)
# =============================================================================

static func is_curve_path(dir: Vector2i, entry_side: Vector2i) -> bool:
	return entry_side != -dir and entry_side != Vector2i.ZERO


## The corner a curve bends around: the tile corner between the entry side
## and the exit side.
static func curve_pivot(dir: Vector2i, entry_side: Vector2i) -> Vector2:
	var half := Grid.TILE_SIZE * 0.5
	return Vector2(half, half) + (Vector2(entry_side) + Vector2(dir)) * half


## The direction the belt carries things at `point` (unit vector).
static func flow_at(point: Vector2, dir: Vector2i, entry_side: Vector2i) -> Vector2:
	if not is_curve_path(dir, entry_side):
		return Vector2(dir)
	var radial := point - curve_pivot(dir, entry_side)
	if radial.is_zero_approx():
		return Vector2(dir)
	var tangent := radial.orthogonal().normalized()
	# Along the curve: from the entry side towards the exit side.
	if tangent.dot(Vector2(dir) - Vector2(entry_side)) < 0.0:
		tangent = -tangent
	return tangent


## Where something at `point` is after the belt carries it `distance` pixels.
## On a curve it goes round, keeping its distance from the corner - so
## something in the middle of the belt stays in the middle.
static func advance(point: Vector2, distance: float, dir: Vector2i, entry_side: Vector2i) -> Vector2:
	if not is_curve_path(dir, entry_side):
		return point + Vector2(dir) * distance
	var pivot := curve_pivot(dir, entry_side)
	var radial := point - pivot
	var radius := maxf(radial.length(), 4.0)
	var tangent := flow_at(point, dir, entry_side)
	# Turning radial by a positive angle moves it towards (-y, x).
	var turn := signf(tangent.dot(Vector2(-radial.y, radial.x)))
	return pivot + radial.rotated(turn * distance / radius)


## Length of the belt's middle line through the tile.
static func path_length(dir: Vector2i, entry_side: Vector2i) -> float:
	return PI / 2.0 * Grid.TILE_SIZE * 0.5 if is_curve_path(dir, entry_side) else float(Grid.TILE_SIZE)


## A point `s` pixels along the belt's middle line (0 = the entry side),
## moved `lateral` pixels to the side.
static func path_point(s: float, lateral: float, dir: Vector2i, entry_side: Vector2i) -> Vector2:
	var half := Grid.TILE_SIZE * 0.5
	var entry_middle := Vector2(half, half) + Vector2(entry_side) * half
	var point: Vector2
	var tangent: Vector2
	if is_curve_path(dir, entry_side):
		var pivot := curve_pivot(dir, entry_side)
		var start := entry_middle - pivot
		tangent = flow_at(entry_middle, dir, entry_side)
		var turn := signf(tangent.dot(Vector2(-start.y, start.x)))
		point = pivot + start.rotated(turn * s / half)
		tangent = flow_at(point, dir, entry_side)
	else:
		tangent = Vector2(dir)
		point = entry_middle + tangent * s
	return point + tangent.orthogonal() * lateral


# =============================================================================
# DRAWING
# =============================================================================

func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var length := path_length(direction, entry)
	var steps := 16 if is_curve() else 1
	if is_curve():
		# Just under the bend - the rest of the tile is floor.
		var pivot := curve_pivot(direction, entry)
		var base := PackedVector2Array([pivot])
		var start := (path_point(0.0, 0.0, direction, entry) - pivot).angle()
		var finish := (path_point(length, 0.0, direction, entry) - pivot).angle()
		var sweep := wrapf(finish - start, -PI, PI)
		for i in 17:
			base.append(pivot + Vector2.from_angle(start + sweep * i / 16.0) * (size - 0.5))
		draw_colored_polygon(base, BACKGROUND)
	else:
		draw_rect(Rect2(0, 0, size, size), BACKGROUND)

	# The belt.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in steps + 1:
		var s := length * i / steps
		left.append(_point(s, BELT_HALF_WIDTH))
		right.append(_point(s, -BELT_HALF_WIDTH))
	right.reverse()
	draw_colored_polygon(left + right, BELT_COLOR)

	# Moving seams across the belt.
	var time := belt_time(Time.get_ticks_msec() / 1000.0)
	var seam_count := maxi(1, roundi(length / SEAM_SPACING))
	var seam_phase := fposmod(time * BELT_SPEED / SEAM_SPACING, 1.0)
	for k in seam_count:
		var s := (k + seam_phase) * length / seam_count
		draw_line(_point(s, BELT_HALF_WIDTH), _point(s, -BELT_HALF_WIDTH), SEAM_COLOR, 2.0)

	# Rails along both sides, with bolts.
	for side in [-1.0, 1.0]:
		var rail := PackedVector2Array()
		for i in steps + 1:
			rail.append(_point(length * i / steps, side * RAIL_OFFSET))
		draw_polyline(rail, RAIL_COLOR, RAIL_WIDTH)
		for at in [0.125, 0.625]:
			draw_circle(_point(length * at, side * RAIL_OFFSET), 1.6, BOLT_COLOR)



## Draws this belt's moving arrows onto `canvas` (ConveyorArrows), at this
## tile's position. Each arrow is drawn by the tile its middle is in, and cut
## to the stretch of belt it may show on (see _arrow_area).
func draw_arrows(canvas: CanvasItem, time: float) -> void:
	var length := path_length(direction, entry)
	var arrow_count := maxi(1, roundi(length / ARROW_SPACING))
	var arrow_phase := fposmod(belt_time(time) * BELT_SPEED / ARROW_SPACING, 1.0)
	var area := _arrow_area(length)
	var start_roller := ROLLER_WIDTH * 0.5
	var end_roller := length - ROLLER_WIDTH * 0.5
	canvas.draw_set_transform(position)
	for k in arrow_count:
		var s := (k + arrow_phase) * length / arrow_count
		# How far round a roller it has gone: 1 = flat on the belt, 0 = under it.
		var on_top := 1.0
		if not start_joined:
			on_top = minf(on_top, (s - start_roller) / WRAP_DISTANCE)
		if end_join != EndJoin.CONTINUES:
			on_top = minf(on_top, (end_roller - s) / WRAP_DISTANCE)
		if on_top <= 0.0:
			continue
		on_top = minf(on_top, 1.0)
		# A straight chevron, turned to face along the belt (also on curves),
		# flattened and darkened as it wraps round a roller.
		var half_length := ARROW_HALF_LENGTH * lerpf(0.15, 1.0, on_top)
		var color := ARROW_COLOR.lerp(BELT_COLOR, (1.0 - on_top) * 0.75) * modulate  # (switched off: dimmed too)
		var middle := _point(s, 0.0)
		var forward := Conveyor.flow_at(middle, direction, entry)
		var side := forward.orthogonal()
		var arrow := PackedVector2Array([
			middle - forward * half_length + side * ARROW_HALF_WIDTH, middle + forward * half_length,
			middle - forward * half_length - side * ARROW_HALF_WIDTH])
		for piece in Geometry2D.intersect_polyline_with_polygon(arrow, area):
			canvas.draw_polyline(piece, color, ARROW_WIDTH)
		for point in arrow:
			if Geometry2D.is_point_in_polygon(point, area):
				canvas.draw_circle(point, ARROW_WIDTH * 0.5, color)  # rounded ends and tip

	# Rollers, over the arrows going under them.
	if not start_joined:
		_draw_roller(canvas, entry)
	if end_join != EndJoin.CONTINUES:
		_draw_roller(canvas, direction)
	canvas.draw_set_transform(Vector2.ZERO)


## The stretch of belt arrows may show on: from the middle of the start
## roller (or a bit into the belt before, if joined) to the middle of the end
## roller (or a bit into the next belt). Ends of arrows cut off here are
## under the rollers.
func _arrow_area(length: float) -> PackedVector2Array:
	var from := -JOIN_OVERLAP if start_joined else ROLLER_WIDTH * 0.5
	var to := length + JOIN_OVERLAP if end_join == EndJoin.CONTINUES else length - ROLLER_WIDTH * 0.5
	var steps := 16 if is_curve() else 1
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in steps + 1:
		var s := lerpf(from, to, float(i) / steps)
		left.append(_point(s, BELT_HALF_WIDTH))
		right.append(_point(s, -BELT_HALF_WIDTH))
	right.reverse()
	return left + right


func _point(s: float, lateral: float) -> Vector2:
	return Conveyor.path_point(s, lateral, direction, entry)


## A roller across the belt at the tile's `side` edge (the entry side for
## the start, the direction for the end) - square to the tile, also on curves.
func _draw_roller(canvas: CanvasItem, side: Vector2i) -> void:
	var half := Grid.TILE_SIZE * 0.5
	var inward := -Vector2(side)
	var middle := Vector2(half, half) + Vector2(side) * half + inward * ROLLER_WIDTH * 0.5
	var across := inward.orthogonal() * (RAIL_OFFSET + RAIL_WIDTH * 0.5)
	# A drum: dark edges, lit in the middle with a shine along it.
	canvas.draw_line(middle - across, middle + across, ROLLER_SHADE, ROLLER_WIDTH)
	canvas.draw_line(middle - across, middle + across, ROLLER_COLOR, ROLLER_WIDTH - 4.0)
	canvas.draw_line(middle - across - inward * 1.0, middle + across - inward * 1.0, ROLLER_SHINE, 1.5)
	for end in [middle - across, middle + across]:
		canvas.draw_circle(end, 3.0, ROLLER_SHADE)  # axle
		canvas.draw_circle(end, 1.6, BOLT_COLOR)
