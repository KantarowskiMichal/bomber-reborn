class_name GooRipple
extends Node2D
## A ring spreading through sticky goo where something wades or slides
## through it (see Player and Bomb). It stays in the goo: the part of the
## ring past the goo's edge isn't drawn. Purely visual; frees itself.

const TIME := 0.6
const COLOR := Color(0.85, 0.6, 1.0)
## Points round each ring (it's drawn piece by piece, to cut it at the edge).
const SEGMENTS := 32

var _time := 0.0
var _size := 1.0
## Where the goo is (null: draw the whole ring).
var _arena: Arena = null


func setup(at: Vector2, size := 1.0, arena: Arena = null) -> void:
	position = at
	_size = size
	_arena = arena
	z_index = -1  # on the goo (added after it), under whoever made it


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	var fade := 1.0 - t
	_ring((6.0 + 20.0 * t) * _size, Color(COLOR, 0.75 * fade), 2.0)
	if t > 0.25:
		var inner := (t - 0.25) / 0.75
		_ring((4.0 + 12.0 * inner) * _size, Color(COLOR, 0.5 * (1.0 - inner)), 1.5)


## A flattened ring (the goo seen at an angle), only where it's over goo.
func _ring(radius: float, color: Color, width: float) -> void:
	var piece := PackedVector2Array()
	for i in SEGMENTS + 1:
		var angle := TAU * i / SEGMENTS
		var point := Vector2(cos(angle) * radius, sin(angle) * radius * 0.55)
		if _in_goo(point):
			piece.append(point)
			continue
		if piece.size() > 1:
			draw_polyline(piece, color, width, true)
		piece.clear()
	if piece.size() > 1:
		draw_polyline(piece, color, width, true)


func _in_goo(point: Vector2) -> bool:
	return _arena == null or _arena.is_sticky(Grid.world_to_grid(position + point))
