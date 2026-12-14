extends Node
## The input devices players can use, and the input actions for each one.
## Autoloaded as "Controls".
##
## A device is identified by a String id:
##   "kb_wasd", "kb_ijkl", "kb_arrows"  keyboard layouts. Their actions
##       ("kb_wasd_up", ...) live in Project Settings > Input Map, so the keys
##       can be rebound there.
##   "joy0" .. "joy7"  game controllers. Their actions ("joy0_up", ...) are
##       created here at startup, because each must listen to one controller
##       only - the Input Map editor can't express that.
##
## Every device has the same seven actions: up, down, left, right, bomb,
## interact (uses the item held; ends a ghost blessing early) and emote
## (opens the emote wheel - see EmoteWheel).
## Player code just asks for Controls.action(device, "up").
##
## Controllers: d-pad or left stick to move, X places a bomb, LB / RB use
## the item, the right stick picks an emote. Keyboards: the layout's emote
## key (Q, H, Right Ctrl) held, then the movement keys pick one.
##
## Menus work with any controller too (set up in _add_menu_controls):
##   ui_accept  A          ui_cancel   B          (plus the keyboard keys)
##   pause      Start / Escape - pauses the game (B doesn't, mid-round: on a
##              controller B and Y are interact)
##   ui_tab_previous / ui_tab_next   LB / RB, or Q / E - switch menu tabs

## Emitted when a controller is plugged in or unplugged.
signal devices_changed

const ACTIONS: Array[String] = ["up", "down", "left", "right", "bomb", "interact", "emote"]

## Keyboard layouts, in the order they are offered.
const KEYBOARD_LAYOUTS := {
	"kb_wasd": "Keyboard  WASD + Space, E",
	"kb_ijkl": "Keyboard  IJKL + O, P",
	"kb_arrows": "Keyboard  Arrows + Enter, Right Shift",
}

const MAX_JOYPADS := 8
## Stick tilt needed before it counts (and before analog movement starts).
const STICK_DEADZONE := 0.3

const _JOY_DIRECTIONS := {
	"up": { "button": JOY_BUTTON_DPAD_UP, "axis": JOY_AXIS_LEFT_Y, "sign": -1.0 },
	"down": { "button": JOY_BUTTON_DPAD_DOWN, "axis": JOY_AXIS_LEFT_Y, "sign": 1.0 },
	"left": { "button": JOY_BUTTON_DPAD_LEFT, "axis": JOY_AXIS_LEFT_X, "sign": -1.0 },
	"right": { "button": JOY_BUTTON_DPAD_RIGHT, "axis": JOY_AXIS_LEFT_X, "sign": 1.0 },
}
const _JOY_BOMB_BUTTONS: Array[JoyButton] = [JOY_BUTTON_X]
const _JOY_INTERACT_BUTTONS: Array[JoyButton] = [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]


## Tests pretend which controllers are connected, so they don't depend on
## what's plugged into the machine (see simulate_joypads).
var _simulating := false
var _simulated_joypads: Array[int] = []


func _ready() -> void:
	_create_joypad_actions()
	_add_menu_controls()
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void:
		devices_changed.emit())


## Input action name for one of a device's actions, e.g. ("joy1", "bomb") -> "joy1_bomb".
static func action(device: String, action_name: String) -> StringName:
	return StringName("%s_%s" % [device, action_name])


static func is_joypad(device: String) -> bool:
	return device.begins_with("joy")


static func joypad_device(index: int) -> String:
	return "joy%d" % index


## Every device that can be used right now: keyboard layouts, then the
## connected controllers.
func available_devices() -> Array[String]:
	var devices: Array[String] = []
	devices.assign(KEYBOARD_LAYOUTS.keys())
	for index in connected_joypads():
		devices.append(joypad_device(index))
	return devices


## Indices of connected controllers (only the first MAX_JOYPADS are usable).
func connected_joypads() -> Array[int]:
	var result: Array[int] = []
	var connected: Array = _simulated_joypads if _simulating else Input.get_connected_joypads()
	for index in connected:
		if index < MAX_JOYPADS:
			result.append(index)
	result.sort()
	return result


## For tests: pretend exactly these controllers are connected. null goes
## back to the real ones.
func simulate_joypads(indices: Variant) -> void:
	_simulating = indices != null
	_simulated_joypads.assign(indices if indices != null else [])
	devices_changed.emit()


