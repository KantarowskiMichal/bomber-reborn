class_name Conveyor
extends Node2D
## Conveyor belt tile. Purely visual - the Arena moves bombs along conveyors.
## The belt art is drawn running up and the whole Belt node is rotated to
## match `direction`. The chevrons scroll via conveyor_scroll.gdshader.

const _ROTATIONS := {
	Vector2i.UP: 0.0,
	Vector2i.RIGHT: PI / 2,
	Vector2i.DOWN: PI,
	Vector2i.LEFT: -PI / 2,
}

var direction := Vector2i.DOWN

@onready var _belt: Node2D = $Belt


func set_direction(dir: Vector2i) -> void:
	direction = dir
	_belt.rotation = _ROTATIONS.get(dir, 0.0)
