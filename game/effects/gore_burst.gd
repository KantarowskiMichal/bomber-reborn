class_name GoreBurst
extends Node2D
## A body bursting into blood and guts - or, in family-friendly mode
## (GameSettings.gore_family_friendly), rainbow goo, glitter and candy.
## Purely visual; the stains it leaves stay in the arena's SplatterLayer for
## the rest of the round.
##
## The spray follows lines traced from the body, away from the bomb that set
## it off. The closer the bomb, the more violent it is: a bomb in the body's
## own cell sprays all around, one next to it sprays wide and far, one
## further away sprays a narrower, shorter cone. Every line stops after its
## length, at the arena's edge, or at a wall or crate (which gets its side
## painted). Along the way it leaves drops on the floor, getting smaller,
## and ends in a splat; a few lines carry chunks of guts.
##
## Drops and chunks fly out along their lines, and each stain appears when
## its drop lands.

const RAYS := 16
## Longest and shortest lines, in tiles: a bomb right next to the body / at
## FAR_TILES or more away.
const MAX_REACH := 3.5
const MIN_REACH := 1.5
const FAR_TILES := 4.0
## Half the spray cone: bomb right next to the body / far away.
const CONE_NEAR := deg_to_rad(80.0)
const CONE_FAR := deg_to_rad(30.0)
## Lines are traced in steps this long (pixels).
const STEP := 6.0
const FLY_SPEED := 650.0
const CHUNKS := 5
const BLOOD_COLOR := Color(0.52, 0.03, 0.07, 0.93)
## Ice: stains are thinner and smeared along the ice.
const ICE_ALPHA := 0.65
const ICE_STRETCH := 1.6
const Z_INDEX := 6

const GUTS: Array[Texture2D] = [
	preload("res://game/effects/gore/guts_coil.svg"), preload("res://game/effects/gore/guts_chunk.svg"),
	preload("res://game/effects/gore/guts_bit.svg"), preload("res://game/effects/gore/guts_bit.svg"),
]
const CANDY: Array[Texture2D] = [
	preload("res://game/effects/gore/star.svg"), preload("res://game/effects/gore/heart.svg"),
]

var _arena: Arena
var _family := false
var _rng := RandomNumberGenerator.new()
var _time := 0.0
## Everything flying out: { "to" (local), "land" (seconds), "kind", "size",
## "color", "texture", "angle", "spin", plus kind-specific keys }.
var _flying: Array[Dictionary] = []
var _last_landing := 0.0


## A burst of the body at `pos` (arena coordinates) in `cell`, set off by the
## bomb in `bomb_cell`.
static func create(arena: Arena, pos: Vector2, cell: Vector2i, bomb_cell: Vector2i, family: bool,
		seed_value: int) -> GoreBurst:
	var burst := GoreBurst.new()
	burst.position = pos
	burst._arena = arena
	burst._family = family
	burst._rng.seed = seed_value
	burst._plan(cell, bomb_cell)
	return burst


func _ready() -> void:
	z_as_relative = false
	z_index = Z_INDEX


func _process(delta: float) -> void:
	_time += delta
	for item in _flying:
		if not item.get("landed", false) and item["land"] <= _time:
			item["landed"] = true
			_land(item)
	if _time > _last_landing + 0.4:
		queue_free()
		return
	queue_redraw()


# =============================================================================
# PLANNING THE SPRAY
# =============================================================================

