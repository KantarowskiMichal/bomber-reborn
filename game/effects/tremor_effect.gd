class_name TremorEffect
extends Node2D
## A juggernaut's stomp: a shock ring spreading over the ground, short cracks
## jolting out from under the foot and a puff of dust. Purely visual; frees
## itself.

const TIME := 0.5
const COLOR := Color(0.85, 0.8, 0.7)
const CRACKS := 5

var _time := 0.0
## Per crack: [direction, length, kink].
var _cracks: Array[Array] = []


func setup(at: Vector2) -> void:
	position = at
	z_index = -1  # on the floor, under bombs and players
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	for i in CRACKS:
		_cracks.append([Vector2.RIGHT.rotated(TAU * i / CRACKS + rng.randf_range(-0.4, 0.4)),
			rng.randf_range(8.0, 16.0), rng.randf_range(-0.6, 0.6)])


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	var fade := 1.0 - t
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
	draw_arc(Vector2.ZERO, 8.0 + 26.0 * t, 0.0, TAU, 32, Color(COLOR, 0.6 * fade), 3.0 * fade + 1.0, true)
	draw_set_transform(Vector2.ZERO)
	var grow := minf(t * 4.0, 1.0)
	for crack in _cracks:
		var direction: Vector2 = crack[0]
		var length: float = crack[1] * grow
		var mid := direction * length * 0.5
		var end := direction.rotated(crack[2]) * length
		draw_polyline(PackedVector2Array([Vector2.ZERO, mid, mid + end * 0.5]),
			Color(0.1, 0.1, 0.12, 0.7 * fade), 1.5, true)
	for i in 4:
		var puff := Vector2((i - 1.5) * 7.0, -t * 10.0)
		draw_circle(puff, 3.0 + 5.0 * t, Color(COLOR, 0.35 * fade))
