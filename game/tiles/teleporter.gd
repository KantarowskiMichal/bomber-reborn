class_name Teleporter
extends Node2D
## Teleporter pad: step onto it (or a bomb lands, slides or is carried onto
## it) and you come out on its twin - the other pad of the same color (see
## Arena.teleporter_exit). A glowing ring with a swirl turning inside.

## The pads' colors, one per pair.
const COLORS: Array[Color] = [Color("ff9f1c"), Color("2ec4f1"), Color("ff4fa3"), Color("7bd84a")]
const PLATE_COLOR := Color("1c2133")
const ARMS := 3

## Which pair it belongs to (0..COLORS.size() - 1).
var pair := 0

var _time := 0.0


func set_pair(value: int) -> void:
	pair = value
	queue_redraw()


func _ready() -> void:
	z_index = -1


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var center := Vector2.ONE * size * 0.5
	var color := COLORS[pair % COLORS.size()]
	draw_rect(Rect2(0, 0, size, size), PLATE_COLOR)
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	draw_circle(center, size * 0.42, Color(color, 0.12 + 0.1 * pulse))
	draw_circle(center, size * 0.3, Color(color.darkened(0.6), 0.9))
	# The swirl: arms curling in towards the middle, turning.
	for arm in ARMS:
		var points := PackedVector2Array()
		for i in 10:
			var t := i / 9.0
			var angle := -_time * 3.0 + arm * TAU / ARMS + t * 2.6
			points.append(center + Vector2.from_angle(angle) * size * 0.28 * (1.0 - t * 0.85))
		draw_polyline(points, Color(color.lightened(0.3), 0.85), 2.5, true)
	# Dashed outer ring turning the other way.
	var dashes := 10
	for i in dashes:
		var start := _time * 1.2 + i * TAU / dashes
		draw_arc(center, size * 0.4, start, start + TAU / dashes * 0.55, 6, color, 3.0, true)
	draw_circle(center, 3.0 + pulse * 2.0, Color(1, 1, 1, 0.8))
