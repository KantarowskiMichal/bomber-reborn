class_name Ice
extends Node2D
## Slippery ice tile. Purely visual - the Player handles sliding.
##
## Neighboring ice tiles join into one sheet (see TileConnections): the
## border and the rounded corners only appear on its outside edges, and its
## shading runs smoothly across tiles (it's worked out from the position in
## the arena, not per tile).

const EDGE_COLOR := Color("5f9dc4")
const LIGHT := Color("c8f0ff")
const DARK := Color("7cc3e8")
## How far apart (in pixels) the shading's light bands are.
const SHADE_SCALE := 140.0
const RIM_COLOR := Color(1, 1, 1, 0.5)
const CRACK_COLOR := Color(0.353, 0.651, 0.816, 0.7)
const INSET := 1.0
const RADIUS := 3.0

## Which neighbors are ice too (TileConnections bits).
var neighbors := 0


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	draw_rect(Rect2(0, 0, size, size), EDGE_COLOR)
	var outline := TileConnections.outline(neighbors, INSET, RADIUS)
	var colors := PackedColorArray()
	for point in outline:
		colors.append(_shade(position + point))
	draw_polygon(outline, colors)

	# Glints and a crack, varied per tile so a big sheet doesn't repeat.
	var variant := absi(hash(Grid.world_to_grid(position + Vector2.ONE))) % 4
	var flip := variant % 2 == 1
	var streaks := [[Vector2(10, 26), Vector2(26, 10), 4.0, 0.65], [Vector2(10, 36), Vector2(36, 10), 2.0, 0.45],
		[Vector2(40, 54), Vector2(54, 40), 3.0, 0.5]]
	for streak: Array in streaks:
		var a: Vector2 = streak[0]
		var b: Vector2 = streak[1]
		if flip:
			a = Vector2(size - a.x, size - a.y)
			b = Vector2(size - b.x, size - b.y)
		draw_line(a, b, Color(1, 1, 1, streak[3]), streak[2], true)
	if variant == 0:
		draw_polyline(PackedVector2Array([Vector2(44, 14), Vector2(38, 24), Vector2(46, 30)]), CRACK_COLOR, 1.2, true)
		draw_line(Vector2(38, 24), Vector2(30, 26), CRACK_COLOR, 1.2, true)

	TileConnections.draw_rim(self, neighbors, INSET, RADIUS, RIM_COLOR, 1.5)


## Ice color at a point in the arena: soft diagonal bands of light and shade.
static func _shade(arena_point: Vector2) -> Color:
	var wave := 0.5 + 0.5 * sin((arena_point.x + arena_point.y) / SHADE_SCALE * PI)
	return DARK.lerp(LIGHT, wave)
