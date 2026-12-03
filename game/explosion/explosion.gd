class_name Explosion
extends Area2D
## One tile of fire. The Arena spawns one per affected tile when a bomb goes off.
##
## Anything that overlaps it during its short life is hit: soft blocks break,
## power-ups burn, other bombs chain-explode. What it can detect is set by its
## collision mask in explosion.tscn.
## Players are NOT detected here: the Arena kills players whose grid cell is
## burning (see Arena._apply_cells_to_players), so hits don't depend on hitboxes.

const LOG_TAG := "Explosion"
## Seconds the fire stays on screen (and dangerous).
const DURATION := 0.5

var grid_pos := Vector2i.ZERO

@onready var _visual: Node2D = %Visual


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	get_tree().create_timer(DURATION, false).timeout.connect(queue_free)
	_animate()


func setup(pos: Vector2i) -> void:
	grid_pos = pos
	position = Grid.grid_to_world(pos)


## Purely visual: pop in, then shrink and fade out over DURATION.
func _animate() -> void:
	_visual.scale = Vector2.ONE * 0.4
	var tween := create_tween()
	tween.tween_property(_visual, "scale", Vector2.ONE * 1.1, DURATION * 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_visual, "scale", Vector2.ONE * 0.9, DURATION * 0.85)
	tween.parallel().tween_property(_visual, "modulate:a", 0.0, DURATION * 0.6) \
		.set_delay(DURATION * 0.25)


## Physics bodies: soft blocks.
func _on_body_entered(body: Node2D) -> void:
	if body is SoftBlock:
		body.destroy()


## Areas: bombs and power-ups.
func _on_area_entered(area: Area2D) -> void:
	if area is Bomb:
		area.trigger_explosion()
	elif area is Powerup:
		area.destroy()
