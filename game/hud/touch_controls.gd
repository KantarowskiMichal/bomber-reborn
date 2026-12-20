class_name TouchControls
extends CanvasLayer
## On-screen controls for this machine's player on the touchscreen
## (Controls.TOUCH): a movement stick on one side of the screen and buttons
## on the other - Place bomb (big), Use item and Emote - and a pause button
## at the top. The stick is on the right, unless GameSettings.touch_stick_side
## says left.
##
## The stick floats: it comes up wherever a thumb comes down on its side of
## the screen (it rests, faintly, near the corner till then), and follows
## the thumb if it slides on past the stick's edge. Holding Emote opens the
## emote wheel, and the stick points on it - as on a keyboard.
##
## Sizes are for the design size (1280 x 720): where everything's drawn
## bigger (Platform.ui_scale, on a phone), the controls aren't - they'd
## cover the arena.
##
## They work the touchscreen's input actions as keys would, so the player
## (and the emote wheel) read them like any device's. When the round's over
## only the pause button stays (the results go on with a tap); while the
## game's paused nothing shows.

## How far the stick's knob goes from its middle, the knob's size, and how
## far it has to go (of that) to count.
const STICK_RADIUS := 80.0
const KNOB_RADIUS := 36.0
const STICK_DEADZONE := 0.15
## Where the stick rests, from its side's bottom corner.
const STICK_REST := Vector2(210.0, 190.0)
## Where each button is, from its side's bottom corner (x from the edge, y
## from the bottom), and its size.
const BUTTONS := [
	{ "action": "bomb", "at": Vector2(150.0, 150.0), "radius": 78.0 },
	{ "action": "interact", "at": Vector2(292.0, 226.0), "radius": 52.0 },
	{ "action": "emote", "at": Vector2(118.0, 324.0), "radius": 46.0 },
]
## A touch this far past a button's edge still presses it.
const TOUCH_SLACK := 14.0
## The pause button, from the buttons' side's top corner.
const PAUSE_AT := Vector2(56.0, 56.0)
const PAUSE_RADIUS := 28.0

const FILL := Color(0.05, 0.06, 0.1, 0.35)
const FILL_PRESSED := Color(1.0, 1.0, 1.0, 0.3)
const RIM := Color(1.0, 1.0, 1.0, 0.35)
const RIM_PRESSED := Color(1.0, 1.0, 1.0, 0.6)
const ICON_INK := Color(0.12, 0.12, 0.16, 0.9)

## The stick's tilt now (length 0..1, past the deadzone) - what it's
## pressing the movement actions with.
var stick := Vector2.ZERO
## How far down the screen the HUD across its top reaches (a match's score
## bar): the pause button goes under it. Set by the Game.
var top_of_room := func() -> float: return 0.0
## The stick and buttons are shown (the pause button always is).
var playing := true:
	set(value):
		playing = value
		if not playing:
			release_all()
		_canvas.queue_redraw()

var _canvas := Node2D.new()
## The size of one design unit (see the sizes above) on the screen.
var _unit := 1.0
## The finger on the stick (-1: none), the stick's middle and the finger.
var _stick_finger := -1
var _stick_middle := Vector2.ZERO
var _stick_finger_at := Vector2.ZERO
## Fingers on buttons: index -> action.
var _pressed: Dictionary = {}
## top_of_room when last drawn.
var _drawn_top := 0.0


func _init() -> void:
	layer = 6  # over the arena, the HUD and the countdown; under the results and the pause menu
	_unit = 1.0 / Platform.ui_scale()
	add_child(_canvas)
	_canvas.draw.connect(_draw_controls)


func _ready() -> void:
	GameSettings.touch_stick_side_changed.connect(_side_changed)
	get_viewport().size_changed.connect(_canvas.queue_redraw)


func _process(_delta: float) -> void:
	if top_of_room.call() != _drawn_top:  # (the score bar has its size)
		_canvas.queue_redraw()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED:
			release_all()
			_canvas.visible = false
		NOTIFICATION_UNPAUSED:
			_canvas.visible = true
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_EXIT_TREE:
			release_all()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _touch_down(touch.index, touch.position):
				get_viewport().set_input_as_handled()
		elif _touch_up(touch.index):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_finger:
			_move_stick(drag.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).device == InputEvent.DEVICE_ID_EMULATION:
		# The click a tap makes too (touch-to-mouse): not for whatever's under
		# a control (the results going on, when the pause button was meant).
		if _is_on_control((event as InputEventMouseButton).position):
			get_viewport().set_input_as_handled()


