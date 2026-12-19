class_name SplatterLayer
extends Node2D
## Stains left by gore bursts (see GoreBurst): blood and guts, or rainbow
## goo and candy in family-friendly mode. They stay for the rest of the round.
## Purely visual.
##
## Each kind of tile gets its own look:
## - floor: splats, drops and chunks lying on the ground,
## - conveyors: the same, riding along with the belt (Conveyor.BELT_SPEED,
##   round its curves)
##   and slowly wearing off (gone after WEAR_TIME on a belt). At the end of
##   the belt they slide off onto the floor and stay, stop against a wall,
##   crate or the arena's edge, or fall into a hole,
## - ice: the same, but thinner and glossy,
## - holes: nothing - it falls in,
## - walls: only the side that was hit is painted, with drips running down;
##   the middle of the block stays clean,
## - crates: the hit side soaks up a wide stain that spreads onto the top
##   (wood absorbs it); it goes away when the crate breaks (clear_cell).
##
## Floor stains are drawn by this node, just above the floor tiles and below
## blocks, bombs and players. Wall and crate stains are drawn by a child at a
## higher z, on top of the blocks.

const SPLATS: Array[Texture2D] = [
	preload("res://game/effects/gore/splat_1.svg"), preload("res://game/effects/gore/splat_2.svg"),
	preload("res://game/effects/gore/splat_3.svg"), preload("res://game/effects/gore/splat_4.svg"),
]
const DROP := preload("res://game/effects/gore/drop.svg")
## Size of the splat textures in pixels (they are drawn scaled).
const SPLAT_SIZE := 128.0
## Wall and crate stains sit above blocks (z 0), below bombs' fire (5).
const WALL_Z := 2
## Glitter (family-friendly): sparkles per stain and how fast they twinkle.
const SPARKLE_COLOR := Color(1, 1, 1)
const TWINKLE_RATE := 4.0
## Seconds on a conveyor until a stain has worn off completely.
const WEAR_TIME := 10.0
## Seconds for a stain to vanish into a hole.
const FALL_TIME := 0.4

## Used for conveyors, holes and walls. Set by the Arena.
var arena: Arena
## How fast stains ride conveyors (px/s) and how long until they wear off.
## Variables so tests can speed them up.
var belt_speed := Conveyor.BELT_SPEED
var wear_time := WEAR_TIME

## Floor stains: { "texture", "pos", "angle", "scale" (Vector2), "color",
## "alpha" (as added), "cell", "wear" (seconds on belts), "fall" (seconds
## since dropping into a hole, -1 = not falling), "sparkles" }.
## Sparkles (family-friendly glitter) belong to their stain, so they ride
## along with it: { "offset", "size", "phase" }.
var _floor: Array[Dictionary] = []
## Wall and crate stains: { "cell", "polygon" (arena coords), "drips"
## (Array of [from, to, width]), "color" }.
var _walls: Array[Dictionary] = []
var _sparkle_count := 0
var _time := 0.0
var _wall_node: Node2D


func _ready() -> void:
	GameClock.shown_only(self)
	z_index = -1
	_wall_node = Node2D.new()
	_wall_node.z_as_relative = false
	_wall_node.z_index = WALL_Z
	_wall_node.draw.connect(_draw_walls)
	add_child(_wall_node)


func _process(delta: float) -> void:
	_time += delta
	var changed := _move_on_conveyors(delta)
	if changed or _sparkle_count > 0:
		queue_redraw()  # moving, or twinkling


# =============================================================================
# ADDING STAINS
# =============================================================================

## A stain on the ground at `pos` (arena coordinates). size = width in
## pixels; stretch > 1 smears it along `angle` (e.g. on ice). Returns it,
## for add_sparkle().
func add_floor(texture: Texture2D, pos: Vector2, size: float, angle: float, color: Color,
		stretch := 1.0) -> Dictionary:
	var texture_size := texture.get_size().x
	var stain := {
		"texture": texture, "pos": pos, "angle": angle, "color": color, "alpha": color.a,
		"scale": Vector2(stretch, 1.0) * size / texture_size,
		"cell": Grid.world_to_grid(pos), "wear": 0.0, "fall": -1.0, "sparkles": [],
	}
	_floor.append(stain)
	queue_redraw()
	return stain


