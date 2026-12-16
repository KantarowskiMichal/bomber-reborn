class_name StormStrike
extends Node2D
## A lightning strike in storm mist (see Arena._update_storms): a crackling
## ring marks the tile for `warning` seconds, closing in, then a bolt comes
## down out of the sky with a flash. `landed` is when it hits - on the host
## the arena sets that tile alight then; on a client it's only shown.

signal landed(cell: Vector2i)

const BOLT_COLOR := Color(0.85, 0.92, 1.0)
const GLOW_COLOR := Color(0.45, 0.6, 1.0)
## How long the bolt and flash stay after it hits.
const FLASH_TIME := 0.35
## How far above the tile the bolt starts, in tiles.
const BOLT_HEIGHT := 5.0
const BOLT_SEGMENTS := 9
## Over everything in the arena: the bolt comes from above.
const Z_INDEX := 40

var cell := Vector2i.ZERO
var warning := 1.0

var _time := 0.0
var _struck := false
var _bolt := PackedVector2Array()


func setup(at_cell: Vector2i, warning_time: float) -> void:
	cell = at_cell
	warning = maxf(warning_time, 0.01)
	position = Grid.grid_to_world(cell)


func _ready() -> void:
	z_index = Z_INDEX
	# A jagged path from the sky down to the tile, its own each strike.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([cell, Time.get_ticks_usec()])
	var top := -float(Grid.TILE_SIZE) * BOLT_HEIGHT
	for i in BOLT_SEGMENTS + 1:
		var t := float(i) / BOLT_SEGMENTS
		var sway := 0.0 if i == 0 or i == BOLT_SEGMENTS else rng.randf_range(-14.0, 14.0)
		_bolt.append(Vector2(sway, lerpf(top, 0.0, t)))


func _process(delta: float) -> void:
	_time += delta
	if not _struck and _time >= warning:
		_struck = true
		landed.emit(cell)
	if _time >= warning + FLASH_TIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	if not _struck:
		# The mark: a ring closing in on the tile, flickering faster as the
		# strike nears, with sparks jumping inside it.
		var t := clampf(_time / warning, 0.0, 1.0)
		var flicker := 0.5 + 0.5 * sin(_time * lerpf(10.0, 40.0, t))
		var radius := lerpf(size * 0.55, size * 0.3, t)
		draw_circle(Vector2.ZERO, radius, Color(GLOW_COLOR, 0.12 + 0.2 * t))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(BOLT_COLOR, 0.45 + 0.45 * flicker), 2.5, true)
		for k in 3:
			var angle := _time * 7.0 + TAU * k / 3.0
			var from := Vector2.RIGHT.rotated(angle) * radius * 0.3
			var to := Vector2.RIGHT.rotated(angle + 0.6) * radius * 0.85
			draw_line(from, to, Color(BOLT_COLOR, 0.6 * flicker), 1.5, true)
		return
	# The strike: the bolt with its glow, and a flash on the tile.
	var fade := clampf(1.0 - (_time - warning) / FLASH_TIME, 0.0, 1.0)
	draw_circle(Vector2.ZERO, size * 0.9, Color(BOLT_COLOR, 0.45 * fade))
	draw_polyline(_bolt, Color(GLOW_COLOR, 0.5 * fade), 10.0, true)
	draw_polyline(_bolt, Color(BOLT_COLOR, fade), 3.5, true)
