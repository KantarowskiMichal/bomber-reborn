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
