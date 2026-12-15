extends TestCase


func test_action_names() -> void:
	assert_eq(Controls.action("kb_wasd", "up"), &"kb_wasd_up")
	assert_eq(Controls.action("joy2", "bomb"), &"joy2_bomb")


func test_every_device_has_all_actions() -> void:
	var devices: Array[String] = []
	devices.assign(Controls.keyboard_devices())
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
	for device: String in Controls.keyboard_devices():
		assert_true(Controls.is_available(device))
	assert_false(Controls.is_available("joy7"), "no controllers in the test run")


func test_device_names() -> void:
	assert_eq(Controls.device_name("kb_ijkl"), "Keyboard  IJKL")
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
	for device: String in Controls.keyboard_devices():
		for action_name in Controls.ACTIONS:
			var action := Controls.action(device, action_name)
			var keys := InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool:
				return e is InputEventKey)
			assert_false(keys.is_empty(), "%s has a key" % action)
			for key: InputEventKey in keys:
				var id := _key_id(key)
				assert_false(owner.has(id), "%s's key is %s's too" % [action, owner.get(id, "")])
				owner[id] = action



# --- Profiles ---------------------------------------------------------------------

const SAVE := "user://test_controls.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(SAVE)
	super.after_each()


func _keys(action_name: StringName) -> Array:
	return InputMap.action_get_events(action_name).filter(func(e: InputEvent) -> bool: return e is InputEventKey) \
		.map(func(e: InputEvent) -> int: return (e as InputEventKey).physical_keycode)


func test_built_in_profiles() -> void:
	assert_eq(Controls.keyboard_devices(), ["kb_wasd", "kb_ijkl", "kb_arrows"] as Array[String])
	assert_eq(Controls.profiles_of_kind(Controls.CONTROLLER).size(), 1)
	assert_eq(Controls.pad_profile("joy0"), Controls.DEFAULT_PAD_PROFILE)


func test_a_new_keyboard_profile_is_a_device_of_its_own() -> void:
	var id := Controls.create_profile(Controls.KEYBOARD)
	assert_true(id in Controls.keyboard_devices())
	assert_true(Controls.is_keyboard(id))
	assert_true(InputMap.has_action(Controls.action(id, "bomb")))
	assert_eq(_keys(Controls.action(id, "bomb")), [], "starts with nothing bound")
	Controls.bind(id, "bomb", 0, { "key": KEY_B, "location": 0 })
	assert_eq(_keys(Controls.action(id, "bomb")), [KEY_B])
	assert_true(Controls.device_name(id).begins_with("Keyboard  Keyboard"))


func test_a_duplicate_has_the_same_bindings() -> void:
	var id := Controls.create_profile(Controls.KEYBOARD, "kb_wasd")
	assert_eq(_keys(Controls.action(id, "up")), [KEY_W])
	assert_eq(Controls.find(id)["name"], "WASD copy")
	Controls.bind(id, "up", 0, { "key": KEY_T, "location": 0 })
	assert_eq(_keys(&"kb_wasd_up"), [KEY_W], "the original is left alone")


func test_rebinding_a_used_key_swaps() -> void:
	# Space is WASD's bomb; give it to up - bomb gets up's old W.
	Controls.bind("kb_wasd", "up", 0, { "key": KEY_SPACE, "location": 0 })
	assert_eq(_keys(&"kb_wasd_up"), [KEY_SPACE])
	assert_eq(_keys(&"kb_wasd_bomb"), [KEY_W, KEY_TAB])


func test_a_key_in_both_of_its_own_slots_is_kept_once() -> void:
	Controls.bind("kb_wasd", "bomb", 0, { "key": KEY_TAB, "location": 0 })
	assert_eq(_keys(&"kb_wasd_bomb"), [KEY_TAB])


func test_keys_and_buttons_go_in_their_own_kind_of_profile() -> void:
	assert_false(Controls.bind("kb_wasd", "bomb", 0, { "button": JOY_BUTTON_A }))
	assert_false(Controls.bind(Controls.DEFAULT_PAD_PROFILE, "bomb", 0, { "key": KEY_B, "location": 0 }))
	assert_false(Controls.bind(Controls.DEFAULT_PAD_PROFILE, "bomb", 0, { "stick": JOY_AXIS_LEFT_X }), "a whole stick: the emote only")
	assert_true(Controls.bind(Controls.DEFAULT_PAD_PROFILE, "emote", 0, { "stick": JOY_AXIS_LEFT_X }))


func test_reset_puts_a_built_in_profile_back() -> void:
	Controls.bind("kb_ijkl", "bomb", 0, { "key": KEY_B, "location": 0 })
	Controls.rename_profile("kb_ijkl", "Mine")
	Controls.reset_profile("kb_ijkl")
	assert_eq(_keys(&"kb_ijkl_bomb"), [KEY_O, KEY_U])
	assert_eq(Controls.find("kb_ijkl")["name"], "IJKL")


func test_built_in_profiles_cant_be_deleted() -> void:
	Controls.delete_profile("kb_wasd")
	assert_true(Controls.is_keyboard("kb_wasd"))


