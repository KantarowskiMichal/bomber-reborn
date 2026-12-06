class_name WarpTrail
extends Node2D
## Going through a warp field (see Arena.show_teleport): the field ripples
## where it was entered - light sucked in - a crackling bolt of lightning
## shows the way through (bending at each bounce off the field's edge), with
## a spark racing along it, and the field ripples out where it was left.
## Purely visual; frees itself.

const TIME := 0.5
## The bolt redraws its jagged shape this often (s).
const FLICKER := 0.05
const SEGMENT := 14.0
const JITTER := 7.0

var _from := Vector2.ZERO
var _to := Vector2.ZERO
## The way through: _from, each bounce, _to.
var _points := PackedVector2Array()
var _color := Color.WHITE
var _time := 0.0
var _next_flicker := 0.0
var _bolt := PackedVector2Array()
var _rng := RandomNumberGenerator.new()


func setup(from: Vector2, to: Vector2, color: Color, bounces := PackedVector2Array()) -> void:
	_from = from
	_to = to
	_points = PackedVector2Array([from]) + bounces + PackedVector2Array([to])
	_color = color
	z_index = 11
	z_as_relative = false
	_rng.randomize()
	_make_bolt()


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
		return
	if _time >= _next_flicker:
		_next_flicker = _time + FLICKER
		_make_bolt()
	queue_redraw()


## A jagged line from entry to exit, through each bounce: straight at the
## ends and bounces, wild in between.
func _make_bolt() -> void:
	_bolt.clear()
	_bolt.append(_points[0])
	for leg in _points.size() - 1:
		var a := _points[leg]
		var b := _points[leg + 1]
		var steps := maxi(2, ceili(a.distance_to(b) / SEGMENT))
		var across := (b - a).orthogonal().normalized()
		for i in range(1, steps + 1):
			var t := float(i) / steps
			var wobble := 0.0 if i == steps else _rng.randf_range(-JITTER, JITTER) * sin(t * PI)
			_bolt.append(a.lerp(b, t) + across * wobble)


## The point `along` (0-1) of the way through, measured along its legs.
func _point_along(along: float) -> Vector2:
	var total := 0.0
	for leg in _points.size() - 1:
		total += _points[leg].distance_to(_points[leg + 1])
	var left := along * total
	for leg in _points.size() - 1:
		var length := _points[leg].distance_to(_points[leg + 1])
		if left <= length and length > 0.0:
			return _points[leg].lerp(_points[leg + 1], left / length)
		left -= length
	return _to


func _draw() -> void:
	var t := _time / TIME
	var fade := 1.0 - t
	# The ripples: sucked in at the entry, pushed out at the exit.
	for i in 3:
		var phase := clampf(t * 1.6 - i * 0.15, 0.0, 1.0)
		if phase <= 0.0 or phase >= 1.0:
			continue
		var ring_fade := (1.0 - phase) * 0.8
		draw_arc(_from, 26.0 * (1.0 - phase) + 3.0, 0.0, TAU, 24, Color(_color, ring_fade), 2.0, true)
		draw_arc(_to, 4.0 + 26.0 * phase, 0.0, TAU, 24, Color(_color, ring_fade), 2.0, true)
	for i in 8:
		var direction := Vector2.from_angle(i * TAU / 8.0 + 0.3)
		var pull := clampf(t * 2.0, 0.0, 1.0)
		draw_line(_from + direction * lerpf(24.0, 4.0, pull), _from + direction * lerpf(14.0, 2.0, pull),
			Color(1, 1, 1, fade * 0.7), 1.5, true)
	# The bolt: a wide glow and a bright core, then a spark racing along it.
	if _bolt.size() >= 2:
		draw_polyline(_bolt, Color(_color, 0.35 * fade), 7.0, true)
		draw_polyline(_bolt, Color(_color.lightened(0.6), 0.9 * fade), 2.0, true)
		var along := clampf(t * 2.5, 0.0, 1.0)
		draw_circle(_point_along(along), 4.0 * fade + 1.0, Color(1, 1, 1, fade))
