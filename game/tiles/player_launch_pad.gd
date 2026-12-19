class_name PlayerLaunchPad
extends Node2D
## Player launch pad: a springy pad in the floor that flings any player who
## steps on it high into the air onto a random tile (see
## Arena.launch_player) - of its landing zone, if it has one. Bombs lie on
## it like on floor.
##
## A round rubber pad on a coiled spring, chevrons pointing up, ringed with
## green hazard marks; it squashes down and springs up when it fires (fire()).

const PLATE_COLOR := Color("23283a")
const RIM_COLOR := Color("8a93ad")
const HAZARD := Color("3ddc84")
const PAD_COLOR := Color("1f9e5d")
const PAD_LIGHT := Color("7ff0b0")
const FIRE_TIME := 0.5

## Working (false: switched off - wired to a button, see Wiring.is_switched_off):
## dimmed and still.
var powered := true:
	set(value):
		powered = value
		modulate = Color.WHITE if powered else Color(0.5, 0.5, 0.56)
		queue_redraw()

var _time := 0.0
## Seconds since it last fired (the bounce and the ring).
var _since_fired := 10.0


func _ready() -> void:
	z_index = -1


## A player shoots up: the pad springs and a ring spreads.
func fire() -> void:
	_since_fired = 0.0


func _process(delta: float) -> void:
	if powered:
		_time += delta
	_since_fired += delta
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var center := Vector2.ONE * size * 0.5
	draw_rect(Rect2(0, 0, size, size), PLATE_COLOR)
	# Hazard marks round the rim.
	for i in 4:
		var angle := i * TAU / 4.0 + PI / 4.0
		draw_arc(center, size * 0.43, angle - 0.35, angle + 0.35, 8, HAZARD, 4.0, true)
	# The spring under the pad: rings showing round its edge.
	draw_circle(center, size * 0.37, Color("14171f"))
	for i in 3:
		draw_arc(center, size * (0.25 + i * 0.04), 0.0, TAU, 32, Color(RIM_COLOR, 0.5), 1.5, true)
	# The pad: squashed right after firing, then overshooting as it springs.
	var t := clampf(_since_fired / FIRE_TIME, 0.0, 1.0)
	var spring := 1.0 if t >= 1.0 else 1.0 - 0.25 * cos(t * TAU * 1.5) * (1.0 - t)
	var radius := size * 0.3 * spring
	draw_circle(center, radius, PAD_COLOR)
	draw_arc(center, radius, 0.0, TAU, 32, PAD_LIGHT, 2.5, true)
	# Chevrons pointing up, glowing in turn.
	for i in 2:
		var glow := 0.45 + 0.55 * maxf(sin(_time * 5.0 - i * 1.3), 0.0)
		var tip := center + Vector2(0, -radius * 0.45 + i * radius * 0.5)
		var wing := Vector2(radius * 0.45, radius * 0.3)
		draw_polyline(PackedVector2Array([tip + Vector2(-wing.x, wing.y), tip, tip + wing]),
			Color(PAD_LIGHT, glow), 3.5, true)
	if t < 1.0:
		draw_arc(center, size * (0.3 + t * 0.45), 0.0, TAU, 32, Color(PAD_LIGHT, 1.0 - t), 3.0, true)
