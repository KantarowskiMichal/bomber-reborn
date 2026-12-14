extends TestCase


func test_action_names() -> void:
	assert_eq(Controls.action("kb_wasd", "up"), &"kb_wasd_up")
	assert_eq(Controls.action("joy2", "bomb"), &"joy2_bomb")


func test_every_device_has_all_actions() -> void:
	var devices: Array[String] = []
	devices.assign(Controls.KEYBOARD_LAYOUTS.keys())
	for index in Controls.MAX_JOYPADS:
		devices.append(Controls.joypad_device(index))
	for device in devices:
		for action_name in Controls.ACTIONS:
			assert_true(InputMap.has_action(Controls.action(device, action_name)),
				"%s has %s" % [device, action_name])


func test_controller_actions_only_listen_to_their_controller() -> void:
	for event in InputMap.action_get_events(&"joy3_up"):
		assert_eq(event.device, 3)


func test_controller_has_dpad_and_stick() -> void:
	var kinds := InputMap.action_get_events(&"joy0_left").map(func(e: InputEvent) -> String:
		return e.get_class())
	assert_true("InputEventJoypadButton" in kinds, "d-pad")
	assert_true("InputEventJoypadMotion" in kinds, "stick")


func test_keyboard_layouts_are_always_available() -> void:
	for device: String in Controls.KEYBOARD_LAYOUTS:
		assert_true(Controls.is_available(device))
	assert_false(Controls.is_available("joy7"), "no controllers in the test run")


func test_device_names() -> void:
	assert_eq(Controls.device_name("kb_ijkl"), "Keyboard  IJKL + O, P")
	assert_true(Controls.device_name("joy0").begins_with("Controller 1"))


func _buttons(action_name: StringName) -> Array:
	var result := []
	for event in InputMap.action_get_events(action_name):
		if event is InputEventJoypadButton:
			result.append((event as InputEventJoypadButton).button_index)
	return result


func test_controller_bomb_is_x_and_items_are_the_shoulders() -> void:
	assert_eq(_buttons(&"joy0_bomb"), [JOY_BUTTON_X])
	assert_eq(_buttons(&"joy0_interact"), [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER])


func test_controller_emotes_with_the_right_stick() -> void:
	var axes := InputMap.action_get_events(&"joy0_emote").map(func(e: InputEvent) -> int:
		return (e as InputEventJoypadMotion).axis)
	assert_eq(axes.size(), 4, "tilted any way")
	for axis: int in axes:
		assert_true(axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y])
	assert_eq(Controls.emote_stick("kb_wasd"), Vector2.ZERO)


## A key, wherever it's bound (keycode or physical keycode, and which side).
func _key_id(event: InputEventKey) -> String:
	var code := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	return "%d/%d" % [code, event.location]


func test_every_keyboard_action_has_its_own_keys() -> void:
	var owner := {}
	for device: String in Controls.KEYBOARD_LAYOUTS:
		for action_name in Controls.ACTIONS:
			var action := Controls.action(device, action_name)
			var keys := InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool:
				return e is InputEventKey)
			assert_false(keys.is_empty(), "%s has a key" % action)
			for key: InputEventKey in keys:
				var id := _key_id(key)
				assert_false(owner.has(id), "%s's key is %s's too" % [action, owner.get(id, "")])
				owner[id] = action