## Lets go of every button and the stick.
func release_all() -> void:
	for action: String in _pressed.values():
		Input.action_release(_action(action))
	_pressed.clear()
	_stick_finger = -1
	_set_stick(Vector2.ZERO)
	_canvas.queue_redraw()


# =============================================================================
# TOUCHES
# =============================================================================

## A finger comes down: the pause button, a button, or the stick on its
## side of the screen. Returns whether it was for the controls.
func _touch_down(index: int, at: Vector2) -> bool:
	if at.distance_to(_pause_at()) <= (PAUSE_RADIUS + TOUCH_SLACK) * _unit:
		_press_pause()
		return true
	if not playing:
		return false
	for button: Dictionary in BUTTONS:
		if at.distance_to(_button_at(button)) <= (float(button["radius"]) + TOUCH_SLACK) * _unit:
			_pressed[index] = button["action"]
			Input.action_press(_action(button["action"]))
			_canvas.queue_redraw()
			return true
	if _stick_finger < 0 and _on_stick_side(at):
		_stick_finger = index
		_stick_middle = at
		_move_stick(at)
		return true
	return false


## A finger comes up. Returns whether it was on the controls.
func _touch_up(index: int) -> bool:
	if index == _stick_finger:
		_stick_finger = -1
		_set_stick(Vector2.ZERO)
	elif _pressed.has(index):
		var action: String = _pressed[index]
		_pressed.erase(index)
		if action not in _pressed.values():  # (another finger may hold it too)
			Input.action_release(_action(action))
	else:
		return false
	_canvas.queue_redraw()
	return true


## The finger on the stick is at `at`: the stick follows it past its edge.
func _move_stick(at: Vector2) -> void:
	var reach := STICK_RADIUS * _unit
	var offset := at - _stick_middle
	if offset.length() > reach:
		_stick_middle = at - offset.normalized() * reach
		offset = at - _stick_middle
	_stick_finger_at = at
	var tilt := offset / reach
	var amount := inverse_lerp(STICK_DEADZONE, 1.0, tilt.length())
	_set_stick(tilt.normalized() * minf(amount, 1.0) if amount > 0.0 else Vector2.ZERO)
	_canvas.queue_redraw()


func _set_stick(tilt: Vector2) -> void:
	stick = tilt
	for pull: Array in [["left", -tilt.x], ["right", tilt.x], ["up", -tilt.y], ["down", tilt.y]]:
		var strength: float = pull[1]
		if strength > 0.0:
			Input.action_press(_action(pull[0]), strength)
		else:
			Input.action_release(_action(pull[0]))


## As Escape or Start would: the game's pause menu (or, the round over, the
## results' menu).
func _press_pause() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"pause"
		event.pressed = pressed
		Input.parse_input_event(event)


func _is_on_control(at: Vector2) -> bool:
	if at.distance_to(_pause_at()) <= (PAUSE_RADIUS + TOUCH_SLACK) * _unit:
		return true
	return playing and BUTTONS.any(func(button: Dictionary) -> bool:
		return at.distance_to(_button_at(button)) <= (float(button["radius"]) + TOUCH_SLACK) * _unit)


func _side_changed() -> void:
	release_all()


static func _action(action_name: String) -> StringName:
	return Controls.action(Controls.TOUCH, action_name)


# =============================================================================
# LAYOUT
# =============================================================================

func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


func _stick_on_left() -> bool:
	return GameSettings.touch_stick_side == GameSettings.TouchStickSide.LEFT


func _on_stick_side(at: Vector2) -> bool:
	return at.x < _screen().x * 0.5 if _stick_on_left() else at.x >= _screen().x * 0.5


## A point `from_corner` in from the bottom corner on the buttons' side
## (`stick_side`: the stick's) - x from the side edge, y from the bottom.
func _from_corner(from_corner: Vector2, stick_side := false) -> Vector2:
	var screen := _screen()
	var offset := from_corner * _unit
	var left := _stick_on_left() == stick_side
	return Vector2(offset.x if left else screen.x - offset.x, screen.y - offset.y)


