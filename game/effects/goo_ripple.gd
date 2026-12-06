class_name GooRipple
extends Node2D
## A ring spreading through sticky goo where something wades or slides
## through it (see Player and Bomb). Purely visual; frees itself.

const TIME := 0.6
const COLOR := Color(0.85, 0.6, 1.0)

var _time := 0.0
var _size := 1.0


func setup(at: Vector2, size := 1.0) -> void:
	position = at
	_size = size
	z_index = -1  # on the goo (added after it), under whoever made it


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	var fade := 1.0 - t
	# Flattened rings: the goo seen at an angle.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
	draw_arc(Vector2.ZERO, (6.0 + 20.0 * t) * _size, 0.0, TAU, 24, Color(COLOR, 0.75 * fade), 2.0, true)
	if t > 0.25:
		var inner := (t - 0.25) / 0.75
		draw_arc(Vector2.ZERO, (4.0 + 12.0 * inner) * _size, 0.0, TAU, 20, Color(COLOR, 0.5 * (1.0 - inner)), 1.5, true)
	draw_set_transform(Vector2.ZERO)
