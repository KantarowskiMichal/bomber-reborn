class_name PlayerInput
extends RefCounted
## One player's controls, the way the game uses them: the direction held
## (diagonals too, up to length 1 - an analog stick gives less) and the
## buttons pressed.
##
## Where they come from doesn't matter to the player: this machine's own
## keyboard or controller (Player.read_device_input), or - online, on the
## host - what the player's machine sent (GameSync, InputCodec). Online the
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

