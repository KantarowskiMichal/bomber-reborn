@tool
class_name ModelPreview
extends Control
## Draws a player model's shape in its color - for menus like the Players
## screen. Model -1 ("not selected", Lobby.NO_MODEL): a dashed empty circle
## with a question mark. @tool makes it show up in the editor too.

const EMPTY_COLOR := Color(0.45, 0.48, 0.6)

@export_range(-1, 7) var model := 0:
	set(value):
		model = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(44, 44)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	if model < 0:
		for i in 12:  # dashed circle
			var from := TAU * i / 12.0
			draw_arc(size * 0.5, radius, from, from + TAU / 24.0, 4, EMPTY_COLOR, 2.0, true)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, size.y * 0.5 + 8), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, EMPTY_COLOR)
		return
	var color := PlayerModels.get_color(model)
	var points := PlayerShapes.by_name(PlayerModels.get_shape(model), radius)
	for i in points.size():
		points[i] += size * 0.5
	draw_colored_polygon(points, color)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, color.darkened(0.6), 2.5, true)
