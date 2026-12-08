class_name LaserBeam
extends Node2D
## Sudden death's laser beams (see SuddenDeath): a beam of light from the sky
## that sweeps round the arena, faster and faster. Whoever it touches dies.
##
## It warns first (`warning` seconds): a faint flickering thread from the
## sky and a growing ring where it will strike; then it's on. Only the
## picture and where it is: the host moves it (SuddenDeath) and decides who
## it hits; clients are told where it is.

## How far from its middle it kills (px).
const REACH := 20.0
const CORE_COLOR := Color(1.0, 0.95, 0.95)
const GLOW_COLOR := Color(1.0, 0.2, 0.3)
## How high above the arena it comes from (px) - off the top of the screen.
const SKY := 1600.0

## Seconds of warning left; it's on once this reaches 0.
var warning := 0.0
## Host: its speed (px/s) and heading (unit vector).
var speed := 0.0
var heading := Vector2.RIGHT
## Host: seconds until it changes how it's turning, and how fast it turns
## (radians per second).
var turn_wait := 0.0
var turn_rate := 0.0
## Client: where the host says it is (it glides there).
var target_position := Vector2.INF

var _time := 0.0
var _total_warning := 1.0


func _ready() -> void:
	z_index = 13  # over everything on the ground


func setup(at: Vector2, warning_time: float) -> void:
	position = at
	warning = warning_time
	_total_warning = maxf(warning_time, 0.01)


func is_on() -> bool:
	return warning <= 0.0


func _process(delta: float) -> void:
	_time += delta
	if warning > 0.0:
		warning = maxf(warning - delta, 0.0)
		if warning <= 0.0:
			Audio.play(&"laser_fire")
	if target_position != Vector2.INF:
		position = position.lerp(target_position, 1.0 - exp(-14.0 * delta))
	queue_redraw()


func _draw() -> void:
	if not is_on():
		_draw_warning()
		return
	var flicker := 0.85 + 0.15 * sin(_time * 47.0)
	# The scorch where it strikes, and its glow on the floor.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, REACH * 1.9, Color(GLOW_COLOR, 0.25 * flicker))
	draw_circle(Vector2.ZERO, REACH * 1.1, Color(GLOW_COLOR, 0.5 * flicker))
	draw_circle(Vector2.ZERO, REACH * 0.6, Color(CORE_COLOR, 0.9))
	draw_set_transform(Vector2.ZERO)
	# The beam itself, from the sky: a red glow round a white-hot core.
	var width := 14.0 + 3.0 * sin(_time * 31.0)
	draw_rect(Rect2(-width, -SKY, width * 2.0, SKY), Color(GLOW_COLOR, 0.35 * flicker))
	draw_rect(Rect2(-width * 0.55, -SKY, width * 1.1, SKY), Color(GLOW_COLOR, 0.6 * flicker))
	draw_rect(Rect2(-width * 0.25, -SKY, width * 0.5, SKY), CORE_COLOR)
	# Sparks spraying off where it strikes.
	for i in 6:
		var t := fposmod(_time * 3.0 + i / 6.0, 1.0)
		var direction := Vector2.RIGHT.rotated(i * 1.7 + floorf(_time * 3.0 + i / 6.0) * 2.3)
		var at := direction * Vector2(1.0, 0.5) * REACH * (0.5 + 1.5 * t) + Vector2(0, -12.0 * t * (1.0 - t) * 4.0)
		draw_circle(at, 2.0 * (1.0 - t) + 0.5, Color(1.0, 0.8, 0.5, 1.0 - t))


## Coming: a faint thread of light flickering down from the sky, and a ring
## closing in on where it will strike - both stronger as it gets close.
func _draw_warning() -> void:
	var k := 1.0 - warning / _total_warning
	var flicker := 0.5 + 0.5 * sin(_time * (10.0 + 30.0 * k))
	draw_rect(Rect2(-1.5 - 2.0 * k, -SKY, 3.0 + 4.0 * k, SKY), Color(GLOW_COLOR, (0.1 + 0.3 * k) * flicker))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	var ring := lerpf(REACH * 3.0, REACH, k)
	draw_arc(Vector2.ZERO, ring, 0.0, TAU, 40, Color(GLOW_COLOR, 0.3 + 0.5 * k), 2.0 + 2.0 * k, true)
	draw_circle(Vector2.ZERO, REACH * k, Color(GLOW_COLOR, 0.25 * k * flicker))
	draw_set_transform(Vector2.ZERO)
