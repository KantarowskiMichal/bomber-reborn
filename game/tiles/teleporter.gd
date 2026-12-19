class_name Teleporter
extends Node2D
## Teleporter pad: step onto it (or a bomb lands, slides or is carried onto
## it) and you come out on another pad with the same id - a random one if
## there are more than two (see Arena.passage_exit). A glowing ring with a
## swirl turning inside, in the pad's own color (set in the level editor).

const PLATE_COLOR := Color("1c2133")
const ARMS := 3

## Pads with the same id lead to each other.
var pad_id := 1
var color := LevelData.TELEPORTER_COLORS[0]

## Working (false: switched off - wired to a button, see Wiring.is_switched_off):
## dimmed and still.
var powered := true:
	set(value):
		powered = value
		modulate = Color.WHITE if powered else Color(0.5, 0.5, 0.56)
		queue_redraw()

var _time := 0.0


func setup(id: int, pad_color: Color) -> void:
	pad_id = id
	color = pad_color
	queue_redraw()


func _ready() -> void:
	z_index = -1


func _process(delta: float) -> void:
	if powered:
		_time += delta
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var center := Vector2.ONE * size * 0.5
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
