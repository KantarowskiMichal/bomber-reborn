class_name Hole
extends Node2D
## Bottomless pit tile. Purely visual - the Arena decides what falls in.
##
## Neighboring holes join into one pit (see TileConnections): the rim, the
## shadow of the far wall and the lip highlight only appear on the pit's
## outside edges.

const FLOOR_COLOR := Color("262d45")
const PIT_COLOR := Color("06070d")
## The pit's edge glow, fading inwards.
const EDGE_COLOR := Color("151a2b")
const EDGE_WIDTH := 12.0
const RIM_COLOR := Color("3b4566")
const LIP_COLOR := Color(0.302, 0.353, 0.522, 0.6)
## Shadow of the far (top) wall, fading downwards.
const DEPTH_HEIGHT := 20.0
const INSET := 3.0
const RADIUS := 8.0

## Which neighbors are holes too (TileConnections bits).
var neighbors := 0


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	draw_rect(Rect2(0, 0, size, size), FLOOR_COLOR)
	var outline := TileConnections.outline(neighbors, INSET, RADIUS)
	draw_colored_polygon(outline, PIT_COLOR)

	var rect := TileConnections.surface_rect(neighbors, INSET)
	var clear := Color(EDGE_COLOR, 0.0)
	# Edge glow on the open sides, and the far wall's shadow at the top.
	if not TileConnections.has(neighbors, TileConnections.W):
		_band(rect.position, Vector2(EDGE_WIDTH, 0), rect.size.y, Vector2.DOWN, EDGE_COLOR, clear)
	if not TileConnections.has(neighbors, TileConnections.E):
		_band(Vector2(rect.end.x, rect.position.y), Vector2(-EDGE_WIDTH, 0), rect.size.y, Vector2.DOWN, EDGE_COLOR, clear)
	if not TileConnections.has(neighbors, TileConnections.S):
		_band(Vector2(rect.position.x, rect.end.y), Vector2(0, -EDGE_WIDTH), rect.size.x, Vector2.RIGHT, EDGE_COLOR, clear)
	if not TileConnections.has(neighbors, TileConnections.N):
		_band(rect.position, Vector2(0, DEPTH_HEIGHT), rect.size.x, Vector2.RIGHT, Color(0, 0, 0, 0.85), Color(0, 0, 0, 0))

	# Inside corners: a little bit of floor where the diagonal tile isn't a hole.
	for corner in TileConnections.inside_corners(neighbors):
		var nub := Rect2(corner - Vector2(INSET, INSET), Vector2(INSET, INSET) * 2).intersection(Rect2(0, 0, size, size))
		draw_rect(nub, FLOOR_COLOR)

	TileConnections.draw_rim(self, neighbors, INSET, RADIUS, RIM_COLOR, 2.0)
	if not TileConnections.has(neighbors, TileConnections.S):
		var left := rect.position.x + (RADIUS if not TileConnections.has(neighbors, TileConnections.W) else 0.0)
		var right := rect.end.x - (RADIUS if not TileConnections.has(neighbors, TileConnections.E) else 0.0)
		draw_line(Vector2(left, rect.end.y - 2.0), Vector2(right, rect.end.y - 2.0), LIP_COLOR, 2.0)


## A gradient strip starting at `start`, `depth` deep (from opaque to clear)
## and `length` long in direction `along`.
func _band(start: Vector2, depth: Vector2, length: float, along: Vector2, from: Color, to: Color) -> void:
	var end := start + along * length
	draw_polygon(PackedVector2Array([start, end, end + depth, start + depth]),
		PackedColorArray([from, from, to, to]))
