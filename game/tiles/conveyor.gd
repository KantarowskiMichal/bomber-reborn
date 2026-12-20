class_name Conveyor
extends Node2D
## Conveyor belt tile. Purely visual - the Arena moves bombs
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
## across joins.
##
## Drawn on the GPU: the belt by conveyor.gdshader, its arrows and rollers
## by conveyor_arrows.gdshader in `arrows`, which goes in ConveyorArrows -
## one layer above all the belts, so an arrow crossing into the next belt
## isn't covered by it. Each draws one rectangle, once (again when the
## belt's joins change), and the shaders draw and animate the rest.

## How fast the belt's surface moves, in pixels per second (the shaders
## have it too).
const BELT_SPEED := 32.0
const ROLLER_WIDTH := 10.0
## How far past a joined end an arrow may run (into the next belt).
const JOIN_OVERLAP := 12.0
## Up, right, down, left: a side's number for the shaders.
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const BeltShader := preload("res://game/tiles/conveyor.gdshader")
const ArrowsShader := preload("res://game/tiles/conveyor_arrows.gdshader")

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
## Draws its arrows and rollers - in ConveyorArrows (see add_belt), at the
## belt's place. Goes when the belt does.
var arrows := Node2D.new()


## Running (false: switched off - wired to a button, see
## Wiring.is_switched_off): the belt stands still, dimmed.
var powered := true:
	set(value):
		if value == powered:
			return
		powered = value
		modulate = Color.WHITE if powered else Color(0.6, 0.6, 0.66)
		arrows.modulate = modulate
		_clock.set_running(powered)
		for canvas: CanvasItem in [self, arrows]:
			canvas.set_instance_shader_parameter("clock", _clock.uniform())

var _clock := TileClock.new()


func _init() -> void:
	material = TileShader.shared_material(BeltShader)
	TileClock.drive(material)
	arrows.material = TileShader.shared_material(ArrowsShader)
	TileClock.drive(arrows.material)
	arrows.draw.connect(func() -> void: TileShader.draw_rect(arrows, Vector2(shape_code(), 0), JOIN_OVERLAP))
	_shape_changed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(arrows):
		arrows.queue_free()


func set_direction(dir: Vector2i) -> void:
	direction = dir
	entry = -dir
	_shape_changed()


## How this belt joins its neighbors (worked out by the Arena).
func connect_belt(entry_side: Vector2i, joined_at_start: bool, joined_at_end: EndJoin) -> void:
	entry = entry_side
	start_joined = joined_at_start
	end_join = joined_at_end
	_shape_changed()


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

## The belt's shape for the shaders (the UV of its rectangles): its
## direction, entry side, whether it's joined at the start and how at the end.
func shape_code() -> int:
	return SIDES.find(direction) | SIDES.find(entry) << 2 | int(start_joined) << 4 | end_join << 5


## The stretch of belt its arrows show on - from how far along it to how far
## (see path_point): from the middle of the start roller (or a bit into the
## belt before, if joined) to the middle of the end roller (or a bit into the
## next belt). Ends of arrows cut off here are under the rollers.
func arrow_span() -> Vector2:
	var length := path_length(direction, entry)
	return Vector2(-JOIN_OVERLAP if start_joined else ROLLER_WIDTH * 0.5,
		length + JOIN_OVERLAP if end_join == EndJoin.CONTINUES else length - ROLLER_WIDTH * 0.5)


func _shape_changed() -> void:
	queue_redraw()
	arrows.queue_redraw()
	arrows.set_instance_shader_parameter("span", arrow_span())


## One rectangle over the tile; its UV tells the shader the belt's shape.
func _draw() -> void:
	TileShader.draw_rect(self, Vector2(shape_code(), 0))
