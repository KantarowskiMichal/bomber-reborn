extends Node
## The input devices players can use, the control profiles that say which
## keys or controller inputs do what, and the input actions built from them.
## Autoloaded as "Controls".
##
## Every device has the same seven actions (ACTIONS): up, down, left, right,
## bomb, interact (uses the item held; ends a ghost blessing early) and
## emote (opens the emote wheel - see EmoteWheel). Player code just asks for
## Controls.action(device, "up").
##
## Control profiles - two kinds:
## - keyboard profiles: each one is a device of its own ("kb_wasd", ...) -
##   the lobby offers them next to the controllers, one player each,
## - controller profiles: each controller ("joy0" .. "joy7") plays with one
##   of them (set_pad_profile - remembered per controller); any number of
##   controllers can share one.
## Built in: WASD, IJKL and Arrows (keyboard) and Controller. Players can
## rebind those (reset_profile puts one back) and make their own (Settings >
## Controls, see ControlsEditor). Saved in user://controls.cfg.
##
## A binding is a Dictionary:
##   { "key": physical keycode, "location": KeyLocation }  a keyboard key,
##   { "button": JoyButton }                              a controller button,
##   { "axis": JoyAxis, "sign": -1.0 or 1.0 }             a stick or trigger tilted that way,
##   { "stick": JOY_AXIS_LEFT_X or JOY_AXIS_RIGHT_X }     a whole stick (the emote wheel's).
## Every action has up to MAX_BINDINGS of them. Emote on a stick opens the
## wheel by tilting the stick, which also points; otherwise the emote input is
## held and the movement inputs point (see EmoteWheel).
##
## The actions are made here (not in the Input Map editor): each controller's
## must listen to that one controller only, and the keys are the players'.
##
## The touchscreen is a device too ("touch", where there is one - see
## Platform.has_touchscreen): it has no profile; the on-screen controls
## (TouchControls) work its actions, as keys would. Its emote is held while
## the stick points.
##
## Menus work with any controller too (set up in _add_menu_controls):
##   ui_accept  A          ui_cancel   B          (plus the keyboard keys)
##   pause      Start / Escape - pauses the game
##   ui_tab_previous / ui_tab_next   LB / RB, or Q / E - switch menu tabs
## A phone's back button (or gesture) is Escape: back in the menus, the
## pause menu in a round - not quitting the game.

## Emitted when a controller is plugged in or unplugged.
signal devices_changed
## Emitted when a profile is made, renamed, rebound or deleted.
signal profiles_changed

const ACTIONS: Array[String] = ["up", "down", "left", "right", "bomb", "interact", "emote"]
## What the actions are called in menus.
const ACTION_NAMES := {
	"up": "Up", "down": "Down", "left": "Left", "right": "Right",
	"bomb": "Place bomb", "interact": "Use item", "emote": "Emote",
}

## Profile kinds.
const KEYBOARD := "keyboard"
const CONTROLLER := "controller"
## The touchscreen, as a device.
const TOUCH := "touch"
## The built-in controller profile (every controller's, until one is picked).
const DEFAULT_PAD_PROFILE := "pad_default"
## The most inputs one action can have.
const MAX_BINDINGS := 2
const MAX_NAME_LENGTH := 20
const SAVE_PATH := "user://controls.cfg"

const MAX_JOYPADS := 8
## Stick tilt needed before it counts (and before analog movement starts).
const STICK_DEADZONE := 0.3

const _BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	JOY_BUTTON_MISC1: "Share", JOY_BUTTON_PADDLE1: "Paddle 1", JOY_BUTTON_PADDLE2: "Paddle 2",
	JOY_BUTTON_PADDLE3: "Paddle 3", JOY_BUTTON_PADDLE4: "Paddle 4", JOY_BUTTON_TOUCHPAD: "Touchpad",
}

## Every profile: [{ "id", "name", "kind", "bindings": { action: [binding, ...] } }],
## the built-in ones first.
var profiles: Array[Dictionary] = []
## Which controller profile each controller plays with: joypad index -> id.
var _pad_profiles: Dictionary = {}
## False while the tests run: the player's own controls file is left alone.
var save_to_user_file := true

## Tests pretend which controllers are connected, so they don't depend on
## what's plugged into the machine (see simulate_joypads).
var _simulating := false
var _simulated_joypads: Array[int] = []


