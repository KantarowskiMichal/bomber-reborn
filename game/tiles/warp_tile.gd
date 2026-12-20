class_name WarpTile
extends Node2D
## Warp field: whatever walks or slides in comes straight out the other side
## - where a line in its direction leaves the field (see Arena.warp_exit).
## Neighbouring warp tiles join into one field (see TileConnections); light
## ripples across it and sparks drift through.
##
## Drawn on the GPU (warp_tile.gdshader): a tile draws one rectangle, once,
## and the shader every warp tile shares draws and animates it.

## The field's light (its flash when you go through takes it too).
const GLOW := Color("6b5cff")
const WarpShader := preload("res://game/tiles/warp_tile.gdshader")

## Which neighbours are warp too (TileConnections bits).
var neighbors := 0


func _init() -> void:
	z_index = -1
	material = TileShader.shared_material(WarpShader)


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


## One rectangle over the tile; its UV tells the shader the joined sides.
func _draw() -> void:
	TileShader.draw_rect(self, Vector2(neighbors & 15, 0))
