class_name Sticky
extends Node2D
## Sticky goo: players wade through it slowly (GameSettings.sticky_slowdown,
## see Player.get_speed). Neighbouring goo joins into one puddle (see
## TileConnections), and bubbles swell and pop on it.
##
## Drawn on the GPU (sticky.gdshader): a tile draws one rectangle, once, and
## the shader every goo tile shares draws and animates it.

const StickyShader := preload("res://game/tiles/sticky.gdshader")

## Which neighbours are goo too (TileConnections bits).
var neighbors := 0


func _init() -> void:
	z_index = -1
	material = TileShader.shared_material(StickyShader)


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


## One rectangle over the tile; its UV tells the shader the joined sides.
func _draw() -> void:
	TileShader.draw_rect(self, Vector2(neighbors & 15, 0))
