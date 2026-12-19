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
			if tab.has("custom"):
				continue  # (shows its own: Controls, the control profiles)
			assert_false(SettingsCatalog.visible_sections(tab, false).is_empty(), "%s / %s" % [menu, tab["tab"]])


func test_personal_and_match_settings_are_split() -> void:
	var user := SettingsCatalog.keys(SettingsCatalog.USER)
	var match_keys := SettingsCatalog.keys(SettingsCatalog.MATCH)
	for key in ["master_volume", "show_player_hud", "gore_family_friendly"]:
		assert_has(user, key)
	for key in ["bomb_fuse_time", "player_speed", "starting_max_bombs", "powerup_drop_chance"]:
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
	screen.show_tab(2)  # Players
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
	assert_true(screen.find_child("ControlsEditor", true, false).is_ancestor_of(focused),
		"Controls has no settings rows: its own first button")
	screen._unhandled_input(_press(&"ui_tab_previous"))
	screen._unhandled_input(_press(&"ui_tab_previous"))
	assert_eq(screen.current_tab(), SettingsCatalog.tabs(SettingsCatalog.USER).size() - 1, "wraps round")


func test_moving_onto_a_tab_shows_it() -> void:
	var screen := _open(SettingsCatalog.MATCH)
	screen._tab_buttons[3].grab_focus()
	assert_eq(screen.current_tab(), 3)
	assert_not_null(screen.get_option("bomb_fuse_time"))


func test_focused_row_is_highlighted() -> void:
	var screen := _open(SettingsCatalog.USER)
	var option: Control = screen.get_option("music_volume")
	option.grab_focus()
	var row: PanelContainer = option.get_parent().get_parent()
	assert_eq(row.get_theme_stylebox("panel"), screen._row_focus_style)


func test_reset_only_resets_its_own_menu() -> void:
	GameSettings.bomb_fuse_time = 4.0
	GameSettings.show_player_hud = false
	var screen := _open(SettingsCatalog.MATCH)
	screen._reset_button.pressed.emit()
	assert_eq(GameSettings.bomb_fuse_time, GameSettings.DEFAULTS["bomb_fuse_time"])
	assert_false(GameSettings.show_player_hud, "a personal setting: untouched")
	GameSettings.show_player_hud = true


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
		if not LevelLibrary.is_extra_large(entry["path"]):  # (local play: one screen)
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
	assert_eq(setup.get_selected_paths().size(), _shown_presets(), "the group ticks its levels")
	setup._checks[LevelLibrary.PRESETS[0]["path"]].button_pressed = false
	assert_false(built_in_box.button_pressed, "one unticked: the group isn't all ticked any more")
	setup._checks[LevelLibrary.PRESETS[0]["path"]].button_pressed = true
	assert_true(built_in_box.button_pressed, "and back")
	var every_shown_ticked: bool = setup._checks.keys().all(func(path: String) -> bool:
		return not setup.is_shown(path) or setup._checks[path].button_pressed)
	assert_eq(setup._all_check.button_pressed, every_shown_ticked, "All is ticked only when every level shown is")


## The built-in levels local play lists: all but the extra large ones.
func _shown_presets() -> int:
	return LevelLibrary.PRESETS.filter(func(entry: Dictionary) -> bool:
		return not LevelLibrary.is_extra_large(entry["path"])).size()


func test_extra_large_levels_are_only_playable_when_nobody_shares_a_screen() -> void:
	var setup := _setup_screen()
	var expanse := "res://levels/expanse.json"
	assert_false(setup.is_playable(expanse), "local play: one screen")
	assert_false(setup.is_shown(expanse), "hidden by the filter to start with")
	assert_false(expanse in setup.get_selected_paths())
	setup._playable_check.button_pressed = false
	assert_true(setup.is_shown(expanse), "filter off: listed")
	assert_true(setup._checks[expanse].disabled, "but can't be picked")
	assert_true(setup._checks[expanse].tooltip_text.contains("machine of their own"), "and says why")
	setup._all_check.toggled.emit(true)
	assert_false(expanse in setup.get_selected_paths(), "not even by All")
	setup.free()
	Lobby.players[1]["peer"] = 2  # (as if on a machine of their own)
	assert_true(Lobby.each_on_own_machine())
	setup = _setup_screen()
	assert_true(setup.is_playable(expanse))
	assert_true(setup.is_shown(expanse))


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