func _button_at(button: Dictionary) -> Vector2:
	return _from_corner(button["at"])


func _pause_at() -> Vector2:
	var offset := PAUSE_AT * _unit
	var left := not _stick_on_left()
	return Vector2(offset.x if left else _screen().x - offset.x, offset.y + top_of_room.call())


# =============================================================================
# DRAWING
# =============================================================================

func _draw_controls() -> void:
	_drawn_top = top_of_room.call()
	var u := _unit
	var pause := _pause_at()
	_draw_button(pause, PAUSE_RADIUS * u, false)
	for bar: float in [-1.0, 1.0]:
		var x := pause.x + bar * 6.0 * u
		_canvas.draw_line(Vector2(x, pause.y - 9.0 * u), Vector2(x, pause.y + 9.0 * u), Color(1, 1, 1, 0.8), 5.0 * u)
	if not playing:
		return
	# The stick: resting near its corner, faintly - or under the thumb.
	if _stick_finger < 0:
		var rest := _from_corner(STICK_REST, true)
		_canvas.draw_arc(rest, STICK_RADIUS * u, 0.0, TAU, 48, Color(1, 1, 1, 0.15), 3.0 * u, true)
		_canvas.draw_circle(rest, KNOB_RADIUS * u, Color(1, 1, 1, 0.12))
	else:
		_canvas.draw_circle(_stick_middle, STICK_RADIUS * u, FILL)
		_canvas.draw_arc(_stick_middle, STICK_RADIUS * u, 0.0, TAU, 48, RIM, 3.0 * u, true)
		var knob := _stick_middle + (_stick_finger_at - _stick_middle).limit_length(STICK_RADIUS * u)
		_canvas.draw_circle(knob, KNOB_RADIUS * u, Color(1, 1, 1, 0.45))
	for button: Dictionary in BUTTONS:
		var at := _button_at(button)
		var radius: float = button["radius"] * u
		_draw_button(at, radius, button["action"] in _pressed.values())
		match button["action"]:
			"bomb":
				_draw_bomb(at, radius)
			"interact":
				_draw_item(at, radius)
			"emote":
				Emotes.draw_icon(_canvas, Emotes.Emote.LAUGH, at, radius * 0.5)


func _draw_button(at: Vector2, radius: float, pressed: bool) -> void:
	_canvas.draw_circle(at, radius, FILL_PRESSED if pressed else FILL)
	_canvas.draw_arc(at, radius, 0.0, TAU, 48, RIM_PRESSED if pressed else RIM, 3.0 * _unit, true)


## A round bomb with a lit fuse.
func _draw_bomb(at: Vector2, radius: float) -> void:
	var body := at + Vector2(-0.06, 0.08) * radius
	var r := radius * 0.4
	_canvas.draw_circle(body, r, ICON_INK)
	_canvas.draw_circle(body + Vector2(-0.35, -0.35) * r, r * 0.25, Color(1, 1, 1, 0.35))
	var neck := body + Vector2(0.62, -0.62) * r
	_canvas.draw_line(neck, neck + Vector2(0.18, -0.18) * radius, ICON_INK, radius * 0.1)
	var spark := neck + Vector2(0.3, -0.3) * radius
	_canvas.draw_circle(spark, radius * 0.11, Color(1.0, 0.6, 0.2, 0.95))
	_canvas.draw_circle(spark, radius * 0.05, Color(1.0, 0.95, 0.7))


## An item box (what Use item uses).
func _draw_item(at: Vector2, radius: float) -> void:
	var half := radius * 0.38
	var box := Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0)
	_canvas.draw_rect(box, Color(1.0, 0.8, 0.35, 0.9))
	_canvas.draw_rect(box, ICON_INK, false, 3.0 * _unit)
	_canvas.draw_line(Vector2(at.x, box.position.y), Vector2(at.x, box.end.y), ICON_INK, 3.0 * _unit)
	_canvas.draw_line(Vector2(box.position.x, at.y), Vector2(box.end.x, at.y), ICON_INK, 3.0 * _unit)
