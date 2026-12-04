class_name PlayerShapes
## Polygon outlines for player models. Each function returns the points of a
## shape centered on (0, 0) that fits inside a circle of radius r.

const NAMES: Array[String] = ["star", "triangle", "hexagon", "circle", "diamond", "square", "pentagon", "cross"]


## The shape with the given name (see NAMES). Unknown names give a circle.
static func by_name(shape: String, r: float) -> PackedVector2Array:
	match shape:
		"star":
			return star(r)
		"triangle":
			return triangle(r)
		"hexagon":
			return hexagon(r)
		"diamond":
			return diamond(r)
		"square":
			return square(r)
		"pentagon":
			return pentagon(r)
		"cross":
			return cross(r)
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


static func diamond(r: float) -> PackedVector2Array:
	return _regular_polygon(4, r, 0.0)


static func square(r: float) -> PackedVector2Array:
	return _regular_polygon(4, r, TAU / 8)


static func pentagon(r: float) -> PackedVector2Array:
	return _regular_polygon(5, r, -TAU / 4)


## A plus sign whose arm corners touch the circle.
static func cross(r: float) -> PackedVector2Array:
	var w := r * 0.38
	var a := sqrt(r * r - w * w)
	return PackedVector2Array([
		Vector2(-w, -a), Vector2(w, -a), Vector2(w, -w), Vector2(a, -w),
		Vector2(a, w), Vector2(w, w), Vector2(w, a), Vector2(-w, a),
		Vector2(-w, w), Vector2(-a, w), Vector2(-a, -w), Vector2(-w, -w),
	])


static func _regular_polygon(sides: int, r: float, start_angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(sides):
		var angle := i * TAU / sides + start_angle
		points.append(Vector2(cos(angle), sin(angle)) * r)
	return points