func _plan(cell: Vector2i, bomb_cell: Vector2i) -> void:
	var away := Vector2(cell - bomb_cell)
	var all_around := away == Vector2.ZERO
	var far := clampf((away.length() - 1.0) / (FAR_TILES - 1.0), 0.0, 1.0)
	var reach := lerpf(MAX_REACH, MIN_REACH, far) * Grid.TILE_SIZE
	var cone := lerpf(CONE_NEAR, CONE_FAR, far)

	# A pool where the body was.
	if _is_floor(cell):
		_schedule_floor(position, 0.0, Grid.TILE_SIZE * 0.85, _rng.randf() * TAU, _pick(SplatterLayer.SPLATS), cell)

	var line_ends: Array[Vector2] = []
	for i in RAYS:
		# Spread evenly over the cone (or all around), with some jitter.
		var spot := (i + _rng.randf()) / RAYS
		var angle := TAU * spot if all_around else away.angle() + lerpf(-cone, cone, spot)
		var end := _trace(Vector2.from_angle(angle), reach * _rng.randf_range(0.55, 1.0))
		if end != Vector2.INF:
			line_ends.append(end)

	# Chunks land on the floor along some of the lines.
	line_ends.shuffle()
	for i in mini(CHUNKS, line_ends.size()):
		var target := line_ends[i]
		var texture: Texture2D = _pick(CANDY) if _family else _pick(GUTS)
		_flying.append({
			"kind": "chunk", "to": target - position, "land": target.distance_to(position) / FLY_SPEED,
			"texture": texture, "size": _rng.randf_range(20.0, 30.0), "angle": _rng.randf() * TAU,
			"spin": _rng.randf_range(-12.0, 12.0), "color": Color.WHITE,
		})
	for item in _flying:
		_last_landing = maxf(_last_landing, item["land"])


## Follows one line from the body. Returns the last floor point it reached
## (for chunks), or Vector2.INF if none.
func _trace(direction: Vector2, length: float) -> Vector2:
	var previous_cell := Grid.world_to_grid(position)
	var last_floor := Vector2.INF
	var next_drop := _rng.randf_range(10.0, 22.0)
	var distance := 0.0
	var hit_something := false
	while distance < length:
		distance += STEP
		var point := position + direction * distance
		var cell := Grid.world_to_grid(point)
		if cell != previous_cell:
			if not _arena.is_in_bounds(cell):
				hit_something = true
				break
			var cell_type := _arena.get_cell_type(cell)
			if cell_type == Arena.CellType.HARD_BLOCK or cell_type == Arena.CellType.SOFT_BLOCK:
				_schedule_wall(cell, previous_cell, point, direction, distance,
					cell_type == Arena.CellType.SOFT_BLOCK)
				hit_something = true
				break
			previous_cell = cell
		if distance >= next_drop and _is_floor(cell):
			# Drops get smaller the further they fly.
			var size := lerpf(24.0, 8.0, distance / length) * _rng.randf_range(0.8, 1.2)
			var texture: Texture2D = SplatterLayer.DROP if size < 14.0 else _pick(SplatterLayer.SPLATS)
			# Drops point back towards the body, like they were flung.
			_schedule_floor(point, distance / FLY_SPEED, size, (-direction).angle() + PI / 2.0, texture, cell)
			last_floor = point
			next_drop += _rng.randf_range(14.0, 26.0)
	if not hit_something:
		var end := position + direction * length
		var end_cell := Grid.world_to_grid(end)
		if _is_floor(end_cell):
			_schedule_floor(end, length / FLY_SPEED, _rng.randf_range(22.0, 34.0), _rng.randf() * TAU,
				_pick(SplatterLayer.SPLATS), end_cell)
			last_floor = end
	return last_floor


func _schedule_floor(point: Vector2, land: float, size: float, angle: float, texture: Texture2D, cell: Vector2i) -> void:
	var color := _stain_color()
	var stretch := 1.0
	if _arena.is_ice(cell):
		color.a *= ICE_ALPHA
		stretch = ICE_STRETCH
	_flying.append({
		"kind": "floor", "to": point - position, "land": land + _rng.randf_range(0.0, 0.04),
		"size": size, "angle": angle, "texture": texture, "color": color, "stretch": stretch,
	})


