extends TestCase
## The two settings screens (the player's own settings and the match rules),
## their tabs and advanced options, and menu controls for controllers.

const SettingsScene := preload("res://ui/settings_menu/settings_menu.tscn")
const MatchSetupScene := preload("res://ui/match_setup/match_setup.tscn")


func after_each() -> void:
	GameSettings.show_advanced_settings = false


func _open(menu: String) -> Control:
	SceneRouter._settings_request = { "menu": menu, "return_to": SceneRouter.MAIN_MENU }
	return add_temp(SettingsScene.instantiate())


func _press(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


# --- The catalog ---------------------------------------------------------------------

func test_every_setting_is_in_exactly_one_menu() -> void:
	var user := SettingsCatalog.keys(SettingsCatalog.USER)
	var match_keys := SettingsCatalog.keys(SettingsCatalog.MATCH)
	for key: String in GameSettings.DEFAULTS:
		if key in SettingsCatalog.NOT_IN_MENUS:
			continue
		var count := user.count(key) + match_keys.count(key)
		assert_eq(count, 1, "%s is in %d menus" % [key, count])
	for key in user + match_keys:
		assert_true(GameSettings.DEFAULTS.has(key), "%s is a real setting" % key)


func test_every_tab_shows_something_without_advanced() -> void:
	for menu: String in SettingsCatalog.MENUS:
		for tab: Dictionary in SettingsCatalog.tabs(menu):
			assert_false(SettingsCatalog.visible_sections(tab, false).is_empty(), "%s / %s" % [menu, tab["tab"]])


func test_personal_and_match_settings_are_split() -> void:
	var user := SettingsCatalog.keys(SettingsCatalog.USER)
	var match_keys := SettingsCatalog.keys(SettingsCatalog.MATCH)
	for key in ["master_volume", "hold_to_move", "show_player_hud", "gore_family_friendly"]:
		assert_has(user, key)
	for key in ["bomb_fuse_time", "movement_mode", "starting_max_bombs", "powerup_drop_chance"]:
		assert_has(match_keys, key)
	# What everyone sees happen is the match's call; only how gore looks is personal.
	for key in ["bodies_stay", "death_weight_dust", "death_weight_gore"]:
		assert_has(match_keys, key)


# --- The screen -----------------------------------------------------------------------

func test_opens_the_requested_menu_with_its_tabs() -> void:
	var screen := _open(SettingsCatalog.MATCH)
	assert_eq(screen.menu, SettingsCatalog.MATCH)
	assert_eq(screen._tab_buttons.size(), SettingsCatalog.tabs(SettingsCatalog.MATCH).size())
	assert_eq(screen._tab_buttons[0].text, "Rules")
	assert_not_null(screen.get_option("round_countdown"), "first tab shown")


func test_defaults_to_the_players_own_settings() -> void:
	SceneRouter._settings_request = {}
	var screen: Control = add_temp(SettingsScene.instantiate())
	assert_eq(screen.menu, SettingsCatalog.USER)
	assert_not_null(screen.get_option("master_volume"))


func test_advanced_options_only_when_turned_on() -> void:
	var screen := _open(SettingsCatalog.MATCH)
	screen.show_tab(1)  # Players
	assert_not_null(screen.get_option("player_speed"))
	assert_null(screen.get_option("player_hitbox_size"), "advanced: hidden")
	screen._advanced_toggle.button_pressed = true
	assert_not_null(screen.get_option("player_hitbox_size"), "shown")
	assert_true(GameSettings.show_advanced_settings, "remembered")


func test_shoulder_buttons_switch_tabs_and_focus_the_first_option() -> void:
	var screen := _open(SettingsCatalog.USER)
	screen._unhandled_input(_press(&"ui_tab_next"))
	assert_eq(screen.current_tab(), 1)
	var focused := screen.get_viewport().gui_get_focus_owner()
	assert_eq(focused.get_meta(&"setting_key", ""), "hold_to_move")
	screen._unhandled_input(_press(&"ui_tab_previous"))
	screen._unhandled_input(_press(&"ui_tab_previous"))
	assert_eq(screen.current_tab(), SettingsCatalog.tabs(SettingsCatalog.USER).size() - 1, "wraps round")


func test_moving_onto_a_tab_shows_it() -> void:
	var screen := _open(SettingsCatalog.MATCH)
	screen._tab_buttons[2].grab_focus()
	assert_eq(screen.current_tab(), 2)
	assert_not_null(screen.get_option("bomb_fuse_time"))


func test_focused_row_is_highlighted() -> void:
	var screen := _open(SettingsCatalog.USER)
	var option: Control = screen.get_option("music_volume")
	option.grab_focus()
	var row: PanelContainer = option.get_parent().get_parent()
	assert_eq(row.get_theme_stylebox("panel"), screen._row_focus_style)


func test_reset_only_resets_its_own_menu() -> void:
	GameSettings.bomb_fuse_time = 4.0
	GameSettings.hold_to_move = true
	var screen := _open(SettingsCatalog.MATCH)
	screen._reset_button.pressed.emit()
	assert_eq(GameSettings.bomb_fuse_time, GameSettings.DEFAULTS["bomb_fuse_time"])
	assert_true(GameSettings.hold_to_move, "a personal setting: untouched")


func test_changing_an_option_changes_the_setting() -> void:
	var screen := _open(SettingsCatalog.MATCH)
	var toggle: CheckButton = screen.get_option("round_countdown")
	toggle.button_pressed = not GameSettings.round_countdown
	assert_eq(GameSettings.round_countdown, toggle.button_pressed)


# --- Match setup keeps its choices while away ------------------------------------------

func test_match_setup_comes_back_as_it_was() -> void:
	SceneRouter._match_setup_draft = { "paths": ["res://levels/classic.json"], "wins": 7, "shuffle": true }
	var setup: Control = add_temp(MatchSetupScene.instantiate())
	assert_eq(setup.get_selected_paths(), ["res://levels/classic.json"] as Array[String])
	assert_eq(int(setup._wins_spin.value), 7)
	assert_true(setup._shuffle_check.button_pressed)
	assert_true(SceneRouter.take_match_setup_draft().is_empty(), "used up")


# --- Match setup: picking levels and scoring ----------------------------------------------

func _setup_screen() -> Control:
	return add_temp(MatchSetupScene.instantiate())


func test_match_setup_starts_with_the_built_in_levels() -> void:
	var setup := _setup_screen()
	var built_in: Array[String] = []
	for entry in LevelLibrary.PRESETS:
		built_in.append(entry["path"])
	for path in built_in:
		assert_has(setup.get_selected_paths(), path)
	assert_false(setup._start_button.disabled)


func test_group_and_all_boxes_tick_everything_under_them() -> void:
	var setup := _setup_screen()
	setup._all_check.toggled.emit(false)
	assert_true(setup.get_selected_paths().is_empty(), "All unticked: nothing")
	assert_true(setup._start_button.disabled, "can't start without a level")
	var built_in_box: CheckBox = setup._groups.keys()[0]
	built_in_box.toggled.emit(true)
	assert_eq(setup.get_selected_paths().size(), LevelLibrary.PRESETS.size(), "the group ticks its levels")
	setup._checks[LevelLibrary.PRESETS[0]["path"]].button_pressed = false
	assert_false(built_in_box.button_pressed, "one unticked: the group isn't all ticked any more")
	setup._checks[LevelLibrary.PRESETS[0]["path"]].button_pressed = true
	assert_true(built_in_box.button_pressed, "and back")
	assert_eq(setup._all_check.button_pressed, setup._checks.size() == LevelLibrary.PRESETS.size(),
		"All is ticked only when every level is")


func test_match_setup_remembers_its_picks() -> void:
	GameSettings.match_levels = [LevelLibrary.PRESETS[1]["path"]]
	GameSettings.match_wins = 3
	var setup := _setup_screen()
	assert_eq(setup.get_selected_paths(), [LevelLibrary.PRESETS[1]["path"]] as Array[String])
	assert_eq(int(setup._wins_spin.value), 3)
	setup._wins_spin.value = 8
	setup._remember()  # (what leaving the screen does)
	assert_eq(GameSettings.match_wins, 8, "kept for next time")


func test_match_setup_summary_and_players() -> void:
	GameSettings.draw_awards_points = false
	var setup := _setup_screen()
	setup._wins_spin.value = 4
	assert_true(setup._summary.text.begins_with("First to 4 round wins"), setup._summary.text)
	assert_true(setup._summary.text.contains("no points"))
	assert_true(setup._players.text.contains(Lobby.display_name(0)))


func test_match_setup_needs_enough_players() -> void:
	Lobby.remove_player(1)
	var setup := _setup_screen()
	assert_true(setup._start_button.disabled)
	assert_eq(setup._start_button.text, "Needs %d players" % Lobby.MIN_PLAYERS)


func test_levels_without_room_for_everyone_are_hidden() -> void:
	while Lobby.player_count() < 5:  # the built-in levels have 4 spawn points
		Lobby.add_player()
	var setup := _setup_screen()
	for entry in LevelLibrary.PRESETS:
		if LevelLibrary.player_capacity(entry["path"]) < 5:
			assert_false(setup._checks.has(entry["path"]), "%s is hidden" % entry["name"])
	assert_true(setup._hidden_count > 0)


func test_level_capacity_is_its_spawn_points() -> void:
	assert_eq(LevelLibrary.player_capacity("res://levels/classic.json"), 4)
	assert_eq(LevelLibrary.player_capacity("res://levels/__missing__.json"), 0)


# --- Controllers in menus -----------------------------------------------------------------

func _has_joy_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


func test_controller_buttons_work_in_menus() -> void:
	assert_true(_has_joy_button(&"ui_accept", JOY_BUTTON_A), "A presses the focused button")
	assert_true(_has_joy_button(&"ui_cancel", JOY_BUTTON_B), "B goes back")
	assert_true(_has_joy_button(&"pause", JOY_BUTTON_START), "Start pauses")
	assert_false(_has_joy_button(&"pause", JOY_BUTTON_B), "B doesn't pause mid-round")
	assert_true(_has_joy_button(&"ui_tab_previous", JOY_BUTTON_LEFT_SHOULDER))
	assert_true(_has_joy_button(&"ui_tab_next", JOY_BUTTON_RIGHT_SHOULDER))


func test_pressing_a_on_a_focused_button_presses_it() -> void:
	var button: Button = add_temp(Button.new())
	var presses := [0]
	button.pressed.connect(func() -> void: presses[0] += 1)
	button.grab_focus()
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.pressed = true
	get_viewport().push_input(event)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event)
	assert_eq(presses[0], 1)


