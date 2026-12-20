class_name ArenaFloor
extends Node2D
## Draws the ground under the arena: a checkerboard of floor tiles inside a
## dark frame with a faint orange rim - and the level's painted floor
## (LevelData.paints, see FloorPaint). Purely visual.
##
## The bottom of everything (z_index in arena.tscn): just under the holes
## (Hole.Z_INDEX), which cover the floor where they are.
##
## Uses _draw(), which Godot calls once and caches until queue_redraw().

const FLOOR_TEXTURE := preload("res://game/arena/floor.svg")
## Every other tile is tinted with this to make a subtle checkerboard.
const ALT_TILE_TINT := Color(0.88, 0.9, 0.96)
const FRAME_WIDTH := 10.0
const FRAME_COLOR := Color(0.035, 0.04, 0.07)
const RIM_COLOR := Color(1.0, 0.55, 0.2, 0.35)

var _size_in_tiles := Vector2i.ZERO
## cell -> its paint.
var _paints: Dictionary = {}


func setup(width: int, height: int, paints: Dictionary = {}) -> void:
	_size_in_tiles = Vector2i(width, height)
	_paints = paints.duplicate()
	queue_redraw()


func _draw() -> void:
	if _size_in_tiles == Vector2i.ZERO:
		return
	var pixel_size := Grid.grid_size_to_world(_size_in_tiles.x, _size_in_tiles.y)
	var frame := Rect2(-Vector2.ONE * FRAME_WIDTH, pixel_size + Vector2.ONE * FRAME_WIDTH * 2)
	draw_rect(frame.grow(6), Color(0, 0, 0, 0.25))
	draw_rect(frame, FRAME_COLOR)
	draw_rect(frame, RIM_COLOR, false, 2.0)

	var tile := Vector2.ONE * Grid.TILE_SIZE
	for x in range(_size_in_tiles.x):
		for y in range(_size_in_tiles.y):
			var tint := Color.WHITE if (x + y) % 2 == 0 else ALT_TILE_TINT
			draw_texture_rect(FLOOR_TEXTURE, Rect2(Vector2(x, y) * tile, tile), false, tint)
			FloorPaint.draw(self, Rect2(Vector2(x, y) * tile, tile), _paints.get(Vector2i(x, y), {}))