## Paints the side of a wall or crate in `cell` that faces `side` (e.g.
## Vector2i.LEFT = the left side), centered at `along` (0..1 along that side).
## crate: the wider, soaked-in crate look with no drips.
func add_wall(cell: Vector2i, side: Vector2i, along: float, size: float, color: Color,
		crate: bool, rng: RandomNumberGenerator) -> void:
	var rect := Rect2(Grid.grid_to_world_corner(cell), Vector2.ONE * Grid.TILE_SIZE)
	var edge_point := _edge_point(rect, side, along)
	var reach := size * (1.4 if crate else 0.8)  # how far into the block it spreads
	var blob := _blob(edge_point, size * 0.5, reach, -Vector2(side), rng)
	var clipped := Geometry2D.intersect_polygons(blob, _rect_polygon(rect))
	if clipped.is_empty():
		return
	var drips: Array = []
	if not crate:
		# Drips run down the face from the stain, stopping inside the block.
		for i in rng.randi_range(2, 4):
			var x := edge_point.x + rng.randf_range(-size * 0.4, size * 0.4)
			var top := clampf(edge_point.y + rng.randf_range(-size * 0.2, size * 0.2), rect.position.y, rect.end.y - 4)
			var bottom := minf(top + rng.randf_range(8.0, 22.0), rect.end.y - 2)
			if x > rect.position.x + 2 and x < rect.end.x - 2:
				drips.append([Vector2(x, top), Vector2(x, bottom), rng.randf_range(1.5, 3.0)])
	else:
		# Wood soaks it up: a bit darker and see-through.
		color = Color(color.darkened(0.2), color.a * 0.85)
	_walls.append({ "cell": cell, "polygon": clipped[0], "drips": drips, "color": color })
	_wall_node.queue_redraw()


## Glitter on a floor stain (family-friendly mode), `offset` from its center.
func add_sparkle(stain: Dictionary, offset: Vector2, size: float, phase: float) -> void:
	stain["sparkles"].append({ "offset": offset, "size": size, "phase": phase })
	_sparkle_count += 1


## Removes the stains on a crate when it breaks.
func clear_cell(cell: Vector2i) -> void:
	var before := _walls.size()
	_walls = _walls.filter(func(stain: Dictionary) -> bool: return stain["cell"] != cell)
	if _walls.size() != before:
		_wall_node.queue_redraw()


func get_floor_stain_count() -> int:
	return _floor.size()


func get_wall_stain_count() -> int:
	return _walls.size()


## Cells that have a stain on the floor.
func get_floor_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for stain in _floor:
		if not cells.has(stain["cell"]):
			cells.append(stain["cell"])
	return cells


## Cells whose wall or crate has a stain.
func get_wall_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for stain in _walls:
		if not cells.has(stain["cell"]):
			cells.append(stain["cell"])
	return cells


# =============================================================================
# DRAWING
# =============================================================================

func _draw() -> void:
	for stain in _floor:
		var texture: Texture2D = stain["texture"]
		var scale_value: Vector2 = stain["scale"]
		var color: Color = stain["color"]
		var fall: float = stain["fall"]
		if fall >= 0.0:
			# Dropping into a hole: shrinking into the dark.
			var k := clampf(fall / FALL_TIME, 0.0, 1.0)
			scale_value *= 1.0 - 0.8 * k
			color = Color(color.darkened(0.6 * k), color.a * (1.0 - k))
		draw_set_transform(stain["pos"], stain["angle"], scale_value)
		draw_texture(texture, -texture.get_size() * 0.5, color)
	draw_set_transform(Vector2.ZERO)
	for stain in _floor:
		var stain_alpha: float = stain["color"].a / maxf(stain["alpha"], 0.001)
		if stain["fall"] >= 0.0:
			stain_alpha = 0.0
		for sparkle: Dictionary in stain["sparkles"]:
			var twinkle := 0.5 + 0.5 * sin(_time * TWINKLE_RATE + float(sparkle["phase"]))
			var size: float = sparkle["size"] * (0.4 + 0.6 * twinkle)
			var color := Color(SPARKLE_COLOR, (0.3 + 0.7 * twinkle) * stain_alpha)
			var pos: Vector2 = stain["pos"] + sparkle["offset"]
			draw_line(pos - Vector2(size, 0), pos + Vector2(size, 0), color, 1.5)
			draw_line(pos - Vector2(0, size), pos + Vector2(0, size), color, 1.5)
			draw_circle(pos, size * 0.25, color)