func is_available(device: String) -> bool:
	return device in available_devices()


## A controller's right stick (the emote wheel's), as a vector. ZERO for
## keyboards.
func emote_stick(device: String) -> Vector2:
	if not is_joypad(device):
		return Vector2.ZERO
	var index := device.trim_prefix("joy").to_int()
	return Vector2(Input.get_joy_axis(index, JOY_AXIS_RIGHT_X), Input.get_joy_axis(index, JOY_AXIS_RIGHT_Y))


## Human-readable device name for menus.
func device_name(device: String) -> String:
	if KEYBOARD_LAYOUTS.has(device):
		return KEYBOARD_LAYOUTS[device]
	if is_joypad(device):
		var index := device.trim_prefix("joy").to_int()
		var joy_name := Input.get_joy_name(index)
		return "Controller %d%s" % [index + 1, "  (%s)" % joy_name if joy_name != "" else ""]
	return device


func _create_joypad_actions() -> void:
	for index in MAX_JOYPADS:
		var device := joypad_device(index)
		for direction: String in _JOY_DIRECTIONS:
			var info: Dictionary = _JOY_DIRECTIONS[direction]
			var button := InputEventJoypadButton.new()
			button.button_index = info["button"]
			var stick := InputEventJoypadMotion.new()
			stick.axis = info["axis"]
			stick.axis_value = info["sign"]
			_add_action(action(device, direction), index, [button, stick])

		for button_action: Array in [["bomb", _JOY_BOMB_BUTTONS], ["interact", _JOY_INTERACT_BUTTONS]]:
			var events: Array[InputEvent] = []
			for button_index: JoyButton in button_action[1]:
				var button := InputEventJoypadButton.new()
				button.button_index = button_index
				events.append(button)
			_add_action(action(device, button_action[0]), index, events)

		# Emote: the right stick tilted any way (EmoteWheel reads which way).
		var stick_events: Array[InputEvent] = []
		for axis_sign: Array in [[JOY_AXIS_RIGHT_X, -1.0], [JOY_AXIS_RIGHT_X, 1.0],
				[JOY_AXIS_RIGHT_Y, -1.0], [JOY_AXIS_RIGHT_Y, 1.0]]:
			var stick := InputEventJoypadMotion.new()
			stick.axis = axis_sign[0]
			stick.axis_value = axis_sign[1]
			stick_events.append(stick)
		_add_action(action(device, "emote"), index, stick_events)


## Controller buttons for the menus (any controller), and the pause and tab
## actions.
func _add_menu_controls() -> void:
	_add_joy_button(&"ui_accept", JOY_BUTTON_A)
	_add_joy_button(&"ui_cancel", JOY_BUTTON_B)
	if not InputMap.has_action(&"pause"):
		InputMap.add_action(&"pause")
		var escape := InputEventKey.new()
		escape.physical_keycode = KEY_ESCAPE
		InputMap.action_add_event(&"pause", escape)
		_add_joy_button(&"pause", JOY_BUTTON_START)
	for tab_action: Array in [[&"ui_tab_previous", JOY_BUTTON_LEFT_SHOULDER, KEY_Q],
			[&"ui_tab_next", JOY_BUTTON_RIGHT_SHOULDER, KEY_E]]:
		if InputMap.has_action(tab_action[0]):
			continue
		InputMap.add_action(tab_action[0])
		_add_joy_button(tab_action[0], tab_action[1])
		var key := InputEventKey.new()
		key.physical_keycode = tab_action[2]
		InputMap.action_add_event(tab_action[0], key)


## Adds a button of any controller to an action (if it isn't there yet).
func _add_joy_button(action_name: StringName, button_index: JoyButton) -> void:
	for event in InputMap.action_get_events(action_name):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button_index:
			return
	var button := InputEventJoypadButton.new()
	button.button_index = button_index
	button.device = -1  # any controller
	InputMap.action_add_event(action_name, button)


func _add_action(action_name: StringName, joypad: int, events: Array) -> void:
	if InputMap.has_action(action_name):
		InputMap.erase_action(action_name)
	InputMap.add_action(action_name, STICK_DEADZONE)
	for event: InputEvent in events:
		event.device = joypad
		InputMap.action_add_event(action_name, event)
