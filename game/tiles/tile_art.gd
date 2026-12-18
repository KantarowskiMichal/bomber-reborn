class_name TileArt
## Drawing in the walls' style (see hard_block.svg) for tiles drawn in code
## (gates, buttons): steel with a lighter top face and a darker front face
## below it, a dark outline round both, rivets - and hazard stripes and
## channel lamps.

const OUTLINE := Color("141826")
const TOP := Color("6878a6")
const TOP_DARK := Color("525e86")
const FRONT := Color("2a3150")
const EDGE := Color("8d9ac6")
const RIVET := Color("a3afd8")
const STEEL := Color("b8c2e0")
const STEEL_DARK := Color("6d7594")
const DOOR := Color("5d6582")
const GROOVE := Color("3a4468")
const PIT := Color("0b0d12")
const HAZARD := Color("e0a030")
const HAZARD_DARK := Color("1b1d27")
const STONE := Color("8a8174")
const STONE_DARK := Color("5e574e")
const RUNE_DARK := Color("4a443c")


## A rounded box: `color`, with an optional border.
static func rbox(ci: CanvasItem, rect: Rect2, color: Color, radius := 4.0, border := Color.TRANSPARENT,
		border_width := 0.0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))
	box.anti_aliasing = true
	if border_width > 0.0:
		box.border_color = border
		box.set_border_width_all(int(border_width))
	ci.draw_style_box(box, rect)


## A block seen from a little in front: its front face `depth` below its
## top face, an outline round both.
static func block(ci: CanvasItem, rect: Rect2, depth: float, top := TOP, front := FRONT, radius := 4.0) -> void:
	rbox(ci, Rect2(rect.position - Vector2(1, 1), rect.size + Vector2(2, depth + 2)), OUTLINE, radius + 1)
	rbox(ci, Rect2(rect.position + Vector2(0, depth), rect.size), front, radius)
	rbox(ci, rect, top, radius, EDGE.lerp(top, 0.4), 1.0)


static func rivet(ci: CanvasItem, at: Vector2, r := 1.8) -> void:
	ci.draw_circle(at + Vector2(0, 0.6), r, OUTLINE)
	ci.draw_circle(at, r, RIVET)


## A steel post (a gate's sides): a narrow block with two rivets.
static func post(ci: CanvasItem, x: float, width := 10.0) -> void:
	block(ci, Rect2(x, 2, width, 48), 8)
	rivet(ci, Vector2(x + width * 0.5, 7))
	rivet(ci, Vector2(x + width * 0.5, 44))


## A lamp in a channel's color: lit (with a glow) or dark.
static func lamp(ci: CanvasItem, at: Vector2, color: Color, lit: bool, r := 3.0) -> void:
	ci.draw_circle(at, r + 1.2, OUTLINE)
	ci.draw_circle(at, r, color if lit else color.darkened(0.65))
	if lit:
		ci.draw_circle(at, r + 3.5, Color(color, 0.25))
		ci.draw_circle(at - Vector2(r, r) * 0.35, r * 0.35, Color(1, 1, 1, 0.7))


## Diagonal hazard stripes filling `rect`.
static func stripes(ci: CanvasItem, rect: Rect2, width := 5.0, a := HAZARD, b := HAZARD_DARK) -> void:
	ci.draw_rect(rect, b)
	var bounds := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])
	var x := rect.position.x - rect.size.y
	while x < rect.end.x:
		var band := PackedVector2Array([Vector2(x, rect.end.y), Vector2(x + width, rect.end.y),
			Vector2(x + width + rect.size.y, rect.position.y), Vector2(x + rect.size.y, rect.position.y)])
		for piece in Geometry2D.intersect_polygons(band, bounds):
			ci.draw_colored_polygon(piece, a)
		x += width * 2.0
