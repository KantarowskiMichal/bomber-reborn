extends TestCase
## Playing on a touchscreen (phones and tablets - see Platform): the
## touchscreen as a device, the on-screen controls (TouchControls), and what
## a phone leaves out.

const GameScene := preload("res://game/game.tscn")
const MainMenuScene := preload("res://ui/main_menu/main_menu.tscn")
const TMP_PATH := "user://test_tmp_touch_lobby.cfg"

var controls: TouchControls


func after_each() -> void:
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(TMP_PATH)
	get_tree().paused = false
	if Platform.simulated:
		Platform.simulated = false
		Graphics.apply()  # (the window back as it was, for the tests after)


func _controls() -> TouchControls:
	controls = add_temp(TouchControls.new())
	return controls


func _touch(index: int, at: Vector2, pressed := true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	get_viewport().push_input(event, true)  # (in the viewport's own coordinates)


func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	get_viewport().push_input(event, true)  # (in the viewport's own coordinates)


func _held() -> Vector2:
	return Input.get_vector(&"touch_left", &"touch_right", &"touch_up", &"touch_down")


func _button(action: String) -> Vector2:
	for button: Dictionary in TouchControls.BUTTONS:
		if button["action"] == action:
			return controls._button_at(button)
	return Vector2.ZERO


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


# --- The device -------------------------------------------------------------------

func test_the_touchscreen_is_a_device_only_where_there_is_one() -> void:
	assert_false(Controls.TOUCH in Controls.available_devices(), "a computer without one")
	Platform.simulated = true
	assert_eq(Controls.available_devices()[0], Controls.TOUCH)
	assert_eq(Controls.device_name(Controls.TOUCH), "Touchscreen")
	assert_false(Controls.emote_uses_stick(Controls.TOUCH), "emote held, the stick points")


func test_a_phones_player_plays_on_the_touchscreen() -> void:
	Platform.simulated = true
	Lobby.use_online_players()
	assert_eq(Lobby.players[0]["device"], Controls.TOUCH)


func test_a_computers_player_doesnt() -> void:
	Lobby.use_online_players()
	assert_ne(Lobby.players[0]["device"], Controls.TOUCH)


func test_a_touchscreen_player_is_remembered() -> void:
	assert_true(Lobby.set_device(0, Controls.TOUCH))
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.players[0]["device"], Controls.TOUCH)


# --- The stick ----------------------------------------------------------------------

func test_the_stick_comes_up_where_the_thumb_does() -> void:
	_controls()
	var at := Vector2(_screen().x * 0.75, _screen().y * 0.5)
	_touch(0, at)
	assert_eq(controls.stick, Vector2.ZERO, "down: not pushed yet")
	_drag(0, at + Vector2(40, 0))  # half way out
	var expected := inverse_lerp(TouchControls.STICK_DEADZONE, 1.0, 0.5)
	assert_almost_eq(controls.stick.x, expected, 0.001)
	assert_almost_eq(_held().x, expected, 0.001, "the touchscreen's actions, as the player reads them")
	assert_almost_eq(_held().y, 0.0, 0.001)
	_drag(0, at + Vector2(0, -80))
	assert_true(_held().distance_to(Vector2.UP) < 0.001, "all the way up")
	_touch(0, at + Vector2(0, -80), false)
	assert_eq(_held(), Vector2.ZERO, "let go")


func test_a_little_push_doesnt_count() -> void:
	_controls()
	var at := Vector2(_screen().x * 0.75, _screen().y * 0.5)
	_touch(0, at)
	_drag(0, at + Vector2(TouchControls.STICK_RADIUS * TouchControls.STICK_DEADZONE * 0.9, 0))
	assert_eq(_held(), Vector2.ZERO)


func test_the_stick_follows_a_thumb_sliding_past_its_edge() -> void:
	_controls()
	var at := Vector2(_screen().x * 0.6, _screen().y * 0.5)
	_touch(0, at)
	_drag(0, at + Vector2(200, 0))
	assert_almost_eq(_held().x, 1.0, 0.001)
	# Its middle came along (to +120): +80 is left of it now - it'd be
	# right of where the thumb came down.
	_drag(0, at + Vector2(80, 0))
	assert_almost_eq(_held().x, -inverse_lerp(TouchControls.STICK_DEADZONE, 1.0, 0.5), 0.001)


