class_name PortalPad
extends Teleporter
## A portal (the item - see Gadgets): a teleporter pad a player put down,
## in their color - a swirling hole in the floor rather than a plate.
## Drawn on the GPU (portal_pad.gdshader), as a pad is.

const PortalShader := preload("res://game/items/portal_pad.gdshader")


func _shader() -> Shader:
	return PortalShader
