class_name OrbitalMarker
extends Node2D
## An orbital strike on its way (the item - see Gadgets): the area it'll
## hit, marked in red - a ring closing in and blinking faster until the
## missiles come. Frees itself then.

const COLOR := Color(1.0, 0.25, 0.2)
var _radius := 96.0
var _delay := 1.0
var _time := 0.0


func setup(at: Vector2, radius: float, delay: float) -> void:
	position = at
	_radius = radius
	_delay = maxf(delay, 0.05)
	z_index = 3


func _process(delta: float) -> void:
	_time += delta
	if _time >= _delay + 0.6:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := minf(_time / _delay, 1.0)
	var blink := 0.5 + 0.5 * sin(_time * lerpf(6.0, 30.0, k))
	draw_circle(Vector2.ZERO, _radius, Color(COLOR, 0.12 + 0.12 * blink))
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, Color(COLOR, 0.8), 2.5, true)
	draw_arc(Vector2.ZERO, lerpf(_radius * 1.6, _radius, k), 0.0, TAU, 48, Color(COLOR, 0.5 * blink), 2.0, true)
	for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(side * _radius * 0.3, side * _radius * 0.9, Color(COLOR, 0.7), 2.0, true)