func _ready() -> void:
	reset_profiles()
	load_profiles()
	_add_menu_controls()
	_build_touch_actions()
	if Platform.is_mobile():
		get_tree().quit_on_go_back = false  # (see _notification)
		if not OS.has_feature("mobile"):
			Input.emulate_touch_from_mouse = true  # trying it on a computer
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void:
		devices_changed.emit())


func _notification(what: int) -> void:
	# A phone's back button: Escape.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and Platform.is_mobile():
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = pressed
			Input.parse_input_event(key)


# =============================================================================
# DEVICES
# =============================================================================

## Input action name for one of a device's actions, e.g. ("joy1", "bomb") -> "joy1_bomb".
static func action(device: String, action_name: String) -> StringName:
	return StringName("%s_%s" % [device, action_name])


static func is_joypad(device: String) -> bool:
	return device.begins_with("joy")


static func joypad_device(index: int) -> String:
	return "joy%d" % index


static func joypad_index(device: String) -> int:
	return device.trim_prefix("joy").to_int()


static func is_touch(device: String) -> bool:
	return device == TOUCH


## The keyboard devices: one per keyboard profile, in order.
func keyboard_devices() -> Array[String]:
	var devices: Array[String] = []
	for profile in profiles:
		if profile["kind"] == KEYBOARD:
			devices.append(profile["id"])
	return devices


func is_keyboard(device: String) -> bool:
	return not find(device).is_empty() and find(device)["kind"] == KEYBOARD


## Every device that can be used right now: the touchscreen (if there's
## one), keyboard profiles (not on a phone or tablet: no keyboard), then the
## connected controllers.
func available_devices() -> Array[String]:
	var devices: Array[String] = []
	if Platform.has_touchscreen():
		devices.append(TOUCH)
	if not Platform.is_mobile():
		devices.append_array(keyboard_devices())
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


## Human-readable device name for menus.
func device_name(device: String) -> String:
	if is_touch(device):
		return tr("Touchscreen")
	if is_keyboard(device):
		return tr("Keyboard  %s") % tr(find(device)["name"])
	if is_joypad(device):
		var index := joypad_index(device)
		var joy_name := Input.get_joy_name(index)
		return tr("Controller %d%s") % [index + 1, "  (%s)" % joy_name if joy_name != "" else ""]
	return device


## The profile a device plays with: a keyboard's own, or the controller's
## (see set_pad_profile). {} for no such device.
func profile_of(device: String) -> Dictionary:
	if is_joypad(device):
		return find(pad_profile(device))
	return find(device)


## Which controller profile a controller plays with.
func pad_profile(device: String) -> String:
	var id: String = _pad_profiles.get(joypad_index(device), DEFAULT_PAD_PROFILE)
	return id if not find(id).is_empty() else DEFAULT_PAD_PROFILE


## Has a controller play with a controller profile (remembered).
func set_pad_profile(device: String, id: String) -> void:
	var profile := find(id)
	if not is_joypad(device) or profile.is_empty() or profile["kind"] != CONTROLLER:
		return
	_pad_profiles[joypad_index(device)] = id
	_build_device_actions(device)
	save_profiles()
	profiles_changed.emit()


## The stick that opens a controller's emote wheel and points on it (see
## EmoteWheel), as a vector - ZERO if the device's emote isn't on a stick.
func emote_stick(device: String) -> Vector2:
	if not is_joypad(device):
		return Vector2.ZERO
	for binding: Dictionary in profile_of(device).get("bindings", {}).get("emote", []):
		if binding.has("stick"):
			var index := joypad_index(device)
			var x_axis: int = binding["stick"]
			return Vector2(Input.get_joy_axis(index, x_axis), Input.get_joy_axis(index, x_axis + 1))
	return Vector2.ZERO


## True if the device's emote is on a stick (tilt it to open the wheel);
## false: the emote input is held and the movement inputs point.
func emote_uses_stick(device: String) -> bool:
	return profile_of(device).get("bindings", {}).get("emote", []).any(func(binding: Dictionary) -> bool:
		return binding.has("stick"))


# =============================================================================
# PROFILES
# =============================================================================