func test_levels_without_room_for_everyone_are_hidden_until_the_filter_is_off() -> void:
	while Lobby.player_count() < 5:  # most built-in levels have 4 spawn points
		Lobby.add_player()
	var setup := _setup_screen()
	var classic := "res://levels/classic.json"
	for entry in LevelLibrary.PRESETS:
		if LevelLibrary.player_capacity(entry["path"]) < 5:
			assert_false(setup.is_shown(entry["path"]), "%s is hidden" % entry["name"])
	assert_true(setup._filter_note.text.contains("hidden by the filters"), setup._filter_note.text)
	setup._playable_check.button_pressed = false
	assert_true(setup.is_shown(classic))
	assert_true(setup._checks[classic].disabled)
	assert_true(setup._checks[classic].tooltip_text.contains("Room for only 4 players"), setup._checks[classic].tooltip_text)
	assert_false(classic in setup.get_selected_paths())


# --- Match setup: player counts, search and filters ---------------------------------------

func test_each_level_shows_its_player_count_and_size() -> void:
	var setup := _setup_screen()
	var details: Label = setup._details["res://levels/classic.json"]
	assert_true(details.text.begins_with("4 players"), details.text)
	assert_true(details.text.contains("13×11"), details.text)


func test_search_by_name() -> void:
	var setup := _setup_screen()
	setup._search_edit.text = "carou"
	setup._search_edit.text_changed.emit("carou")
	assert_true(setup.is_shown("res://levels/carousel.json"), "case and part of the name")
	assert_true(setup.is_shown("res://levels/grand_carousel.json"))
	assert_false(setup.is_shown("res://levels/classic.json"))


func test_group_boxes_tick_only_the_levels_shown() -> void:
	var setup := _setup_screen()
	setup._all_check.toggled.emit(false)
	setup._search_edit.text = "Carousel"
	setup._search_edit.text_changed.emit("Carousel")
	setup._all_check.toggled.emit(true)
	assert_eq(setup.get_selected_paths(), ["res://levels/carousel.json", "res://levels/grand_carousel.json"] as Array[String])
	assert_true(setup._all_check.button_pressed, "all of those shown are ticked")
	setup._checks["res://levels/classic.json"].set_pressed_no_signal(true)
	setup._refresh()
	assert_true(setup._filter_note.text.contains("1 of them is ticked"), setup._filter_note.text)
	assert_eq(setup.get_selected_paths().size(), 3, "a hidden pick is still played")


func test_size_players_and_rules_filters() -> void:
	Lobby.players[1]["peer"] = 2  # (everything playable)
	var setup := _setup_screen()
	setup._size_filter.select(LevelLibrary.SIZE_CLASSES.find(LevelLibrary.SIZE_EXTRA_LARGE) + 1)
	setup._refresh()
	for path: String in setup._checks:
		assert_eq(setup.is_shown(path), setup._info[path]["extra_large"], path)
	setup._size_filter.select(0)
	setup._set_players_filter(8)
	setup._refresh()
	for path: String in setup._checks:
		assert_eq(setup.is_shown(path), setup._info[path]["capacity"] == 8, path)
	setup._players_filter.select(0)
	setup._rules_filter.select(setup.RulesFilter.OWN)
	setup._refresh()
	for path: String in setup._checks:
		assert_eq(setup.is_shown(path), setup._level_rules.has(path), path)


func test_clear_filters_shows_every_level() -> void:
	var setup := _setup_screen()
	setup._search_edit.text = "zzz"
	setup._refresh()
	assert_true(setup._filter_note.text.contains("No level matches"), setup._filter_note.text)
	setup._clear_filters_button.pressed.emit()
	assert_false(setup.is_filtered())
	assert_true(setup._clear_filters_button.disabled)
	for path: String in setup._checks:
		assert_true(setup.is_shown(path), path)


