class_name SwapBeam
extends Node2D
## A swap ray (the item - see Gadgets): a crackling beam joining the two
## players about to trade places, both shimmering, for the swap's time.
## Frees itself.

const COLOR := Color(0.4, 0.85, 1.0)
var _a: Player
var _b: Player
var _life := 0.25
var _time := 0.0


func setup(a: Player, b: Player, life: float) -> void:
	_a = a
	_b = b
	_life = maxf(life, 0.05)
	z_as_relative = false
	z_index = 27


func _process(delta: float) -> void:
	_time += delta
	if _time >= _life + 0.15 or not is_instance_valid(_a) or not is_instance_valid(_b):
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade := clampf((_life + 0.15 - _time) / 0.15, 0.0, 1.0)
	var from := _a.position
	var to := _b.position
	var side := (to - from).orthogonal().normalized()
	var bolt := PackedVector2Array([from])
	for i in range(1, 8):
		var t := i / 8.0
		bolt.append(from.lerp(to, t) + side * sin(_time * 70.0 + i * 2.1) * 6.0)
	bolt.append(to)
	draw_polyline(bolt, Color(COLOR, 0.4 * fade), 8.0, true)
	draw_polyline(bolt, Color(1, 1, 1, 0.9 * fade), 2.0, true)
	for at: Vector2 in [from, to]:
		draw_arc(at, GameSettings.player_hitbox_size * 0.5 + 4.0 + 3.0 * sin(_time * 40.0), 0.0, TAU, 24,
			Color(COLOR, 0.8 * fade), 2.5, true)