func test_deleting_a_profile() -> void:
	var id := Controls.create_profile(Controls.KEYBOARD)
	Controls.delete_profile(id)
	assert_false(Controls.is_keyboard(id))
	assert_false(InputMap.has_action(Controls.action(id, "up")))


func test_controller_profiles_are_per_controller() -> void:
	var id := Controls.create_profile(Controls.CONTROLLER)
	Controls.bind(id, "bomb", 0, { "button": JOY_BUTTON_A })
	Controls.set_pad_profile("joy1", id)
	assert_eq(_buttons(&"joy1_bomb"), [JOY_BUTTON_A])
	assert_eq(_buttons(&"joy0_bomb"), [JOY_BUTTON_X], "the others keep theirs")
	for event in InputMap.action_get_events(&"joy1_bomb"):
		assert_eq(event.device, 1)
	Controls.delete_profile(id)
	assert_eq(Controls.pad_profile("joy1"), Controls.DEFAULT_PAD_PROFILE, "back to the built-in one")
	assert_eq(_buttons(&"joy1_bomb"), [JOY_BUTTON_X])


func test_emote_on_a_button_holds_instead() -> void:
	assert_true(Controls.emote_uses_stick("joy0"))
	Controls.bind(Controls.DEFAULT_PAD_PROFILE, "emote", 0, { "button": JOY_BUTTON_Y })
	assert_false(Controls.emote_uses_stick("joy0"))
	assert_false(Controls.emote_uses_stick("kb_wasd"))


func test_profiles_are_saved_and_loaded() -> void:
	var id := Controls.create_profile(Controls.KEYBOARD)
	Controls.rename_profile(id, "Lefty")
	Controls.bind(id, "bomb", 0, { "key": KEY_Z, "location": 0 })
	Controls.bind("kb_wasd", "bomb", 0, { "key": KEY_C, "location": 0 })
	var pad := Controls.create_profile(Controls.CONTROLLER)
	Controls.set_pad_profile("joy2", pad)
	assert_eq(Controls.save_profiles(SAVE), OK)
	Controls.reset_profiles()
	assert_false(Controls.is_keyboard(id))
	Controls.load_profiles(SAVE)
	assert_eq(Controls.find(id)["name"], "Lefty")
	assert_eq(_keys(Controls.action(id, "bomb")), [KEY_Z])
	assert_eq(_keys(&"kb_wasd_bomb"), [KEY_C, KEY_TAB], "the built-in one as it was left")
	assert_eq(Controls.pad_profile("joy2"), pad)


func test_names_stay_different() -> void:
	var a := Controls.create_profile(Controls.KEYBOARD)
	var b := Controls.create_profile(Controls.KEYBOARD)
	Controls.rename_profile(b, Controls.find(a)["name"])
	assert_ne(Controls.find(a)["name"], Controls.find(b)["name"])


func test_binding_names() -> void:
	assert_eq(Controls.binding_name({ "key": KEY_SHIFT, "location": KEY_LOCATION_RIGHT }), "Right Shift")
	assert_eq(Controls.binding_name({ "button": JOY_BUTTON_LEFT_SHOULDER }), "LB")
	assert_eq(Controls.binding_name({ "axis": JOY_AXIS_LEFT_Y, "sign": -1.0 }), "Left stick up")
	assert_eq(Controls.binding_name({ "axis": JOY_AXIS_TRIGGER_RIGHT, "sign": 1.0 }), "RT")
	assert_eq(Controls.binding_name({ "stick": JOY_AXIS_RIGHT_X }), "Right stick")


func test_bindings_from_events() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	assert_eq(Controls.binding_from_event(key, Controls.KEYBOARD), { "key": KEY_G, "location": 0 })
	assert_eq(Controls.binding_from_event(key, Controls.CONTROLLER), {}, "not a controller's")
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_RIGHT_Y
	motion.axis_value = 0.9
	assert_eq(Controls.binding_from_event(motion, Controls.CONTROLLER), { "axis": JOY_AXIS_RIGHT_Y, "sign": 1.0 })
	assert_eq(Controls.binding_from_event(motion, Controls.CONTROLLER, true), { "stick": JOY_AXIS_RIGHT_X })
	motion.axis_value = 0.2
	assert_eq(Controls.binding_from_event(motion, Controls.CONTROLLER), {}, "barely touched")


func test_clashing_keyboards_in_the_lobby() -> void:
	var id := Controls.create_profile(Controls.KEYBOARD, "kb_wasd")
	Lobby.set_device(0, id)  # with WASD's keys, next to WASD itself
	var clashes := Lobby.keyboard_clashes()
	assert_eq(clashes.size(), 1)
	assert_true("W" in clashes[0][2])


func test_a_deleted_keyboard_profiles_player_has_no_device() -> void:
	var id := Controls.create_profile(Controls.KEYBOARD)
	Lobby.set_device(0, id)
	Controls.delete_profile(id)
	assert_eq(Lobby.players[0]["device"], Lobby.NO_DEVICE)