func test_sorting_reorders_the_list() -> void:
	var setup := _setup_screen()
	setup._sort_option.select(setup.Sort.NAME)
	setup._sort_option.item_selected.emit(setup.Sort.NAME)
	var list: VBoxContainer = setup._group_lists[setup._groups.keys()[0]]
	var first: Dictionary = LevelLibrary.PRESETS[0]
	for entry in LevelLibrary.PRESETS:
		if tr(entry["name"]).naturalnocasecmp_to(tr(first["name"])) < 0:
			first = entry
	assert_eq(list.get_child(0), setup._rows[first["path"]])
	setup._sort_option.select(setup.Sort.SIZE)
	setup._sort_option.item_selected.emit(setup.Sort.SIZE)
	assert_eq(list.get_child(list.get_child_count() - 1).get_child(0), setup._checks[_largest_extra_large()])


func _largest_extra_large() -> String:
	var best := ""
	var best_area := 0
	for entry in LevelLibrary.PRESETS:
		var info := LevelLibrary.level_info(entry["path"])
		if info["extra_large"] and info["area"] > best_area:
			best = entry["path"]
			best_area = info["area"]
	return best


func test_filters_come_back_from_the_match_settings() -> void:
	SceneRouter._match_setup_draft = { "paths": [], "wins": 5, "shuffle": false,
		"filters": { "search": "moat", "players": 4, "size": 2, "rules": 0, "sort": 1, "playable": false } }
	var setup := _setup_screen()
	assert_eq(setup._search_edit.text, "moat")
	assert_eq(setup._players_filter_value(), 4)
	assert_eq(setup._size_filter.selected, 2)
	assert_eq(setup._sort_option.selected, 1)
	assert_false(setup._playable_check.button_pressed)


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
	screen.show_tab(2)  # Players: three sections, too tall for the view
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
	screen.show_tab(2)  # Players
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
	screen.show_tab(2)  # Players: tall enough to scroll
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
	screen.show_tab(2)  # Players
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


# --- Pickups: linked percentages, typed values, subsections ----------------------------

func _open_pickups() -> Control:
	var screen := _open(SettingsCatalog.MATCH)
	var tabs := SettingsCatalog.tabs(SettingsCatalog.MATCH)
	for i in tabs.size():
		if tabs[i]["tab"] == "Pickups":
			screen.show_tab(i)
	return screen


func _type(screen: Control, key: String, text: String) -> void:
	var field: LineEdit = screen._numbers[key][2]
	field.text = text
	field.text_submitted.emit(text)


func test_every_linked_group_adds_up_to_100_by_default() -> void:
	var groups := SettingsCatalog.linked_groups(SettingsCatalog.MATCH)
	for group: String in ["kinds", "powerups", "curses", "blessings", "items"]:
		assert_true(groups.has(group), group)
	for group: String in groups:
		var total := 0
		for key: String in groups[group]:
			total += int(GameSettings.DEFAULTS[key])
		assert_eq(total, 100, group)


func test_moving_a_linked_slider_rebalances_the_rest() -> void:
	var screen := _open_pickups()
	var slider: HSlider = screen.get_option("curse_drop_chance")
	slider.value = 45
	assert_eq(GameSettings.curse_drop_chance, 45)
	assert_eq(screen.linked_total("kinds"), 100)
	assert_true(GameSettings.powerup_share < 55, "the others gave way")
	assert_eq(GameSettings.blessing_drop_chance, GameSettings.item_drop_chance, "in proportion")
	assert_eq((screen._numbers["powerup_share"][2] as LineEdit).text, str(GameSettings.powerup_share), "shown")


func test_typing_a_linked_value_leaves_the_rest() -> void:
	var screen := _open_pickups()
	_type(screen, "curse_drop_chance", "30")
	assert_eq(GameSettings.curse_drop_chance, 30)
	assert_eq(GameSettings.powerup_share, 60, "not recalculated")
	assert_eq(screen.unbalanced_groups(), ["kinds"] as Array[String])
	assert_true((screen._linked_totals["kinds"] as Label).text.contains("120%"), (screen._linked_totals["kinds"] as Label).text)


