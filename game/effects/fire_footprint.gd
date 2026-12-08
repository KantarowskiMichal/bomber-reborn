class_name FireFootprint
extends Node2D
## Max fire: embers shed behind a player walking on fire - a few little
## flames that drift back the way they came from, rising, flickering and
## shrinking away. Purely visual; frees itself.

const TIME := 0.7
const EMBERS := 4
const COLORS: Array[Color] = [Color(1.0, 0.3, 0.08), Color(1.0, 0.65, 0.15), Color(1.0, 0.92, 0.55)]

var _time := 0.0
## Per ember: [start offset, velocity (px/s), size, flicker phase].
var _embers: Array[Array] = []


## `at`: the player's feet; `moving`: the way they're going (the embers
## drift the other way).
func setup(at: Vector2, moving: Vector2 = Vector2.ZERO) -> void:
	position = at
	z_index = 4  # over the floor, under bombs and players
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	var back := -moving.normalized() if moving != Vector2.ZERO else Vector2.ZERO
	for i in EMBERS:
		var start := Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-3.0, 3.0))
		var velocity := back * rng.randf_range(15.0, 35.0) + Vector2(rng.randf_range(-8.0, 8.0), -rng.randf_range(18.0, 40.0))
		_embers.append([start, velocity, rng.randf_range(2.5, 4.5), rng.randf() * TAU])


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := _time / TIME
	var life := 1.0 - t
	for ember in _embers:
		var at: Vector2 = ember[0] + (ember[1] as Vector2) * _time
		var size: float = ember[2] * life * (0.8 + 0.2 * sin(_time * 25.0 + ember[3]))
		# A flickering tongue of flame: wide at the bottom, licking upwards.
		for layer in COLORS.size():
			var k := 1.0 - layer * 0.3
			var w := size * k
			draw_colored_polygon(PackedVector2Array([at + Vector2(-w, 0), at + Vector2(sin(_time * 13.0 + ember[3]) * 1.5, -w * 2.6),
				at + Vector2(w, 0)]), Color(COLORS[layer], minf(life * 1.5, 1.0)))
