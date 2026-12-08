class_name GooSplash
extends Node2D
## A heavy stomp in sticky goo (a juggernaut wading through): blobs of goo
## fly up and splat back down - only over the goo. Purely visual; frees
## itself.

const TIME := 0.55
const BLOBS := 7
const COLOR := Color(0.78, 0.5, 0.95)

var _time := 0.0
## Per blob: [direction on the ground, how far, how high, size].
var _blobs: Array[Array] = []
var _arena: Arena = null


func setup(at: Vector2, arena: Arena = null) -> void:
	position = at
	_arena = arena
	z_index = 4  # over the goo and floor, under bombs and players
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	for i in BLOBS:
		_blobs.append([Vector2.RIGHT.rotated(rng.randf() * TAU) * Vector2(1.0, 0.55),
			rng.randf_range(10.0, 26.0), rng.randf_range(12.0, 26.0), rng.randf_range(2.0, 3.5)])


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	for blob in _blobs:
		var ground: Vector2 = blob[0] * (blob[1] as float) * t
		if _arena and not _arena.is_sticky(Grid.world_to_grid(position + ground)):
			continue
		var up: float = blob[2] * 4.0 * t * (1.0 - t)  # up and back down
		var size: float = blob[3]
		draw_circle(ground + Vector2(0, -up), size * (1.0 - 0.3 * t), Color(COLOR, 1.0 - t * t))
		if t > 0.7:
			draw_set_transform(ground, 0.0, Vector2(1.0, 0.5))
			draw_circle(Vector2.ZERO, size * 1.4, Color(COLOR, 0.6 * (1.0 - t)))  # the splat
			draw_set_transform(Vector2.ZERO)