## The built-in profiles, as they come.
static func builtin_profiles() -> Array[Dictionary]:
	var wasd := _keyboard_profile("kb_wasd", "WASD", [KEY_W], [KEY_S], [KEY_A], [KEY_D],
		[KEY_SPACE, KEY_TAB], [KEY_E, [KEY_SHIFT, KEY_LOCATION_LEFT]], [KEY_Q])
	var ijkl := _keyboard_profile("kb_ijkl", "IJKL", [KEY_I], [KEY_K], [KEY_J], [KEY_L],
		[KEY_O, KEY_U], [KEY_P, KEY_Y], [KEY_H])
	var arrows := _keyboard_profile("kb_arrows", "Arrows", [KEY_UP], [KEY_DOWN], [KEY_LEFT], [KEY_RIGHT],
		[KEY_ENTER, KEY_KP_ENTER], [[KEY_SHIFT, KEY_LOCATION_RIGHT], KEY_KP_0], [[KEY_CTRL, KEY_LOCATION_RIGHT]])
	var pad := { "id": DEFAULT_PAD_PROFILE, "name": "Controller", "kind": CONTROLLER, "bindings": {
		"up": [{ "button": JOY_BUTTON_DPAD_UP }, { "axis": JOY_AXIS_LEFT_Y, "sign": -1.0 }],
		"down": [{ "button": JOY_BUTTON_DPAD_DOWN }, { "axis": JOY_AXIS_LEFT_Y, "sign": 1.0 }],
		"left": [{ "button": JOY_BUTTON_DPAD_LEFT }, { "axis": JOY_AXIS_LEFT_X, "sign": -1.0 }],
		"right": [{ "button": JOY_BUTTON_DPAD_RIGHT }, { "axis": JOY_AXIS_LEFT_X, "sign": 1.0 }],
		"bomb": [{ "button": JOY_BUTTON_X }],
		"interact": [{ "button": JOY_BUTTON_LEFT_SHOULDER }, { "button": JOY_BUTTON_RIGHT_SHOULDER }],
		"emote": [{ "stick": JOY_AXIS_RIGHT_X }],
	}}
	var result: Array[Dictionary] = [wasd, ijkl, arrows, pad]
	return result


## A keyboard profile; each key list holds keycodes, or [keycode, location].
static func _keyboard_profile(id: String, profile_name: String, up: Array, down: Array, left: Array,
		right: Array, bomb: Array, interact: Array, emote: Array) -> Dictionary:
	var bindings := {}
	var lists := [up, down, left, right, bomb, interact, emote]
	for i in ACTIONS.size():
		var keys: Array = []
		for key: Variant in lists[i]:
			keys.append({ "key": key[0], "location": key[1] } if key is Array else { "key": key, "location": KEY_LOCATION_UNSPECIFIED })
		bindings[ACTIONS[i]] = keys
	return { "id": id, "name": profile_name, "kind": KEYBOARD, "bindings": bindings }


static func is_builtin(id: String) -> bool:
	return builtin_profiles().any(func(profile: Dictionary) -> bool: return profile["id"] == id)


## Back to just the built-in profiles, as they come (tests; reset_profile
## does one).
func reset_profiles() -> void:
	profiles = builtin_profiles()
	_pad_profiles.clear()
	_build_all_actions()
	profiles_changed.emit()


## The profile with that id, {} if there's none.
func find(id: String) -> Dictionary:
	for profile in profiles:
		if profile["id"] == id:
			return profile
	return {}


