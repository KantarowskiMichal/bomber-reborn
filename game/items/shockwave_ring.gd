class_name ShockwaveRing
extends Node2D
## A shockwave (the item - see Gadgets): a ring of air bursting out to its
## reach, the floor rippling. Frees itself.

const TIME := 0.45
var _reach := 96.0
var _time := 0.0


func setup(at: Vector2, reach: float) -> void:
	position = at
	_reach = reach
	z_index = 6


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := ease(_time / TIME, 0.5)
	var fade := 1.0 - _time / TIME
	draw_arc(Vector2.ZERO, _reach * t, 0.0, TAU, 48, Color(0.95, 0.9, 0.6, 0.8 * fade), 6.0 * fade + 1.0, true)
	draw_arc(Vector2.ZERO, _reach * t * 0.8, 0.0, TAU, 48, Color(1, 1, 1, 0.4 * fade), 2.0, true)
	draw_circle(Vector2.ZERO, _reach * t, Color(0.95, 0.9, 0.6, 0.1 * fade))
