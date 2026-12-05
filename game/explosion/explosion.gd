class_name Explosion
extends Area2D
## One tile of fire. The Arena spawns one per affected tile when a bomb goes off.
##
## Anything that overlaps it during its short life is hit: soft blocks break,
## power-ups burn, other bombs chain-explode. What it can detect is set by its
## collision mask in explosion.tscn.
## Players are NOT detected here: the Arena kills players whose grid cell is
## burning (see Arena._apply_cells_to_players), so hits don't depend on hitboxes.

## Emitted when the fire goes out (before any held-back blocks break).
signal finished

const LOG_TAG := "Explosion"

var grid_pos := Vector2i.ZERO
## Seconds the fire stays on screen (and dangerous). Read from the settings
## when the explosion appears.
var duration: float = GameSettings.explosion_duration
## Online, on a client, false: only shown - what it breaks and sets off is
## decided on the host.
var authority := true
## Soft blocks hit by this fire, broken when it goes out
## (GameSettings.blocks_break_when_fire_ends).
var _blocks_to_break: Array[SoftBlock] = []

@onready var _visual: Node2D = %Visual


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	get_tree().create_timer(duration, false).timeout.connect(_finish)
	_animate()


func setup(pos: Vector2i) -> void:
	grid_pos = pos
	position = Grid.grid_to_world(pos)


## Purely visual: pop in, then shrink and fade out over `duration`.
func _animate() -> void:
	_visual.scale = Vector2.ONE * 0.4
	var tween := create_tween()
	tween.tween_property(_visual, "scale", Vector2.ONE * 1.1, duration * 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_visual, "scale", Vector2.ONE * 0.9, duration * 0.85)
	tween.parallel().tween_property(_visual, "modulate:a", 0.0, duration * 0.6) \
		.set_delay(duration * 0.25)


## The fire goes out: break any blocks it was holding back, then disappear.
func _finish() -> void:
	finished.emit()
	# Untyped loop variable: a block may already have been freed by another
	# fire, and a freed object can't go into a typed variable.
	for item: Variant in _blocks_to_break:
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			(item as SoftBlock).destroy()
	queue_free()


## Physics bodies: soft blocks.
## These handlers run while the physics engine is processing overlaps, when
## new collision areas (explosions, power-ups) can't be added - so anything
## that may spawn them is deferred to the end of the frame.
func _on_body_entered(body: Node2D) -> void:
	if not authority:
		return
	if body is SoftBlock:
		if GameSettings.blocks_break_when_fire_ends:
			_blocks_to_break.append(body)
		else:
			body.destroy.call_deferred()


## Areas: bombs (chain reaction, deferred - see above) and power-ups.
func _on_area_entered(area: Area2D) -> void:
	if not authority:
		return
	if area is Bomb:
		area.trigger_explosion.call_deferred()
	elif area is Powerup:
		area.destroy()