func profiles_of_kind(kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.assign(profiles.filter(func(profile: Dictionary) -> bool: return profile["kind"] == kind))
	return result


## Makes a new profile: a copy of `copy_of` - or, not given, a fresh one
## (a keyboard one with nothing bound yet, so it clashes with no other; a
## controller one as the built-in one). Returns its id.
func create_profile(kind: String, copy_of := "") -> String:
	var source := find(copy_of)
	if source.is_empty() or source["kind"] != kind:
		source = find("kb_wasd" if kind == KEYBOARD else DEFAULT_PAD_PROFILE)
	var prefix := "kb_custom_" if kind == KEYBOARD else "pad_custom_"
	var number := 1
	while not find(prefix + str(number)).is_empty():
		number += 1
	var profile := {
		"id": prefix + str(number),
		"name": _unused_name("%s %d" % [tr("Keyboard") if kind == KEYBOARD else tr("Controller"), number]
			if copy_of == "" else tr("%s copy") % tr(source["name"])),
		"kind": kind,
		"bindings": (source["bindings"] as Dictionary).duplicate(true),
	}
	if kind == KEYBOARD and copy_of == "":
		for action_name: String in ACTIONS:
			profile["bindings"][action_name] = []
	profiles.append(profile)
	_build_device_actions(profile["id"])
	_changed()
	return profile["id"]


func rename_profile(id: String, new_name: String) -> void:
	var profile := find(id)
	var cleaned := new_name.strip_edges().left(MAX_NAME_LENGTH)
	if profile.is_empty() or cleaned == "" or cleaned == profile["name"]:
		return
	profile["name"] = _unused_name(cleaned, id)
	_changed()


## Deletes a profile of the player's own (the built-in ones stay).
## Controllers that played with it go back to the built-in one.
func delete_profile(id: String) -> void:
	if is_builtin(id) or find(id).is_empty():
		return
	profiles.erase(find(id))
	for index: int in _pad_profiles.keys():
		if _pad_profiles[index] == id:
			_pad_profiles.erase(index)
			_build_device_actions(joypad_device(index))
	_erase_device_actions(id)
	_changed()


## Puts a built-in profile back as it came.
func reset_profile(id: String) -> void:
	for original in builtin_profiles():
		if original["id"] == id:
			var profile := find(id)
			profile["name"] = original["name"]
			profile["bindings"] = original["bindings"]
			_rebuild_profile_actions(id)
			_changed()
			return


## Binds `binding` to an action, in its input slot `slot` (0 .. MAX_BINDINGS - 1).
## Another action of the profile with that input already gets this one's
## old input in its place (swapped - nothing left unbound that wasn't).
## Returns false if the input doesn't suit the profile (a key in a
## controller profile, a whole stick for anything but the emote).
func bind(id: String, action_name: String, slot: int, binding: Dictionary) -> bool:
	var profile := find(id)
	if profile.is_empty() or action_name not in ACTIONS or slot < 0 or slot >= MAX_BINDINGS \
			or not suits(profile["kind"], action_name, binding):
		return false
	var bindings: Dictionary = profile["bindings"]
	if not bindings.has(action_name):
		bindings[action_name] = []
	var mine: Array = bindings[action_name]
	var old: Dictionary = mine[slot] if slot < mine.size() else {}
	for other_action: String in ACTIONS:
		var others: Array = bindings.get(other_action, [])
		for i in range(others.size() - 1, -1, -1):
			if not same_input(others[i], binding):
				continue
			if other_action == action_name:
				if i != slot:  # already in its other slot: just the one
					others.remove_at(i)
					if i < slot:
						slot -= 1
			elif not old.is_empty() and suits(profile["kind"], other_action, old) \
					and not others.any(func(b: Dictionary) -> bool: return same_input(b, old)):
				others[i] = old  # swapped
			else:
				others.remove_at(i)
	if slot < mine.size():
		mine[slot] = binding
	else:
		mine.append(binding)
	_rebuild_profile_actions(id)
	_changed()
	return true


## Removes an action's input in `slot`.
func unbind(id: String, action_name: String, slot: int) -> void:
	var profile := find(id)
	if profile.is_empty():
		return
	var mine: Array = profile["bindings"].get(action_name, [])
	if slot >= 0 and slot < mine.size():
		mine.remove_at(slot)
		_rebuild_profile_actions(id)
		_changed()


## True if the input can be bound to the action in a profile of `kind`.
static func suits(kind: String, action_name: String, binding: Dictionary) -> bool:
	if binding.has("key"):
		return kind == KEYBOARD
	if binding.has("stick"):
		return kind == CONTROLLER and action_name == "emote"
	return kind == CONTROLLER and (binding.has("button") or binding.has("axis"))


## Two bindings for the same input (a key on either side: the same as one on a side).
static func same_input(a: Dictionary, b: Dictionary) -> bool:
	if a.has("key") and b.has("key"):
		var a_location: int = a.get("location", 0)
		var b_location: int = b.get("location", 0)
		return a["key"] == b["key"] and (a_location == b_location or a_location == 0 or b_location == 0)
	if a.has("button") and b.has("button"):
		return a["button"] == b["button"]
	if a.has("axis") and b.has("axis"):
		return a["axis"] == b["axis"] and signf(a["sign"]) == signf(b["sign"])
	if a.has("stick") or b.has("stick"):
		var a_stick: int = a.get("stick", int(a.get("axis", -10)) & ~1)
		var b_stick: int = b.get("stick", int(b.get("axis", -10)) & ~1)
		return a_stick == b_stick and (a.has("stick") or a.has("axis")) and (b.has("stick") or b.has("axis"))
	return false


## The binding an input event would make in a profile of `kind` (key down,
## button down, stick or trigger pushed well over), {} if none. `for_emote`:
## a stick makes the whole stick.
static func binding_from_event(event: InputEvent, kind: String, for_emote := false) -> Dictionary:
	if kind == KEYBOARD and event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return {}
		var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return { "key": code, "location": key.location }
	if kind == CONTROLLER and event is InputEventJoypadButton:
		return { "button": (event as InputEventJoypadButton).button_index } if event.pressed else {}
	if kind == CONTROLLER and event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) < 0.6:
			return {}
		if for_emote and motion.axis <= JOY_AXIS_RIGHT_Y:
			return { "stick": motion.axis & ~1 }
		return { "axis": motion.axis, "sign": signf(motion.axis_value) }
	return {}


