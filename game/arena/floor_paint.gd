class_name FloorPaint
## Painted floor (LevelData.paints): plain floor tiles - no special floor
## tile on them - can be painted in the level editor. Purely a look: a
## painted tile plays exactly like any plain floor.
##
## A paint is a Dictionary, every key optional:
##   "color":         the floor's own color ("rrggbb"; none: the usual floor)
##   "pattern":       a pattern over it (PATTERNS; none: plain)
##   "pattern_color": the pattern's color
##   "icon":          an icon on top (ICONS: "pickup:KICK", "shape:star",
##                    "digit:3", ...; none: no icon)
##   "icon_color":    the icon's color
## Drawn by draw() - in the game (ArenaFloor) and the editor (LevelCanvas)
## alike - scaled to the tile: patterns line up across neighboring tiles.

const DEFAULT_PATTERN_COLOR := "141414"
const DEFAULT_ICON_COLOR := "ffffff"
const OUTLINE := Color(0.08, 0.09, 0.15)

## Pattern id -> its name in the editor.
const PATTERNS := {
	"stripes": "Hazard stripes",
	"lines": "Diagonal lines",
	"checker": "Checkers",
	"dots": "Dots",
	"grid": "Grid",
	"bricks": "Bricks",
	"chevrons": "Chevrons",
	"diamonds": "Diamonds",
	"waves": "Waves",
	"rings": "Rings",
	"plus": "Crosses",
	"frame": "Frame",
	"half": "Half and half",
}

## Shape icons (drawn here) -> their names in the editor.
const SHAPES := {
	"star": "Star",
	"heart": "Heart",
	"skull": "Skull",
	"warning": "Warning sign",
	"exclamation": "Exclamation mark",
	"bolt": "Lightning bolt",
	"circle": "Circle",
	"ring": "Ring",
	"diamond": "Diamond",
	"cross": "Cross",
	"plus": "Plus",
	"arrow_up": "Arrow up",
	"arrow_right": "Arrow right",
	"arrow_down": "Arrow down",
	"arrow_left": "Arrow left",
	"bomb": "Bomb",
}
const BOMB_TEXTURE := preload("res://game/bomb/bomb.svg")
const KEYS := ["color", "pattern", "pattern_color", "icon", "icon_color"]


## Every icon: [[id, name], ...] - the shapes, the digits 1-9, then every
## pickup's own (Powerup.INFO).
static func icons() -> Array:
	var result := []
	for id: String in SHAPES:
		result.append(["shape:" + id, SHAPES[id]])
	for digit in range(1, 10):
		result.append(["digit:%d" % digit, "Number %d" % digit])
	for type: int in Powerup.INFO:
		result.append(["pickup:" + Powerup.Type.keys()[type], Powerup.INFO[type]["name"]])
	return result


## True for an icon id draw() knows.
static func is_icon(id: String) -> bool:
	if id.begins_with("shape:"):
		return SHAPES.has(id.trim_prefix("shape:"))
	if id.begins_with("digit:"):
		return id.trim_prefix("digit:").is_valid_int() and int(id.trim_prefix("digit:")) in range(1, 10)
	if id.begins_with("pickup:"):
		return Powerup.Type.keys().has(id.trim_prefix("pickup:"))
	return false


## `paint` with only what draw() understands (bad colors, patterns and icons
## dropped) - empty if nothing's left to show.
static func normalized(paint: Dictionary) -> Dictionary:
	var result := {}
	for key: String in ["color", "pattern_color", "icon_color"]:
		var value: Variant = paint.get(key, "")
		if value is String and value != "" and Color.html_is_valid(value):
			result[key] = Color(value).to_html(false)
	var pattern: Variant = paint.get("pattern", "")
	if pattern is String and PATTERNS.has(pattern):
		result["pattern"] = pattern
	var icon: Variant = paint.get("icon", "")
	if icon is String and is_icon(icon):
		result["icon"] = icon
	if not (result.has("color") or result.has("pattern") or result.has("icon")):
		return {}
	return result


## `paint` turned `turns` quarter turns clockwise: an arrow icon points the
## new way (the rest looks the same).
static func rotated(paint: Dictionary, turns: int) -> Dictionary:
	var arrows := ["shape:arrow_up", "shape:arrow_right", "shape:arrow_down", "shape:arrow_left"]
	var at := arrows.find(paint.get("icon", ""))
	if at < 0:
		return paint
	var result := paint.duplicate()
	result["icon"] = arrows[posmod(at + turns, 4)]
	return result


