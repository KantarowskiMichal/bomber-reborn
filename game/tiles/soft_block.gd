class_name SoftBlock
extends StaticBody2D
## A destructible block. When an explosion hits it, it emits `destroyed` and
## disappears; the Arena then clears the cell and may drop a power-up.

signal destroyed(grid_pos: Vector2i)

var grid_pos := Vector2i.ZERO


func _ready() -> void:
	# The block's origin is its top-left corner, so sample the tile's center.
	grid_pos = Grid.world_to_grid(position + Vector2.ONE * Grid.TILE_SIZE * 0.5)


func destroy() -> void:
	destroyed.emit(grid_pos)
	queue_free()
