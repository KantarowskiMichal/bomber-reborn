class_name LauncherTile
extends Node2D
## Bomb launcher: a hole in the floor that shoots any bomb dropped in it -
## placed, slid, carried or thrown there - high into the air onto a random
## tile (see Arena.launch_bomb). Players walk over it like floor.
##
## A ringed shaft with hazard marks, glowing hot at the bottom; it flares
## and puffs smoke when it fires (fire()).

const PLATE_COLOR := Color("23283a")
const RIM_COLOR := Color("8a93ad")
const RIM_DARK := Color("4a5068")
const HAZARD := Color("f2b632")
const SHAFT := Color("07080d")
const HEAT := Color(1.0, 0.45, 0.1)
const FIRE_TIME := 0.5

## Working (false: switched off - wired to a button, see Wiring.is_switched_off):
## dimmed and still.
var powered := true:
	set(value):
		powered = value
		modulate = Color.WHITE if powered else Color(0.5, 0.5, 0.56)
		queue_redraw()

var _time := 0.0
## Seconds since it last fired (the flare and smoke).
var _since_fired := 10.0


func _ready() -> void:
	z_index = -1


## A bomb shoots out: flare, shock ring and smoke.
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
	for i in 8:
		var angle := i * TAU / 8.0 + PI / 8.0
		draw_arc(center, size * 0.43, angle - 0.18, angle + 0.18, 6, HAZARD, 4.0, true)
	draw_circle(center, size * 0.36, RIM_DARK)
	draw_arc(center, size * 0.36, 0.0, TAU, 32, RIM_COLOR, 3.0, true)
	draw_circle(center, size * 0.29, SHAFT)
	# Heat glowing up from the bottom of the shaft, flaring when it fires.
	var flare := clampf(1.0 - _since_fired / FIRE_TIME, 0.0, 1.0)
	var glow := 0.35 + 0.15 * sin(_time * 4.0) + flare * 0.65
	for i in 4:
		var r := size * (0.22 - i * 0.045)
		draw_circle(center, r, Color(HEAT, glow * (0.25 + i * 0.18)))
	if flare > 0.0:
		var t := 1.0 - flare
		draw_arc(center, size * (0.3 + t * 0.5), 0.0, TAU, 32, Color(1, 0.85, 0.5, flare), 3.0, true)
		for i in 6:
			var direction := Vector2.from_angle(i * TAU / 6.0 + 0.4)
			draw_circle(center + direction * size * (0.2 + t * 0.35) + Vector2(0, -t * 14.0),
				6.0 + t * 8.0, Color(0.75, 0.75, 0.8, 0.45 * flare))
