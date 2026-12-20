class_name ConveyorArrows
extends Node2D
## The layer the moving arrows (and rollers) of every conveyor in the arena
## go in, above all the belts (and below stains, bombs and players). Drawing
## them here rather than in each Conveyor lets an arrow crossing from one
## belt into the next stay whole instead of being covered by the next belt.
## Each belt's arrows are a node of their own (Conveyor.arrows), drawn by
## its shader.


func _ready() -> void:
	z_index = -1


## Takes in `conveyor`'s arrows, at its place (this layer sits where the
## belts' parent does).
func add_belt(conveyor: Conveyor) -> void:
	conveyor.arrows.position = conveyor.position
	add_child(conveyor.arrows)
