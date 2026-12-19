class_name ConveyorArrows
extends Node2D
## Draws the moving arrows of every conveyor in the arena, in one layer above
## all the belts (and below stains, bombs and players). Drawing them here
## rather than in each Conveyor lets an arrow crossing from one belt into the
## next stay whole instead of being covered by the next belt.

var conveyors: Array[Conveyor] = []


func _ready() -> void:
	GameClock.shown_only(self)
	z_index = -1


func _process(_delta: float) -> void:
	if not conveyors.is_empty():
		queue_redraw()


func _draw() -> void:
	var time := Time.get_ticks_msec() / 1000.0
	for conveyor in conveyors:
		if is_instance_valid(conveyor):
			conveyor.draw_arrows(self, time)
