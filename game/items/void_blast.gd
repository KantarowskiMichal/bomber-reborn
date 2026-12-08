class_name VoidBlast
extends Node2D
## A void bomb going off (see Arena.void_blast): no fire - a vortex tears
## open over the 3 x 3 tiles round it, dark arms whirling faster as specks
## and shards are sucked in from the edges, then it snaps shut in a flash
## of violet. Purely visual (the tiles crumbling are their own effect);
## frees itself.

const TIME := 0.8
const GLOW := Color(0.6, 0.25, 1.0)
const SHARDS := 16

var _time := 0.0
## How many tiles round it fall (1: 3 x 3).
var _size := 1
## Per shard: [start (unit square, round the 3 x 3), spin, size].
var _shards: Array[Array] = []


func setup(at: Vector2, size := 1) -> void:
	position = at
	_size = maxi(size, 0)
	z_index = 8  # over the floor and bombs, under the players
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	for i in SHARDS:
		var angle := TAU * i / SHARDS + rng.randf_range(-0.2, 0.2)
		_shards.append([Vector2.RIGHT.rotated(angle) * rng.randf_range(1.2, 1.6), rng.randf_range(-8.0, 8.0),
			rng.randf_range(2.0, 4.5)])


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	var reach := Grid.TILE_SIZE * (_size + 0.5)
	# Opening, then collapsing in on itself.
	var size := reach * (ease(minf(t / 0.35, 1.0), 0.4) * (1.0 - smoothstep(0.7, 1.0, t)))
	draw_circle(Vector2.ZERO, size * 1.1, Color(GLOW, 0.25))
	draw_circle(Vector2.ZERO, size, Color(0.05, 0.0, 0.1, 0.85))
	for arm in 4:
		var points := PackedVector2Array()
		for i in 16:
			var k := i / 15.0
			points.append(Vector2.RIGHT.rotated(_time * (6.0 + 14.0 * t) + arm * TAU / 4.0 + k * 3.5) * size * k)
		draw_polyline(points, Color(GLOW.lightened(0.3), 0.9), 3.0 * (1.0 - k_fade(t)) + 1.0, true)
	# Shards and specks sucked in from round the edges, spinning.
	for shard in _shards:
		var pull := ease(t, 2.0)
		var at: Vector2 = (shard[0] as Vector2) * reach * (1.0 - pull)
		var spin: float = shard[1] * _time
		var s: float = shard[2] * (1.0 - pull * 0.6)
		draw_set_transform(at, spin)
		draw_rect(Rect2(-Vector2.ONE * s * 0.5, Vector2.ONE * s), Color(0.75, 0.6, 1.0, 1.0 - pull * 0.5))
	draw_set_transform(Vector2.ZERO)
	# Snapping shut: a flash.
	if t > 0.85:
		var flash := (t - 0.85) / 0.15
		draw_circle(Vector2.ZERO, reach * 0.6 * flash, Color(0.9, 0.75, 1.0, 0.8 * (1.0 - flash)))


static func k_fade(t: float) -> float:
	return smoothstep(0.6, 1.0, t)
