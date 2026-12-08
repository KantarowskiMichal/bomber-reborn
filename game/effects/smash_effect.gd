class_name SmashEffect
extends Node2D
## A crate smashed by a juggernaut walking into it: splinters burst out of
## the tile - mostly the way they were going - spinning, falling and fading.
## Purely visual; frees itself.

const PIECES := 10
const TIME := 0.5
## A crate's color (the default).
const COLOR := Color("b8743c")

var _time := 0.0
var _color := COLOR
## Per piece: [velocity, size, spin].
var _pieces: Array[Array] = []


## `cell`: the crate; `direction`: the way the juggernaut was going (ZERO:
## every which way); `color`: what it's made of (also used for a superbomb
## blowing a tile to bits).
func setup(cell: Vector2i, direction: Vector2, color: Color = COLOR) -> void:
	position = Grid.grid_to_world(cell)
	_color = color
	z_index = 6  # over bombs and the floor
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)
	for i in PIECES:
		var angle := rng.randf() * TAU
		var velocity := Vector2.RIGHT.rotated(angle) * rng.randf_range(60.0, 160.0) + direction * 120.0
		_pieces.append([velocity, rng.randf_range(4.0, 9.0), rng.randf_range(-12.0, 12.0)])


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	for piece in _pieces:
		var at: Vector2 = piece[0] * _time + Vector2(0, 90.0 * _time * _time)
		var size: float = piece[1]
		draw_set_transform(at, piece[2] * _time)
		var color := _color.darkened(0.15 * (piece[1] as float) / 9.0)
		draw_rect(Rect2(-Vector2.ONE * size * 0.5, Vector2(size, size * 0.6)), Color(color, 1.0 - t * t))
	draw_set_transform(Vector2.ZERO)