# --- Level browser tabs ---------------------------------------------------------------------

func test_level_browser_tabs_switch_with_shoulder_buttons() -> void:
	var browser: Control = add_temp(load("res://ui/level_browser/level_browser.tscn").instantiate())
	var tabs: TabContainer = browser._tabs
	var focused := browser.get_viewport().gui_get_focus_owner()
	assert_eq(focused.text, "Copy", "starts on the first level's first button")
	browser._unhandled_input(_press(&"ui_tab_next"))
	assert_eq(tabs.current_tab, 1)
	focused = browser.get_viewport().gui_get_focus_owner()
	assert_true(tabs.get_current_tab_control().is_ancestor_of(focused), "focus moved into the new tab")
	browser._unhandled_input(_press(&"ui_tab_next"))
	assert_eq(tabs.current_tab, 0, "wraps round")


func test_the_new_level_dialog_fits_a_720_high_screen() -> void:
	var viewport: SubViewport = add_temp(SubViewport.new())
	viewport.size = Vector2i(1280, 720)  # the game's base size
	var browser: Control = load("res://ui/level_browser/level_browser.tscn").instantiate()
	viewport.add_child(browser)
	await get_tree().process_frame
	var dialog: AcceptDialog = browser._show_new_level_dialog()
	for i in 3:
		await get_tree().process_frame
	assert_true(dialog.size.y <= 720 and dialog.position.y >= 0, "on screen: %s at %s" % [dialog.size, dialog.position])
	var buttons := dialog.find_child("CopyList", true, false).find_children("*", "Button", true, false)
	assert_true(buttons.size() >= LevelLibrary.PRESETS.size(), "every level can be copied (scrolling)")
	dialog.hide()


