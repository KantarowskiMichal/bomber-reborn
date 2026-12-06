class_name TeleportFlash
extends Node2D
## A burst of light where something vanished or appeared through a warp or
## teleporter: a ring that shrinks in (leaving) or bursts out (arriving),
## with sparkles. Purely visual; frees itself. Put on the player (or bomb)
## arriving, it moves with them.

const TIME := 0.4

var _color := Color.WHITE
var _arriving := true
var _time := 0.0


## at: where (in its parent's space); color; arriving or leaving.
func setup(at: Vector2, color: Color, arriving: bool) -> void:
	position = at
	_color = color
	_arriving = arriving
	z_index = 11  # over the players
	z_as_relative = false


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	var grow := t if _arriving else 1.0 - t
	var fade := 1.0 - t
	draw_circle(Vector2.ZERO, 30.0 * grow, Color(_color, 0.25 * fade))
	draw_arc(Vector2.ZERO, 8.0 + 26.0 * grow, 0.0, TAU, 28, Color(_color.lightened(0.4), fade), 3.0, true)
	for i in 6:
		var direction := Vector2.from_angle(i * TAU / 6.0 + t * 2.0)
		draw_circle(direction * (10.0 + 22.0 * grow), 2.5 * fade, Color(1, 1, 1, fade))
