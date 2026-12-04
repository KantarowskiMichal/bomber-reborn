@tool
class_name ModelPreview
extends Control
## Draws a player model's shape in its color - for menus like the Players
## screen. @tool makes it show up in the editor too.

@export_range(0, 7) var model := 0:
	set(value):
		model = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(44, 44)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	var color := PlayerModels.get_color(model)
	var points := PlayerShapes.by_name(PlayerModels.get_shape(model), radius)
	for i in points.size():
		points[i] += size * 0.5
	draw_colored_polygon(points, color)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, color.darkened(0.6), 2.5, true)