## Draws `paint` over the floor tile in `rect` (on `canvas` - in its _draw).
static func draw(canvas: CanvasItem, rect: Rect2, paint: Dictionary, alpha := 1.0) -> void:
	if paint.is_empty():
		return
	if paint.has("color"):
		_draw_floor(canvas, rect, Color(paint["color"]), alpha)
	if paint.has("pattern"):
		var color := Color(paint.get("pattern_color", DEFAULT_PATTERN_COLOR))
		_draw_pattern(canvas, rect, paint["pattern"], Color(color, color.a * alpha))
	if paint.has("icon"):
		var color := Color(paint.get("icon_color", DEFAULT_ICON_COLOR))
		_draw_icon(canvas, rect.grow(-rect.size.x * 0.16), paint["icon"], color, alpha)


## A floor tile in `color`: like floor.svg - an edge, a face, a little bevel.
static func _draw_floor(canvas: CanvasItem, rect: Rect2, color: Color, alpha: float) -> void:
	var unit := rect.size.x / 64.0
	canvas.draw_rect(rect, Color(color.darkened(0.15), alpha))
	canvas.draw_rect(rect.grow(-unit), Color(color, alpha))
	var top_left := rect.position + Vector2(2, 2) * unit
	var bottom_right := rect.end - Vector2(2, 2) * unit
	canvas.draw_polyline(PackedVector2Array([Vector2(top_left.x, bottom_right.y), top_left,
		Vector2(bottom_right.x, top_left.y)]), Color(1, 1, 1, 0.08 * alpha), 2.0 * unit)
	canvas.draw_polyline(PackedVector2Array([Vector2(bottom_right.x, top_left.y), bottom_right,
		Vector2(top_left.x, bottom_right.y)]), Color(0, 0, 0, 0.18 * alpha), 2.0 * unit)


## Polygons (in a 0-1 square) cut to the tile and drawn in it.
static func _fill_clipped(canvas: CanvasItem, rect: Rect2, unit_polygons: Array, color: Color) -> void:
	var square := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])
	for unit_polygon: PackedVector2Array in unit_polygons:
		var polygon := PackedVector2Array()
		for point in unit_polygon:
			polygon.append(rect.position + point * rect.size.x)
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(polygon, square):
			canvas.draw_colored_polygon(piece, color)


## Bands across the tile at 45 degrees (x + y = from .. from + width, in
## tiles), every `period`.
static func _bands(period: float, width: float) -> Array:
	var bands := []
	var start := -2.0
	while start < 2.0:
		bands.append(PackedVector2Array([Vector2(start, 0), Vector2(start + width, 0),
			Vector2(start + width - 1.0, 1.0), Vector2(start - 1.0, 1.0)]))
		start += period
	return bands