# --- Scrolling with a controller ------------------------------------------------------------

## A settings screen too short to show everything at once.
func _open_short(menu: String) -> Control:
	GameSettings.show_advanced_settings = true
	var screen := _open(menu)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 420)
	return screen


func test_last_option_scrolls_to_the_very_bottom() -> void:
	var screen := _open_short(SettingsCatalog.MATCH)
	screen.show_tab(1)  # Players: three sections, too tall for the view
	await get_tree().process_frame
	await get_tree().process_frame
	screen.get_option("death_weight_gore").grab_focus()
	await get_tree().process_frame
	await get_tree().process_frame
	var bar: VScrollBar = screen._scroll.get_v_scroll_bar()
	assert_true(bar.max_value > bar.page, "needs scrolling at all")
	assert_almost_eq(float(screen._scroll.scroll_vertical), bar.max_value - bar.page, 1.0, "all the way down")


func test_first_option_of_a_card_shows_its_title() -> void:
	var screen := _open_short(SettingsCatalog.MATCH)
	screen.show_tab(1)
	await get_tree().process_frame
	await get_tree().process_frame
	screen.get_option("death_weight_gore").grab_focus()  # scrolled to the bottom
	await get_tree().process_frame
	await get_tree().process_frame
	var option: Control = screen.get_option("bodies_stay")
	option.grab_focus()  # back up to the Bodies section
	await get_tree().process_frame
	await get_tree().process_frame
	var card: Control = option.get_parent().get_parent().get_parent().get_parent()
	assert_true(card.get_global_rect().position.y >= screen._scroll.get_global_rect().position.y - 1.0,
		"the whole Bodies card, title included, is in view")


