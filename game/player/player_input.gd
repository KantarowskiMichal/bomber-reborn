class_name PlayerInput
extends RefCounted
## One player's controls, the way the game uses them: the direction held
## (diagonals too, up to length 1 - an analog stick gives less) and the
## buttons pressed.
##
## Where they come from doesn't matter to the player: this machine's own
## keyboard or controller (Player.read_device_input), or - online, on the
## host - what the player's machine sent (GameSync, from_wire). Online the
## held direction stays until the next one comes, and presses wait until
## the player uses them (take), so none is lost between frames.

var held := Vector2.ZERO
var bomb := false
var interact := false
## An emote picked (Emotes.Emote), -1 for none.
var emote := -1


func _init(held_direction := Vector2.ZERO, bomb_pressed := false, interact_pressed := false,
		emote_picked := -1) -> void:
	held = held_direction.limit_length(1.0)
	bomb = bomb_pressed
	interact = interact_pressed
	emote = emote_picked


## Something was pressed (it's worth sending reliably - see GameSync).
func has_press() -> bool:
	return bomb or interact or emote >= 0


## `newer` comes in on top: its held direction replaces ours; presses add
## up until they're taken. (Emotes are shown as they come - see
## Player.receive_input - and aren't kept.)
func add(newer: PlayerInput) -> void:
	held = newer.held
	bomb = bomb or newer.bomb
	interact = interact or newer.interact


## These controls as they are now; the presses are used up (the held
## direction stays).
func take() -> PlayerInput:
	var taken := PlayerInput.new(held, bomb, interact)
	bomb = false
	interact = false
	return taken


# =============================================================================
# ON THE WIRE (see GameSync)
# =============================================================================

## What's sent: [held, bomb, interact, emote].
func to_wire() -> Array:
	return [held, bomb, interact, emote]


## Controls as another machine sent them (see to_wire) - null if that isn't
## what they are.
static func from_wire(data: Variant) -> PlayerInput:
	if not data is Array or data.size() < 4 or not data[0] is Vector2 or not data[1] is bool \
			or not data[2] is bool or not data[3] is int:
		return null
	var held_direction: Vector2 = data[0]
	if not held_direction.is_finite():
		return null
	return PlayerInput.new(held_direction, data[1], data[2], data[3] if data[3] >= 0 and data[3] < Emotes.COUNT else -1)