func test_going_back_unbalanced_asks_and_can_put_them_back() -> void:
	var screen := _open_pickups()
	_type(screen, "curse_drop_chance", "30")
	screen._on_back_pressed()
	var dialog: ConfirmationDialog = screen.get_node_or_null("UnbalancedDialog")
	assert_not_null(dialog, "asks")
	assert_true(dialog.dialog_text.contains("120%"), dialog.dialog_text)
	dialog.confirmed.emit()  # "Fix them": stays
	assert_eq(GameSettings.curse_drop_chance, 30, "still there to fix")
	screen.put_back(screen.unbalanced_groups())
	assert_eq(GameSettings.curse_drop_chance, 10, "as it was")
	assert_true(screen.unbalanced_groups().is_empty())


func test_typed_values_are_kept_in_range_and_bad_ones_ignored() -> void:
	var screen := _open_pickups()
	_type(screen, "curse_speed_duration", "500")
	assert_eq(GameSettings.curse_speed_duration, 30.0, "the slider's most")
	_type(screen, "curse_speed_duration", "12.5")
	assert_eq(GameSettings.curse_speed_duration, 12.5, "finer than the slider's steps")
	_type(screen, "curse_speed_duration", "lots")
	assert_eq(GameSettings.curse_speed_duration, 12.5, "not a number: unchanged")
	assert_eq((screen._numbers["curse_speed_duration"][2] as LineEdit).text, "12.5")


func test_the_crate_chance_is_shown_and_typed_as_a_percentage() -> void:
	var screen := _open_pickups()
	assert_eq((screen._numbers["powerup_drop_chance"][2] as LineEdit).text, "60")
	_type(screen, "powerup_drop_chance", "45%")
	assert_almost_eq(GameSettings.powerup_drop_chance, 0.45, 0.0001)
	assert_eq(SettingsCatalog.describe("powerup_drop_chance", 0.45), "Crates that drop something (%): 45.0%")


func test_headings_with_nothing_shown_under_them_are_left_out() -> void:
	var tab := { "tab": "T", "sections": [{ "title": "S", "items": [
		{ "heading": "Shown" }, { "key": "kick_distance", "label": "a" },
		{ "heading": "Hidden" }, { "key": "bomb_move_delay", "label": "b", "advanced": true },
	]}]}
	var headings := func(advanced: bool) -> Array:
		var result := []
		for section: Dictionary in SettingsCatalog.visible_sections(tab, advanced):
			for item: Dictionary in section["items"]:
				if SettingsCatalog.is_heading(item):
					result.append(item["heading"])
		return result
	assert_eq(headings.call(false), ["Shown"], "only an advanced setting under it: left out")
	assert_eq(headings.call(true), ["Shown", "Hidden"])
	assert_eq(SettingsCatalog.describe("curse_blind_duration", 8.0), "Blind - Lasts (s): 8.0")


func test_old_weights_are_scaled_to_100_when_loaded() -> void:
	var path := "user://test_old_shares.cfg"
	var cfg := ConfigFile.new()
	for entry: Dictionary in Powerup.blessing_weights():
		cfg.set_value(GameSettings.SECTION, Powerup.blessing_setting(entry["type"], "weight"), 10)
	cfg.set_value(GameSettings.SECTION, "curse_drop_chance", 30)
	cfg.save(path)
	GameSettings.load_settings(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var total := 0
	for entry: Dictionary in Powerup.blessing_weights():
		total += int(entry["weight"])
	assert_eq(total, 100, "12 blessings, equal")
	assert_eq(GameSettings.powerup_share, 40, "what the others left")
	assert_eq(GameSettings.to_percentages([1, 1, 1]), [34, 33, 33] as Array[int])
	assert_eq(GameSettings.to_percentages([0, 0], 10), [5, 5] as Array[int])


func test_tile_settings_have_their_own_tab_one_section_per_tile() -> void:
	var tiles: Dictionary = SettingsCatalog.tabs(SettingsCatalog.MATCH).filter(
		func(tab: Dictionary) -> bool: return tab["tab"] == "Tiles")[0]
	var titles: Array = tiles["sections"].map(func(section: Dictionary) -> String: return section["title"])
	assert_eq(titles, ["Sticky goo", "Teleporters", "Player launch pads", "Conveyors", "Speed mist", "Poison mist",
		"Daze mist", "Gas mist", "Storm mist", "Brittle bridge", "Timed bridge", "Bomb spawner"])
	assert_eq(SettingsCatalog.describe("poison_mist_time", 3.0), "Poison mist - Kills after (s inside): 3.0",
		"a level's rules name the tile")