func test_a_thumb_on_the_buttons_side_moves_nothing() -> void:
	_controls()
	_touch(0, Vector2(_screen().x * 0.4, _screen().y * 0.3))
	_drag(0, Vector2(_screen().x * 0.4 + 60, _screen().y * 0.3))
	assert_eq(_held(), Vector2.ZERO)


# --- The buttons --------------------------------------------------------------------

func test_the_buttons_press_their_actions() -> void:
	_controls()
	for action: String in ["bomb", "interact", "emote"]:
		_touch(1, _button(action))
		assert_true(Input.is_action_pressed(Controls.action(Controls.TOUCH, action)), action)
		_touch(1, _button(action), false)
		assert_false(Input.is_action_pressed(Controls.action(Controls.TOUCH, action)), "%s let go" % action)


func test_the_buttons_are_left_of_the_middle_and_the_stick_right() -> void:
	_controls()
	assert_true(_button("bomb").x < _screen().x * 0.5)
	assert_true(controls._from_corner(TouchControls.STICK_REST, true).x > _screen().x * 0.5)


func test_moving_and_bombing_at_once() -> void:
	_controls()
	var at := Vector2(_screen().x * 0.75, _screen().y * 0.5)
	_touch(0, at)
	_drag(0, at + Vector2(0, 80))
	_touch(1, _button("bomb"))
	assert_true(Input.is_action_pressed(&"touch_bomb"))
	assert_true(_held().distance_to(Vector2.DOWN) < 0.001, "still moving")
	_touch(0, at + Vector2(0, 80), false)
	assert_true(Input.is_action_pressed(&"touch_bomb"), "the bomb finger's still down")
	_touch(1, _button("bomb"), false)


func test_the_stick_and_buttons_swap_sides() -> void:
	_controls()
	GameSettings.touch_stick_side = GameSettings.TouchStickSide.LEFT
	assert_true(_button("bomb").x > _screen().x * 0.5, "the buttons on the right")
	var at := Vector2(_screen().x * 0.25, _screen().y * 0.5)
	_touch(0, at)
	_drag(0, at + Vector2(-80, 0))
	assert_true(_held().distance_to(Vector2.LEFT) < 0.001, "the stick on the left")


func test_round_over_leaves_only_the_pause_button() -> void:
	_controls()
	_touch(1, _button("bomb"))
	controls.playing = false
	assert_false(Input.is_action_pressed(&"touch_bomb"), "let go of")
	_touch(2, _button("bomb"))
	assert_false(Input.is_action_pressed(&"touch_bomb"), "nothing there now")


# --- In the game --------------------------------------------------------------------

func test_a_touchscreen_player_gets_the_controls() -> void:
	var game: Game = add_temp(GameScene.instantiate())
	assert_null(game.get_node_or_null("TouchControls"), "keyboard players: none")
	_temp_nodes.erase(game)
	game.free()
	Lobby.set_device(0, Controls.TOUCH)
	game = add_temp(GameScene.instantiate())
	var on_screen: TouchControls = game.get_node_or_null("TouchControls")
	assert_not_null(on_screen)
	game.game_over = true
	assert_false(on_screen.playing, "the round's over")


func test_the_pause_button_pauses_the_game() -> void:
	Lobby.set_device(0, Controls.TOUCH)
	var game: Game = add_temp(GameScene.instantiate())
	controls = game.get_node("TouchControls")
	_touch(0, controls._pause_at())
	Input.flush_buffered_events()
	assert_true(get_tree().paused)
	assert_true((game.get_node("PauseMenu") as PauseMenu).visible)
	(game.get_node("PauseMenu") as PauseMenu).close()


# --- What a phone leaves out --------------------------------------------------------

func test_a_phone_has_no_local_play_or_level_editor() -> void:
	var menu: Control = add_temp(MainMenuScene.instantiate())
	assert_true(menu.get_node("%LocalPlayButton").visible)
	assert_true(menu.get_node("%LevelsButton").visible)
	_temp_nodes.erase(menu)
	menu.free()
	Platform.simulated = true
	menu = add_temp(MainMenuScene.instantiate())
	assert_false(menu.get_node("%LocalPlayButton").visible)
	assert_false(menu.get_node("%LevelsButton").visible)
	assert_true(menu.get_node("%OnlinePlayButton").visible)
	Audio.stop_music(false)  # the menu's music - stopped a frame before the end
	await get_tree().process_frame


