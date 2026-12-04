class_name FallEffect
extends Node2D
## A short animation of a player or bomb dropping into a hole. Purely visual:
## the thing it shows is already out of the game when this starts (a player
## is dead, a bomb freed) - this is just a look-alike being animated.
##
## Seen from above, "falling" means: slide to the middle of the hole, then
## shrink, spin and fade into the dark, speeding up as it goes. Players first
## teeter on the edge for a moment with bulging, panicking eyes.
##
## Draw order: all fall effects live under the Arena's Effects node, above the
## hole tiles. Each new one is added last, so something that falls in later
## is drawn on top of anything still on its way down.

const SLIDE_TIME := 0.1
const TEETER_TIME := 0.35
const FALL_TIME := 0.75
const SPIN_TURNS := 1.25
## Color of things far down the hole.
const DEPTH_COLOR := Color(0.08, 0.08, 0.12)

const BOMB_TEXTURE := preload("res://game/bomb/bomb.svg")

var _visual: Node2D
var _hole_center := Vector2.ZERO
var _teeter := false
var _time := 0.0


## Effect for a player falling into the hole at `cell`.
static func for_player(player: Player, cell: Vector2i) -> FallEffect:
	var effect := FallEffect.new()
	effect.position = player.position
	effect._hole_center = Grid.grid_to_world(cell)
	effect._teeter = true
	var sprite := PlayerSprite.new()
	effect._visual = sprite
	effect.add_child(sprite)
	sprite.setup(PlayerModels.get_shape(player.model), GameSettings.player_hitbox_size * 0.5, player.player_color)
	sprite.look(player.facing_direction)
	sprite.panic = true
	return effect


## Effect for a bomb falling into the hole at `cell`, starting where the bomb
## is drawn right now (it may still be sliding in).
static func for_bomb(bomb: Bomb, cell: Vector2i, owner_color: Color) -> FallEffect:
	var effect := FallEffect.new()
	effect.position = bomb.position
	effect._hole_center = Grid.grid_to_world(cell)
	var body := Sprite2D.new()
	body.texture = BOMB_TEXTURE
	body.scale = Vector2(0.5, 0.5)
	effect._visual = body
	effect.add_child(body)
	var ring := Node2D.new()
	ring.draw.connect(func() -> void:
		ring.draw_arc(Vector2(0, 4), 18.0, 0.0, TAU, 40, owner_color, Bomb.RING_WIDTH, true))
	body.add_child(ring)
	ring.scale = Vector2(2, 2)  # undo the body's 0.5 scale
	return effect


func _ready() -> void:
	var tween := create_tween()
	tween.tween_property(self, "position", _hole_center, SLIDE_TIME)
	if _teeter:
		# Wobble on the edge, a little bigger (closer to the camera) as they lean over.
		tween.tween_property(_visual, "scale", Vector2.ONE * 1.12, TEETER_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_visual, "scale", _visual.scale * 0.05, FALL_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "rotation", TAU * SPIN_TURNS, FALL_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "modulate", DEPTH_COLOR, FALL_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


func _process(delta: float) -> void:
	# Flail: a quick side-to-side wobble while teetering.
	_time += delta
	if _teeter and _time < SLIDE_TIME + TEETER_TIME:
		_visual.rotation = sin(_time * 40.0) * 0.18


## Total length of the animation.
func duration() -> float:
	return SLIDE_TIME + (TEETER_TIME if _teeter else 0.0) + FALL_TIME