## What an input is called in menus, e.g. "Space", "Right Shift", "LB",
## "Left stick up", "Right stick".
static func binding_name(binding: Dictionary) -> String:
	if binding.has("key"):
		var key_name := OS.get_keycode_string(binding["key"])
		match int(binding.get("location", 0)):
			KEY_LOCATION_LEFT:
				return TranslationServer.translate("Left %s") % key_name
			KEY_LOCATION_RIGHT:
				return TranslationServer.translate("Right %s") % key_name
		return key_name if key_name != "" else TranslationServer.translate("Key %d") % binding["key"]
	if binding.has("button"):
		return TranslationServer.translate(_BUTTON_NAMES.get(binding["button"], TranslationServer.translate("Button %d") % binding["button"]))
	if binding.has("stick"):
		return TranslationServer.translate("Left stick" if binding["stick"] == JOY_AXIS_LEFT_X else "Right stick")
	if binding.has("axis"):
		var axis: int = binding["axis"]
		var negative: bool = binding["sign"] < 0.0
		match axis:
			JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X:
				var left := axis == JOY_AXIS_LEFT_X
				return TranslationServer.translate(("Left stick %s" if left else "Right stick %s")) % TranslationServer.translate("left" if negative else "right")
			JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_Y:
				var left := axis == JOY_AXIS_LEFT_Y
				return TranslationServer.translate(("Left stick %s" if left else "Right stick %s")) % TranslationServer.translate("up" if negative else "down")
			JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
		return TranslationServer.translate("Axis %d %s") % [axis, "-" if negative else "+"]
	return "-"


## Keys two keyboard devices share: [key name, ...] - they'd clash if both
## played at once.
func shared_keys(device_a: String, device_b: String) -> Array[String]:
	var shared: Array[String] = []
	var a := find(device_a)
	var b := find(device_b)
	if a.is_empty() or b.is_empty() or a["kind"] != KEYBOARD or b["kind"] != KEYBOARD:
		return shared
	for action_a: String in ACTIONS:
		for binding: Dictionary in a["bindings"].get(action_a, []):
			for action_b: String in ACTIONS:
				for other: Dictionary in b["bindings"].get(action_b, []):
					if same_input(binding, other) and binding_name(binding) not in shared:
						shared.append(binding_name(binding))
	return shared


func _unused_name(wanted: String, except := "") -> String:
	var candidate := wanted
	var number := 2
	while profiles.any(func(profile: Dictionary) -> bool:
			return profile["id"] != except and profile["name"] == candidate):
		candidate = "%s %d" % [wanted, number]
		number += 1
	return candidate


func _changed() -> void:
	save_profiles()
	profiles_changed.emit()


# =============================================================================
# SAVING
# =============================================================================

func save_profiles(path: String = SAVE_PATH) -> Error:
	if path == SAVE_PATH and not save_to_user_file:
		return OK
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "profiles", profiles)
	var pads := {}
	for index: int in _pad_profiles:
		pads[str(index)] = _pad_profiles[index]
	cfg.set_value("controls", "pad_profiles", pads)
	return cfg.save(path)


