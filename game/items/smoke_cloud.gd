class_name SmokeCloud
extends Node2D
## A smoke bomb's cloud (the item - see Gadgets): thick grey smoke billowing
## over an area, over everything in it - players and all - so nobody can
## see who's in there. It swells up, hangs, then thins away.

const PUFFS := 22
const COLOR := Color(0.62, 0.64, 0.7)

var _radius := 64.0
var _life := 6.0
var _time := 0.0
## Per puff: [offset (unit circle), size, drift phase].
var _puffs: Array[Array] = []


func setup(at: Vector2, radius_tiles: float, life: float) -> void:
	position = at
	_radius = radius_tiles * Grid.TILE_SIZE
	_life = maxf(life, 0.5)
	z_as_relative = false
	z_index = 28  # over players, their HUDs and bombs
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	for i in PUFFS:
		var offset := Vector2.RIGHT.rotated(rng.randf() * TAU) * sqrt(rng.randf())
		_puffs.append([offset, rng.randf_range(0.35, 0.55), rng.randf() * TAU])


## True if `point` (arena px) is hidden in the cloud (while it's thick).
func hides(point: Vector2) -> bool:
	return _time < _life - 0.5 and point.distance_to(position) < _radius * 0.95


func _process(delta: float) -> void:
	_time += delta
	if _time >= _life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var grow := minf(_time / 0.4, 1.0)
	var fade := clampf((_life - _time) / 1.0, 0.0, 1.0)
	for puff in _puffs:
		var drift := Vector2(sin(_time * 0.7 + puff[2]), cos(_time * 0.5 + puff[2])) * 6.0
		var at: Vector2 = (puff[0] as Vector2) * _radius * 0.85 * grow + drift
		var size: float = puff[1] * _radius * grow
		draw_circle(at + Vector2(0, 4), size, Color(COLOR.darkened(0.3), 0.9 * fade))
		draw_circle(at, size, Color(COLOR, 0.95 * fade))
		draw_circle(at + Vector2(-size * 0.25, -size * 0.25), size * 0.5, Color(COLOR.lightened(0.25), 0.6 * fade))
