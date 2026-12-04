class_name Conveyor
extends Node2D
## Conveyor belt tile. Purely visual - the Arena moves bombs along conveyors.
## The belt art is drawn running up and the whole Belt node is rotated to
## match `direction`. The chevrons scroll via conveyor_scroll.gdshader, at
## BELT_SPEED - the speed things lying on the belt (stains) ride along at.

## How fast the belt's surface moves, in pixels per second.
const BELT_SPEED := 16.0

const _ROTATIONS := {
	Vector2i.UP: 0.0,
	Vector2i.RIGHT: PI / 2,
	Vector2i.DOWN: PI,
	Vector2i.LEFT: -PI / 2,
}

var direction := Vector2i.DOWN

@onready var _belt: Node2D = $Belt
@onready var _arrows: Sprite2D = $Belt/Arrows


func _ready() -> void:
	# The shader scrolls in texture heights per second.
	var drawn_height := _arrows.texture.get_height() * _arrows.scale.y
	(_arrows.material as ShaderMaterial).set_shader_parameter("speed", BELT_SPEED / drawn_height)


func set_direction(dir: Vector2i) -> void:
	direction = dir
	_belt.rotation = _ROTATIONS.get(dir, 0.0)