static func _draw_pattern(canvas: CanvasItem, rect: Rect2, pattern: String, color: Color) -> void:
	var s := rect.size.x
	var p := rect.position
	match pattern:
		"stripes":
			_fill_clipped(canvas, rect, _bands(0.5, 0.25), color)
		"lines":
			_fill_clipped(canvas, rect, _bands(0.25, 0.06), color)
		"checker":
			for x in 4:
				for y in 4:
					if (x + y) % 2 == 0:
						canvas.draw_rect(Rect2(p + Vector2(x, y) * s / 4.0, Vector2.ONE * s / 4.0), color)
		"dots":
			for at: Vector2 in [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]:
				canvas.draw_circle(p + at * s, s * 0.09, color)
		"grid":
			for i in [0.25, 0.75]:
				canvas.draw_line(p + Vector2(i * s, 0), p + Vector2(i * s, s), color, maxf(s * 0.04, 1.0))
				canvas.draw_line(p + Vector2(0, i * s), p + Vector2(s, i * s), color, maxf(s * 0.04, 1.0))
		"bricks":
			var width := maxf(s * 0.04, 1.0)
			for row in 4:
				var y := p.y + row * s / 4.0
				canvas.draw_line(Vector2(p.x, y), Vector2(p.x + s, y), color, width)
				var joint := 0.25 if row % 2 == 0 else 0.75
				canvas.draw_line(Vector2(p.x + joint * s, y), Vector2(p.x + joint * s, y + s / 4.0), color, width)
		"chevrons":
			for y in [0.15, 0.48, 0.81]:
				canvas.draw_polyline(PackedVector2Array([p + Vector2(0.0, y + 0.12) * s, p + Vector2(0.5, y) * s,
					p + Vector2(1.0, y + 0.12) * s]), color, maxf(s * 0.08, 1.0))
		"diamonds":
			var diamonds := []
			for at: Vector2 in [Vector2(0.5, 0.5), Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
				diamonds.append(PackedVector2Array([at + Vector2(0, -0.25), at + Vector2(0.25, 0),
					at + Vector2(0, 0.25), at + Vector2(-0.25, 0)]))
			_fill_clipped(canvas, rect, diamonds, color)
		"waves":
			for y in [0.25, 0.75]:
				var points := PackedVector2Array()
				for i in 17:
					var t := i / 16.0
					points.append(p + Vector2(t, y + sin(t * TAU) * 0.08) * s)
				canvas.draw_polyline(points, color, maxf(s * 0.06, 1.0), true)
		"rings":
			for radius in [0.14, 0.28, 0.42]:
				canvas.draw_arc(p + Vector2.ONE * s * 0.5, radius * s, 0.0, TAU, 32, color, maxf(s * 0.04, 1.0), true)
		"plus":
			for at: Vector2 in [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]:
				var c := p + at * s
				canvas.draw_line(c - Vector2(s * 0.09, 0), c + Vector2(s * 0.09, 0), color, maxf(s * 0.05, 1.0))
				canvas.draw_line(c - Vector2(0, s * 0.09), c + Vector2(0, s * 0.09), color, maxf(s * 0.05, 1.0))
		"frame":
			canvas.draw_rect(rect.grow(-s * 0.06), color, false, maxf(s * 0.08, 1.0))
		"half":
			canvas.draw_colored_polygon(PackedVector2Array([p, p + Vector2(0, s), p + Vector2(s, s)]), color)


## Pickup picture -> its neutral copy (see _neutral).
static var _neutrals: Dictionary = {}


## A pickup's picture with its own color taken out: each is a dark outline
## and one light color (white, a blessing's gold, a curse's red, an item's
## blue) - the light color made white, the outline kept dark, so tinting
## it gives exactly the color picked.
static func _neutral(texture: Texture2D) -> Texture2D:
	if not _neutrals.has(texture):
		var image := texture.get_image()
		if image == null:
			return texture
		image = image.duplicate()
		image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y)
				var value := pixel.v  # the outline ~0.15, any light color 1
				image.set_pixel(x, y, Color(value, value, value, pixel.a))
		_neutrals[texture] = ImageTexture.create_from_image(image)
	return _neutrals[texture]


## Texture -> the part of it with something drawn (see _draw_cropped).
static var _used_rects: Dictionary = {}


## `texture` filling `rect` - its empty margin cut off (a pickup's picture
## is drawn small, to sit in its badge), kept square and centered.
static func _draw_cropped(canvas: CanvasItem, texture: Texture2D, rect: Rect2, tint: Color) -> void:
	if not _used_rects.has(texture):
		var used := Rect2(Vector2.ZERO, texture.get_size())
		var image := texture.get_image()
		if image:
			var found := Rect2(image.get_used_rect())
			if found.has_area():
				var side := maxf(found.size.x, found.size.y)
				used = Rect2(found.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side) \
					.grow(side * 0.04)
		_used_rects[texture] = used
	canvas.draw_texture_rect_region(texture, rect, _used_rects[texture], tint)