## Loads saved profiles: the built-in ones as the player left them, and
## their own. Anything that doesn't make sense is skipped.
func load_profiles(path: String = SAVE_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for entry: Variant in cfg.get_value("controls", "profiles", []):
		if not entry is Dictionary:
			continue
		var id: String = str(entry.get("id", ""))
		var kind: String = str(entry.get("kind", ""))
		if id == "" or kind not in [KEYBOARD, CONTROLLER] or not entry.get("bindings") is Dictionary:
			continue
		var bindings := {}
		for action_name: String in ACTIONS:
			var kept: Array = []
			for binding: Variant in entry["bindings"].get(action_name, []):
				if binding is Dictionary and suits(kind, action_name, binding) and kept.size() < MAX_BINDINGS:
					kept.append(binding)
			bindings[action_name] = kept
		var profile_name := str(entry.get("name", "")).strip_edges().left(MAX_NAME_LENGTH)
		var existing := find(id)
		if not existing.is_empty():
			if existing["kind"] == kind:
				existing["bindings"] = bindings
				if profile_name != "":
					existing["name"] = profile_name
		elif not is_builtin(id):
			profiles.append({ "id": id, "name": profile_name if profile_name != "" else id, "kind": kind, "bindings": bindings })
	var pads: Variant = cfg.get_value("controls", "pad_profiles", {})
	if pads is Dictionary:
		for index_text: Variant in pads:
			var id: String = str(pads[index_text])
			if not find(id).is_empty() and find(id)["kind"] == CONTROLLER:
				_pad_profiles[str(index_text).to_int()] = id
	_build_all_actions()
	profiles_changed.emit()


# =============================================================================
# INPUT ACTIONS
# =============================================================================

func _build_all_actions() -> void:
	for action_name in InputMap.get_actions():
		if str(action_name).begins_with("kb_") or str(action_name).begins_with("joy"):
			InputMap.erase_action(action_name)
	for device in keyboard_devices():
		_build_device_actions(device)
	for index in MAX_JOYPADS:
		_build_device_actions(joypad_device(index))


## A profile changed: the actions of every device playing with it.
func _rebuild_profile_actions(id: String) -> void:
	if find(id).get("kind") == KEYBOARD:
		_build_device_actions(id)
		return
	for index in MAX_JOYPADS:
		if pad_profile(joypad_device(index)) == id:
			_build_device_actions(joypad_device(index))


func _build_device_actions(device: String) -> void:
	var profile := profile_of(device)
	var joypad := joypad_index(device) if is_joypad(device) else -1
	for action_name: String in ACTIONS:
		var events: Array[InputEvent] = []
		for binding: Dictionary in profile.get("bindings", {}).get(action_name, []):
			events.append_array(_events_for(binding))
		var full_name := action(device, action_name)
		if InputMap.has_action(full_name):
			InputMap.erase_action(full_name)
		InputMap.add_action(full_name, STICK_DEADZONE)
		for event: InputEvent in events:
			event.device = joypad
			InputMap.action_add_event(full_name, event)


## The touchscreen's actions: no events - TouchControls presses them (the
## stick by how far it's pushed, so no deadzone here: it has its own).
func _build_touch_actions() -> void:
	for action_name: String in ACTIONS:
		if not InputMap.has_action(action(TOUCH, action_name)):
			InputMap.add_action(action(TOUCH, action_name), 0.0)


func _erase_device_actions(device: String) -> void:
	for action_name: String in ACTIONS:
		if InputMap.has_action(action(device, action_name)):
			InputMap.erase_action(action(device, action_name))


static func _events_for(binding: Dictionary) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	if binding.has("key"):
		var key := InputEventKey.new()
		key.physical_keycode = binding["key"]
		key.location = binding.get("location", KEY_LOCATION_UNSPECIFIED)
		events.append(key)
	elif binding.has("button"):
		var button := InputEventJoypadButton.new()
		button.button_index = binding["button"]
		events.append(button)
	elif binding.has("axis"):
		var motion := InputEventJoypadMotion.new()
		motion.axis = binding["axis"]
		motion.axis_value = binding["sign"]
		events.append(motion)
	elif binding.has("stick"):
		for axis_sign: Array in [[0, -1.0], [0, 1.0], [1, -1.0], [1, 1.0]]:
			var motion := InputEventJoypadMotion.new()
			motion.axis = binding["stick"] + axis_sign[0]
			motion.axis_value = axis_sign[1]
			events.append(motion)
	return events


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