func test_mouse_wheel_on_a_slider_moves_it_not_the_list() -> void:
	var screen := _open_short(SettingsCatalog.MATCH)
	screen.show_tab(1)  # Players: tall enough to scroll
	await get_tree().process_frame
	await get_tree().process_frame
	var slider: HSlider = screen.get_option("player_speed")
	var before_value := slider.value
	var before_scroll: int = screen._scroll.scroll_vertical
	for button: MouseButton in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = button
		wheel.pressed = true
		wheel.position = slider.get_global_rect().get_center()
		wheel.global_position = wheel.position
		get_viewport().push_input(wheel, true)
	assert_almost_eq(slider.value, before_value + slider.step, 0.001, "up, up, down")
	assert_eq(screen._scroll.scroll_vertical, before_scroll, "the list stayed put")


func test_mouse_wheel_elsewhere_still_scrolls_the_list() -> void:
	var screen := _open_short(SettingsCatalog.MATCH)
	screen.show_tab(1)
	await get_tree().process_frame
	await get_tree().process_frame
	var label: Control = screen.get_option("player_speed").get_parent().get_child(0)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = label.get_global_rect().get_center()
	wheel.global_position = wheel.position
	get_viewport().push_input(wheel, true)
	await get_tree().process_frame
	assert_true(screen._scroll.scroll_vertical > 0, "scrolled down")