## The icon in `rect`: a pickup's own picture (its white tinted `color`), a
## shape or a number (in `color`, outlined dark so it reads on any floor).
static func _draw_icon(canvas: CanvasItem, rect: Rect2, icon: String, color: Color, alpha: float) -> void:
	var tint := Color(color, color.a * alpha)
	if icon.begins_with("pickup:"):
		var type: int = Powerup.Type.keys().find(icon.trim_prefix("pickup:"))
		if Powerup.INFO.has(type):
			_draw_cropped(canvas, _neutral(Powerup.INFO[type]["icon"]), rect, tint)
		return
	if icon.begins_with("digit:"):
		var font := ThemeDB.fallback_font
		var size := maxi(roundi(rect.size.y * 0.95), 6)
		var text := icon.trim_prefix("digit:")
		var at := rect.position + Vector2(0, rect.size.y * 0.5 + size * 0.36)
		canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size,
			maxi(size / 7, 2), Color(OUTLINE, alpha))
		canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, tint)
		return
	var shape := icon.trim_prefix("shape:")
	if shape == "bomb":
		_draw_cropped(canvas, BOMB_TEXTURE, rect, tint)
		return
	var c := rect.get_center()
	var r := rect.size.x * 0.5
	var outline := Color(OUTLINE, alpha)
	var edge := maxf(r * 0.12, 1.0)
	match shape:
		"circle":
			canvas.draw_circle(c, r * 0.8 + edge, outline)
			canvas.draw_circle(c, r * 0.8, tint)
		"ring":
			canvas.draw_arc(c, r * 0.7, 0.0, TAU, 40, outline, r * 0.3 + edge * 2.0, true)
			canvas.draw_arc(c, r * 0.7, 0.0, TAU, 40, tint, r * 0.3, true)
		"skull":
			canvas.draw_circle(c + Vector2(0, -r * 0.12), r * 0.72 + edge, outline)
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.42, r * 0.25) - Vector2.ONE * edge,
				Vector2(r * 0.84, r * 0.6) + Vector2.ONE * edge * 2.0), outline)
			canvas.draw_circle(c + Vector2(0, -r * 0.12), r * 0.72, tint)
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.42, r * 0.25), Vector2(r * 0.84, r * 0.6)), tint)
			for side in [-1.0, 1.0]:
				canvas.draw_circle(c + Vector2(side * r * 0.3, -r * 0.12), r * 0.2, outline)
			for x in [-0.22, 0.0, 0.22]:
				canvas.draw_line(c + Vector2(x * r, r * 0.55), c + Vector2(x * r, r * 0.85), outline, edge)
		"exclamation":
			_outlined(canvas, _scaled(c, r, [Vector2(-0.18, -0.9), Vector2(0.18, -0.9), Vector2(0.11, 0.35),
				Vector2(-0.11, 0.35)]), tint, outline, edge)
			canvas.draw_circle(c + Vector2(0, r * 0.7), r * 0.16 + edge, outline)
			canvas.draw_circle(c + Vector2(0, r * 0.7), r * 0.16, tint)
		"warning":
			_outlined(canvas, _scaled(c, r, [Vector2(0, -0.9), Vector2(0.95, 0.8), Vector2(-0.95, 0.8)]), tint, outline, edge)
			canvas.draw_colored_polygon(_scaled(c, r, [Vector2(-0.09, -0.4), Vector2(0.09, -0.4), Vector2(0.05, 0.3),
				Vector2(-0.05, 0.3)]), outline)
			canvas.draw_circle(c + Vector2(0, r * 0.55), r * 0.1, outline)
		_:
			var points := _shape_points(shape)
			if not points.is_empty():
				_outlined(canvas, _scaled(c, r, points), tint, outline, edge)


## Points of the simple shapes, in a -1..1 square.
static func _shape_points(shape: String) -> Array:
	match shape:
		"star":
			var points := []
			for i in 10:
				var angle := -PI / 2.0 + i * PI / 5.0
				points.append(Vector2(cos(angle), sin(angle)) * (0.95 if i % 2 == 0 else 0.4))
			return points
		"heart":
			var points := []
			for i in 32:
				var t := i / 32.0 * TAU
				points.append(Vector2(16 * pow(sin(t), 3),
					-(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))) / 17.0)
			return points
		"bolt":
			return [Vector2(0.15, -0.95), Vector2(-0.55, 0.12), Vector2(-0.05, 0.12), Vector2(-0.2, 0.95),
				Vector2(0.55, -0.15), Vector2(0.05, -0.15)]
		"diamond":
			return [Vector2(0, -0.9), Vector2(0.65, 0), Vector2(0, 0.9), Vector2(-0.65, 0)]
		"plus":
			return [Vector2(-0.25, -0.85), Vector2(0.25, -0.85), Vector2(0.25, -0.25), Vector2(0.85, -0.25),
				Vector2(0.85, 0.25), Vector2(0.25, 0.25), Vector2(0.25, 0.85), Vector2(-0.25, 0.85),
				Vector2(-0.25, 0.25), Vector2(-0.85, 0.25), Vector2(-0.85, -0.25), Vector2(-0.25, -0.25)]
		"cross":
			return _shape_points("plus").map(func(point: Vector2) -> Vector2: return point.rotated(PI / 4.0))
		"arrow_up", "arrow_right", "arrow_down", "arrow_left":
			var turns: int = ["arrow_up", "arrow_right", "arrow_down", "arrow_left"].find(shape)
			var arrow := [Vector2(0, -0.9), Vector2(0.75, -0.1), Vector2(0.28, -0.1), Vector2(0.28, 0.85),
				Vector2(-0.28, 0.85), Vector2(-0.28, -0.1), Vector2(-0.75, -0.1)]
			return arrow.map(func(point: Vector2) -> Vector2: return point.rotated(turns * PI / 2.0))
	return []


static func _scaled(center: Vector2, radius: float, points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point: Vector2 in points:
		result.append(center + point * radius)
	return result


## A filled polygon with a dark outline round it.
static func _outlined(canvas: CanvasItem, polygon: PackedVector2Array, fill: Color, outline: Color,
		width: float) -> void:
	for grown: PackedVector2Array in Geometry2D.offset_polygon(polygon, width, Geometry2D.JOIN_ROUND):
		canvas.draw_colored_polygon(grown, outline)
	canvas.draw_colored_polygon(polygon, fill)
