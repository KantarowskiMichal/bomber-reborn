@tool
class_name MenuBackground
extends Control
## Full-screen backdrop for menu screens: a dark vertical gradient with a faint
## tile grid, echoing the arena. @tool makes it render in the editor too.

@export var top_color := Color(0.09, 0.1, 0.16)
@export var bottom_color := Color(0.035, 0.04, 0.07)
@export var grid_color := Color(1, 1, 1, 0.035)
@export var cell_size := 64


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_polygon(
		PackedVector2Array([rect.position, Vector2(rect.end.x, 0), rect.end, Vector2(0, rect.end.y)]),
		PackedColorArray([top_color, top_color, bottom_color, bottom_color])
	)
	var x := 0.0
	while x <= size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid_color)
		x += cell_size
	var y := 0.0
	while y <= size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), grid_color)
		y += cell_size
