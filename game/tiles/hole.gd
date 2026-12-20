class_name Hole
extends Node2D
## Bottomless pit tile. Purely visual - the Arena decides what falls in.
##
## Neighboring holes join into one pit (see TileConnections): the rim, the
## shadow of the far wall and the lip highlight only appear on the pit's
## outside edges.
##
## How it looks is the player's pick (GameSettings.void_look): a starfield,
## a glowing edge, receding walls or a plain dark pit - see hole.gdshader.
## Drawn on the GPU: a tile draws one rectangle, once, and the shader every
## hole shares draws the pit in it and animates it.
##
## The void is under everything but the arena's floor (Z_INDEX): falls into
## it, a bridge's deck, stains and floor tiles beside it all draw on top -
## a hole made mid-match too, though it's added after them.

## Just over the arena's floor (ArenaFloor), under all else.
const Z_INDEX := -2
const HoleShader := preload("res://game/tiles/hole.gdshader")

## Which neighbors are holes too (TileConnections bits).
var neighbors := 0

## The material every hole shares.
static var _material: ShaderMaterial


func _init() -> void:
	z_index = Z_INDEX
	material = shared_material()


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


## The material every hole shares, in the look picked - which it follows
## when it's changed (holes already there too).
static func shared_material() -> ShaderMaterial:
	if _material:
		return _material
	_material = ShaderMaterial.new()
	_material.shader = HoleShader
	_material.set_shader_parameter("look", GameSettings.void_look)
	GameSettings.void_look_changed.connect(func() -> void:
		_material.set_shader_parameter("look", GameSettings.void_look))
	return _material


## One rectangle over the tile; its UV tells the shader the neighbors.
func _draw() -> void:
	TileShader.draw_rect(self, Vector2(neighbors & 255, 0))
