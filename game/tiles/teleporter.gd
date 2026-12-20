class_name Teleporter
extends Node2D
## Teleporter pad: step onto it (or a bomb lands, slides or is carried onto
## it) and you come out on another pad with the same id - a random one if
## there are more than two (see Arena.passage_exit). A glowing ring with a
## swirl turning inside, in the pad's own color (set in the level editor).
##
## Drawn on the GPU (teleporter.gdshader): a pad draws one rectangle, once,
## and the shader every pad shares draws and animates it.

const TeleporterShader := preload("res://game/tiles/teleporter.gdshader")

## Pads with the same id lead to each other.
var pad_id := 1
var color := LevelData.TELEPORTER_COLORS[0]

## Working (false: switched off - wired to a button, see Wiring.is_switched_off):
## dimmed and still.
var powered := true:
	set(value):
		powered = value
		modulate = Color.WHITE if powered else Color(0.5, 0.5, 0.56)
		_clock.set_running(powered)
		set_instance_shader_parameter("clock", _clock.uniform())

var _clock := TileClock.new()


func _init() -> void:
	z_index = -1
	material = TileShader.shared_material(_shader())
	TileClock.drive(material)
	set_instance_shader_parameter("pad_color", TileShader.color_uniform(color))


func setup(id: int, pad_color: Color) -> void:
	pad_id = id
	color = pad_color
	set_instance_shader_parameter("pad_color", TileShader.color_uniform(color))


func _draw() -> void:
	TileShader.draw_rect(self)


## What draws it (PortalPad draws a portal instead).
func _shader() -> Shader:
	return TeleporterShader
