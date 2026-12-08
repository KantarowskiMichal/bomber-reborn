class_name SmokePuff
extends Node2D
## A quick puff of smoke (a decoy appearing or popping): a ring of little
## clouds bursting out and fading. Frees itself.

const TIME := 0.55
const PUFFS := 9
var _time := 0.0


func _ready() -> void:
	z_as_relative = false
	z_index = 27


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	for i in PUFFS:
		var direction := Vector2.RIGHT.rotated(TAU * i / PUFFS + 0.3)
		var at := direction * (6.0 + 26.0 * ease(t, 0.4)) + Vector2(0, -10.0 * t)
		draw_circle(at, 9.0 * (1.0 - t * 0.5), Color(0.85, 0.86, 0.9, 0.85 * (1.0 - t)))
	draw_circle(Vector2.ZERO, 16.0 * (1.0 - t), Color(1, 1, 1, 0.6 * (1.0 - t)))
