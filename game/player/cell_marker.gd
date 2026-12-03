class_name CellMarker
extends Node2D
## Tints the grid cell the player is considered to be standing on
## (Player.grid_pos) in the player's color. Purely visual.
##
## It is a child of the Player but uses top_level, so it ignores the player's
## pixel position and sits exactly on the cell. z_index puts it above the
## floor and floor tiles (ice, conveyors) but below blocks, bombs and players.

const INSET := 3.0
const FILL_ALPHA := 0.22
const BORDER_ALPHA := 0.6
const BORDER_WIDTH := 2.0

var color := Color.WHITE:
	set(value):
		color = value
		queue_redraw()


func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = -1


## Moves the marker onto a cell.
func show_cell(cell: Vector2i) -> void:
	position = Grid.grid_to_world_corner(cell)


func _draw() -> void:
	var rect := Rect2(Vector2.ONE * INSET, Vector2.ONE * (Grid.TILE_SIZE - INSET * 2))
	draw_rect(rect, Color(color, FILL_ALPHA))
	draw_rect(rect, Color(color, BORDER_ALPHA), false, BORDER_WIDTH)
