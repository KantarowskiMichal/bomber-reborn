class_name PortalPad
extends Teleporter
## A portal (the item - see Gadgets): a teleporter pad a player put down,
## in their color - a swirling hole in the floor rather than a plate.

func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var center := Vector2.ONE * size * 0.5
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	draw_set_transform(center, 0.0, Vector2(1.0, 0.75))
	draw_circle(Vector2.ZERO, size * 0.44, Color(color, 0.25 + 0.15 * pulse))
	draw_circle(Vector2.ZERO, size * 0.34, Color(0.04, 0.04, 0.08, 0.95))
	for i in 3:
		var from := _time * 3.0 + TAU * i / 3.0
		draw_arc(Vector2.ZERO, size * (0.12 + 0.07 * i), from, from + 2.2, 12, Color(color.lightened(0.3), 0.9), 2.0, true)
	draw_arc(Vector2.ZERO, size * 0.44, 0.0, TAU, 32, color, 2.5, true)
	draw_set_transform(Vector2.ZERO)
