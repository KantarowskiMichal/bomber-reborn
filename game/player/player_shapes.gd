class_name PlayerShapes
## Polygon outlines used to tell players apart (besides color).
## Each function returns the points of a shape centered on (0, 0) with radius r.


## Shape for a player id (1-based): star, triangle, hexagon, circle.
static func for_player(player_id: int, r: float) -> PackedVector2Array:
	match player_id:
		1:
			return star(r)
		2:
			return triangle(r)
		3:
			return hexagon(r)
		_:
			return circle(r)


static func star(r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var inner := r * 0.4
	for i in range(10):
		var angle := (i * TAU / 10) - TAU / 4
		var radius := r if i % 2 == 0 else inner
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points


static func triangle(r: float) -> PackedVector2Array:
	return _regular_polygon(3, r, -TAU / 4)


static func hexagon(r: float) -> PackedVector2Array:
	return _regular_polygon(6, r, 0.0)


static func circle(r: float) -> PackedVector2Array:
	return _regular_polygon(12, r, 0.0)


static func _regular_polygon(sides: int, r: float, start_angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(sides):
		var angle := i * TAU / sides + start_angle
		points.append(Vector2(cos(angle), sin(angle)) * r)
	return points
