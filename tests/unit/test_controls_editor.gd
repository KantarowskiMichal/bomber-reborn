extends TestCase
## Settings > Controls: control profiles and rebinding (ControlsEditor).

const SettingsScene := preload("res://ui/settings_menu/settings_menu.tscn")

var screen: Control
var editor: ControlsEditor


func _open() -> void:
	SceneRouter._settings_request = { "menu": SettingsCatalog.USER, "return_to": SceneRouter.MAIN_MENU }
	screen = add_temp(SettingsScene.instantiate())
	var tabs := SettingsCatalog.tabs(SettingsCatalog.USER)
	for i in tabs.size():
		if tabs[i]["tab"] == "Controls":
			screen.show_tab(i)
	editor = screen.find_child("ControlsEditor", true, false)
	ControlsEditor.shown_profile = "kb_wasd"
	editor._refresh()


func _slot(action_name: String, slot: int) -> Button:
	for control in editor.find_children("*", "Button", true, false):
		if control.get_meta(&"binding_slot", "") == "%s_%d" % [action_name, slot]:
			return control
	return null


func _key(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = true
	return key


func _press_into(action_name: String, slot: int, event: InputEvent) -> void:
	_slot(action_name, slot).pressed.emit()
	editor._capture_started -= 1000  # past the grace time
	editor._input(event)
	await get_tree().process_frame


func test_the_controls_tab_has_the_editor() -> void:
	_open()
	assert_not_null(editor)
	assert_eq(_slot("bomb", 0).text, "Space")
	assert_eq(_slot("bomb", 1).text, "Tab")
	assert_eq(_slot("emote", 1).text, "+", "an empty slot")


func test_pressing_a_slot_waits_for_a_key() -> void:
	_open()
	await _press_into("bomb", 0, _key(KEY_B))
	assert_false(editor.is_capturing())
	assert_eq(Controls.find("kb_wasd")["bindings"]["bomb"][0], { "key": KEY_B, "location": 0 })
	assert_eq(_slot("bomb", 0).text, "B")


func test_a_used_key_is_swapped_and_said() -> void:
	_open()
	await _press_into("up", 0, _key(KEY_SPACE))
	assert_eq(_slot("up", 0).text, "Space")
	assert_eq(_slot("bomb", 0).text, "W")
	assert_true(editor._status.text.contains("Place bomb"), editor._status.text)


func test_escape_leaves_it_as_it_was() -> void:
	_open()
	await _press_into("bomb", 0, _key(KEY_ESCAPE))
	assert_false(editor.is_capturing())
	assert_eq(Controls.find("kb_wasd")["bindings"]["bomb"][0]["key"], KEY_SPACE)


func test_waiting_takes_every_input() -> void:
	_open()
	_slot("bomb", 0).pressed.emit()
	editor._input(_key(KEY_B))  # straight away: the press that started it
	assert_true(editor.is_capturing(), "too soon - still waiting")


func test_a_controller_profile_takes_buttons_not_keys() -> void:
	_open()
	ControlsEditor.shown_profile = Controls.DEFAULT_PAD_PROFILE
	editor._refresh()
	await _press_into("bomb", 0, _key(KEY_B))
	assert_true(editor.is_capturing(), "a key means nothing to a controller profile")
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	editor._input(button)
	await get_tree().process_frame
	assert_eq(Controls.find(Controls.DEFAULT_PAD_PROFILE)["bindings"]["bomb"][0], { "button": JOY_BUTTON_A })


func test_new_duplicate_and_delete() -> void:
	_open()
	var count := Controls.profiles.size()
	editor._show(Controls.create_profile(Controls.KEYBOARD))
	await get_tree().process_frame
	assert_eq(Controls.profiles.size(), count + 1)
	assert_eq(_slot("bomb", 0).text, "Not bound")
	editor._on_delete_pressed()
	await get_tree().process_frame
	assert_eq(Controls.profiles.size(), count)
	assert_eq(ControlsEditor.shown_profile, "kb_wasd")


func test_built_ins_reset_instead_of_deleting() -> void:
	_open()
	Controls.bind("kb_wasd", "bomb", 0, { "key": KEY_B, "location": 0 })
	editor._on_delete_pressed()
	await get_tree().process_frame
	assert_eq(_slot("bomb", 0).text, "Space")
	assert_true(Controls.is_keyboard("kb_wasd"))
