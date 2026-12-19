class_name ArrowTile
extends Node2D
## Arrow floor tile: a bomb on it is kicked the way the arrow points (see
## Arena - placed there, thrown there, slid or carried onto it). Players walk
## over it as floor. Chevrons run along it in its direction.

const PLATE_COLOR := Color("23304a")
const RIM_COLOR := Color("3d5a8a")
const ARROW_COLOR := Color("4fd1ff")
## Chevrons per tile, and how fast they run (tiles per second).
const CHEVRONS := 3
const SPEED := 0.9

var direction := Vector2i.RIGHT

var _time := 0.0


func set_direction(value: Vector2i) -> void:
	direction = value
	queue_redraw()


func _ready() -> void:
	GameClock.shown_only(self)
	z_index = -1


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	draw_rect(Rect2(0, 0, size, size), PLATE_COLOR)
	draw_rect(Rect2(3, 3, size - 6, size - 6), RIM_COLOR, false, 2.0)
	var center := Vector2.ONE * size * 0.5
	var along := Vector2(direction)
	var across := Vector2(-along.y, along.x)
	# Chevrons drift along, fading in at the back and out at the front.
	for i in CHEVRONS:
		var t := fposmod(_time * SPEED + float(i) / CHEVRONS, 1.0)
		var tip := center + along * ((t - 0.5) * size * 0.6 + 7.0)
		var points := PackedVector2Array([tip - along * 11.0 + across * 12.0, tip, tip - along * 11.0 - across * 12.0])
		draw_polyline(points, Color(ARROW_COLOR, sin(t * PI) * 0.9), 4.0, true)