## The line reached a wall or crate in `cell`, coming from `from_cell`.
func _schedule_wall(cell: Vector2i, from_cell: Vector2i, point: Vector2, direction: Vector2,
		distance: float, crate: bool) -> void:
	var side := from_cell - cell
	if absi(side.x) + absi(side.y) != 1:
		# Crossed a corner: the side facing the way the line mostly travels.
		side = Vector2i(-int(signf(direction.x)), 0) if absf(direction.x) > absf(direction.y) \
			else Vector2i(0, -int(signf(direction.y)))
	var corner := Grid.grid_to_world_corner(cell)
	var along := clampf(((point.y - corner.y) if side.x != 0 else (point.x - corner.x)) / Grid.TILE_SIZE, 0.15, 0.85)
	_flying.append({
		"kind": "wall", "to": point - position, "land": distance / FLY_SPEED, "cell": cell, "side": side,
		"along": along, "crate": crate, "size": _rng.randf_range(16.0, 26.0), "color": _stain_color(),
		"angle": 0.0, "texture": null,
	})


func _is_floor(cell: Vector2i) -> bool:
	if not _arena.is_in_bounds(cell) or _arena.is_hole(cell):
		return false
	var cell_type := _arena.get_cell_type(cell)
	return cell_type != Arena.CellType.HARD_BLOCK and cell_type != Arena.CellType.SOFT_BLOCK


func _stain_color() -> Color:
	if _family:
		return Color.from_hsv(_rng.randf(), 0.55, 1.0, 0.88)
	return Color(BLOOD_COLOR.lightened(_rng.randf_range(-0.12, 0.12)), BLOOD_COLOR.a)


func _pick(textures: Array[Texture2D]) -> Texture2D:
	return textures[_rng.randi_range(0, textures.size() - 1)]


# =============================================================================
# LANDING
# =============================================================================

func _land(item: Dictionary) -> void:
	if not is_instance_valid(_arena):
		return
	var layer := _arena.get_splatter()
	var point: Vector2 = position + item["to"]
	match item["kind"]:
		"floor":
			var stain := layer.add_floor(item["texture"], point, item["size"], item["angle"], item["color"], item["stretch"])
			if _family:
				for i in _rng.randi_range(1, 2):
					var offset: Vector2 = Vector2.from_angle(_rng.randf() * TAU) * item["size"] * _rng.randf_range(0.0, 0.4)
					layer.add_sparkle(stain, offset, _rng.randf_range(2.5, 4.5), _rng.randf() * TAU)
		"wall":
			layer.add_wall(item["cell"], item["side"], item["along"], item["size"], item["color"], item["crate"], _rng)
		"chunk":
			layer.add_floor(item["texture"], point, item["size"], item["angle"] + item["spin"] * item["land"], Color.WHITE)


# =============================================================================
# DRAWING THE BURST
# =============================================================================

func _draw() -> void:
	# A puff of red mist (or a rainbow ring) at the moment it bursts.
	if _time < 0.3:
		var k := _time / 0.3
		if _family:
			for i in 6:
				var color := Color.from_hsv(i / 6.0, 0.6, 1.0, 0.8 * (1.0 - k))
				draw_arc(Vector2.ZERO, 12.0 + 50.0 * k + i * 4.0, 0.0, TAU, 32, color, 3.0, true)
		else:
			draw_circle(Vector2.ZERO, 14.0 + 40.0 * k, Color(BLOOD_COLOR, 0.5 * (1.0 - k)))

	# Everything still in the air.
	for item in _flying:
		var land: float = item["land"]
		if item.get("landed", false) or land <= 0.0:
			continue
		var k := _time / land
		var to: Vector2 = item["to"]
		# A little arc: bigger in the middle of the flight (higher up).
		var lift := 1.0 + 0.6 * sin(PI * k)
		var point := to * k
		match item["kind"]:
			"chunk":
				var texture: Texture2D = item["texture"]
				var scale_value: float = item["size"] / texture.get_size().x * lift
				draw_set_transform(point, item["angle"] + item["spin"] * _time, Vector2.ONE * scale_value)
				draw_texture(texture, -texture.get_size() * 0.5)
				draw_set_transform(Vector2.ZERO)
			_:
				var color: Color = item["color"]
				color.a = 1.0
				draw_circle(point, clampf(item["size"] * 0.12, 1.5, 4.0) * lift, color)