func _draw_walls() -> void:
	for stain in _walls:
		var color: Color = stain["color"]
		_wall_node.draw_colored_polygon(stain["polygon"], color)
		for drip: Array in stain["drips"]:
			_wall_node.draw_line(drip[0], drip[1], color, drip[2])
			_wall_node.draw_circle(drip[1], drip[2] * 0.9, color)


# =============================================================================
# CONVEYORS
# =============================================================================

## Moves stains along conveyors, wears them off, and drops them into holes.
## Returns true if anything changed.
func _move_on_conveyors(delta: float) -> bool:
	if not is_instance_valid(arena):
		return false
	var changed := false
	var gone: Array[Dictionary] = []
	for stain in _floor:
		if stain["fall"] >= 0.0:
			stain["fall"] += delta
			if stain["fall"] >= FALL_TIME:
				gone.append(stain)
			changed = true
			continue
		var cell: Vector2i = stain["cell"]
		var direction := arena.get_conveyor_direction(cell)
		if direction == Vector2i.ZERO:
			continue
		changed = true
		# Wearing off while it rides.
		stain["wear"] += delta
		var left: float = 1.0 - stain["wear"] / maxf(wear_time, 0.001)
		if left <= 0.0:
			gone.append(stain)
			continue
		var color: Color = stain["color"]
		color.a = stain["alpha"] * left
		stain["color"] = color

		var new_pos := arena.move_along_conveyor(stain["pos"], belt_speed * delta)
		var new_cell := Grid.world_to_grid(new_pos)
		if new_cell != cell:
			if not _can_slide_into(new_cell):
				continue  # stuck against a wall, crate or the edge
			if arena.is_hole(new_cell):
				stain["fall"] = 0.0
		stain["pos"] = new_pos
		stain["cell"] = new_cell
	for stain in gone:
		_sparkle_count -= stain["sparkles"].size()
		_floor.erase(stain)
	return changed


func _can_slide_into(cell: Vector2i) -> bool:
	if not arena.is_in_bounds(cell):
		return false
	var cell_type := arena.get_cell_type(cell)
	return cell_type != Arena.CellType.HARD_BLOCK and cell_type != Arena.CellType.SOFT_BLOCK


# =============================================================================
# SHAPES
# =============================================================================

static func _edge_point(rect: Rect2, side: Vector2i, along: float) -> Vector2:
	match side:
		Vector2i.LEFT:
			return Vector2(rect.position.x, lerpf(rect.position.y, rect.end.y, along))
		Vector2i.RIGHT:
			return Vector2(rect.end.x, lerpf(rect.position.y, rect.end.y, along))
		Vector2i.UP:
			return Vector2(lerpf(rect.position.x, rect.end.x, along), rect.position.y)
		_:
			return Vector2(lerpf(rect.position.x, rect.end.x, along), rect.end.y)


static func _rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])


## An irregular blob around `center`: `width` across along the edge and
## reaching `depth` into the block (direction `inward`).
static func _blob(center: Vector2, width: float, depth: float, inward: Vector2,
		rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array()
	var across := inward.orthogonal()
	var steps := 18
	for i in steps:
		var angle := TAU * i / steps
		var wobble := rng.randf_range(0.75, 1.15)
		var x := cos(angle) * width * wobble
		var y := sin(angle) * depth * wobble
		points.append(center + across * x + inward * y)
	return points