func test_the_touch_settings_only_show_with_a_touchscreen() -> void:
	var tab: Dictionary = SettingsCatalog.tabs(SettingsCatalog.USER).filter(func(t: Dictionary) -> bool:
		return t["tab"] == "Controls")[0]
	assert_true(SettingsCatalog.visible_sections(tab, true).is_empty())
	Platform.simulated = true
	assert_eq(SettingsCatalog.visible_sections(tab, true)[0]["title"], "Touch controls")


func test_the_window_settings_arent_on_a_phone() -> void:
	var tab: Dictionary = SettingsCatalog.tabs(SettingsCatalog.USER).filter(func(t: Dictionary) -> bool:
		return t["tab"] == "Display")[0]
	var titles := func() -> Array:
		return SettingsCatalog.visible_sections(tab, true).map(func(section: Dictionary) -> String: return section["title"])
	assert_has(titles.call(), "Graphics")
	Platform.simulated = true
	assert_does_not_have(titles.call(), "Graphics")


func test_a_phone_shows_only_controller_profiles() -> void:
	Platform.simulated = true
	var editor: ControlsEditor = add_temp(ControlsEditor.new())
	var option: OptionButton = editor._profile_option
	var kinds: Array = []
	for i in option.item_count:
		kinds.append(Controls.find(option.get_item_metadata(i))["kind"])
	assert_false(kinds.is_empty())
	assert_does_not_have(kinds, Controls.KEYBOARD)
	assert_eq(ControlsEditor.shown_profile, Controls.DEFAULT_PAD_PROFILE)
	for button in editor.find_children("*", "Button", true, false):
		assert_ne((button as Button).text, "New keyboard profile")
	ControlsEditor.shown_profile = "kb_wasd"


func test_a_phone_plays_with_the_touchscreen_and_controllers() -> void:
	Platform.simulated = true
	Controls.simulate_joypads([0])
	assert_eq(Controls.available_devices(), [Controls.TOUCH, "joy0"] as Array[String], "no keyboards")
	Lobby.use_online_players()
	assert_true(Lobby.add_player())
	assert_eq(Lobby.players[1]["device"], "joy0", "a couch player on a controller")
	assert_true(Lobby.add_player())
	assert_eq(Lobby.players[2]["device"], Lobby.NO_DEVICE, "nothing left - not a keyboard")


# --- A phone's screen ---------------------------------------------------------------

func test_a_phone_draws_everything_bigger() -> void:
	assert_eq(get_window().content_scale_factor, 1.0)
	Platform.simulated = true
	Graphics.apply()
	assert_eq(get_window().content_scale_factor, Platform.PHONE_UI_SCALE)


func test_the_touch_controls_dont_grow_with_it() -> void:
	Platform.simulated = true
	_controls()
	var bomb: Dictionary = TouchControls.BUTTONS[0]
	var edge := _button("bomb") + Vector2((bomb["radius"] + TouchControls.TOUCH_SLACK) / Platform.PHONE_UI_SCALE - 1.0, 0)
	_touch(1, edge)
	assert_true(Input.is_action_pressed(&"touch_bomb"), "its edge, at its size on a computer")
	_touch(1, edge, false)
	var at := Vector2(_screen().x * 0.75, _screen().y * 0.5)
	_touch(0, at)
	_drag(0, at + Vector2(TouchControls.STICK_RADIUS / Platform.PHONE_UI_SCALE, 0))
	assert_almost_eq(_held().x, 1.0, 0.001, "pushed all the way at its size on a computer")


func test_a_phone_says_tap() -> void:
	Platform.simulated = true
	MatchState.start(["res://levels/classic.json", "res://levels/open_arena.json"] as Array[String], 3, false)
	var game: Game = add_temp(GameScene.instantiate())
	var result: RoundResult = game.get_node("RoundResult")
	for connection in result.continue_requested.get_connections():
		result.continue_requested.disconnect(connection["callable"])  # (no next round here)
	game._decide_round()
	assert_true(await _until_shown(result))
	assert_true(result.get_node("%Hint").text.begins_with("Tap to continue"), result.get_node("%Hint").text)
	assert_false((game.get_node("PauseMenu/Center/Card/Content/Hint") as Control).visible, "no Esc / Start hint")
	MatchState.end()


func _until_shown(result: RoundResult) -> bool:
	for i in 300:
		if result.visible and result.is_accepting_continue() and result.get_node("%Hint").visible:
			return true
		await get_tree().process_frame
	return false
