extends TestCase
## Graphics settings: display mode, window resolution and aspect ratio -
## detected from the screen - and keeping or reverting changes.

const SettingsScene := preload("res://ui/settings_menu/settings_menu.tscn")
const TMP_PATH := "user://test_tmp_graphics.cfg"


func before_each() -> void:
	Graphics.simulate_screen(Vector2i(2560, 1440))


func after_each() -> void:
	GameSettings.reset_keys(["window_mode", "window_resolution", "aspect_ratio"] as Array[String])
	Graphics.simulate_screen(null)
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(TMP_PATH)


func _values(choices: Array[Array]) -> Array:
	return choices.map(func(choice: Array) -> Variant: return choice[0])


# --- The screen ---------------------------------------------------------------------

func test_native_resolution_comes_first_and_is_the_default() -> void:
	var choices := Graphics.resolution_choices()
	assert_eq(choices[0], [Graphics.NATIVE, "Native  (2560 × 1440)"])
	assert_eq(GameSettings.window_resolution, Graphics.NATIVE)
	assert_eq(Graphics.window_size_for(Graphics.NATIVE), Vector2i(2560, 1440))


func test_only_sizes_that_fit_the_screen_are_offered() -> void:
	Graphics.simulate_screen(Vector2i(1920, 1080))
	var values := _values(Graphics.resolution_choices())
	assert_has(values, "1280x720")
	assert_has(values, "1680x1050")
	assert_does_not_have(values, "1920x1080", "that's the native one, offered once")
	assert_does_not_have(values, "2560x1440", "too big")
	assert_does_not_have(values, "1920x1200", "too tall")


func test_a_saved_size_too_big_for_this_screen_is_still_shown() -> void:
	GameSettings.window_resolution = "3840x2160"
	Graphics.simulate_screen(Vector2i(1920, 1080))
	var choices := Graphics.resolution_choices()
	assert_eq(choices[-1], ["3840x2160", "3840 × 2160  (bigger than this screen)"])


func test_ratio_names() -> void:
	assert_eq(Graphics.ratio_name(Vector2i(2560, 1440)), "16:9")
	assert_eq(Graphics.ratio_name(Vector2i(1920, 1200)), "16:10")
	assert_eq(Graphics.ratio_name(Vector2i(3440, 1440)), "21:9")
	assert_eq(Graphics.ratio_name(Vector2i(1024, 768)), "4:3")
	assert_eq(Graphics.ratio_name(Vector2i(1280, 1024)), "1.25:1", "not a common one")


func test_native_aspect_is_the_screens_shape() -> void:
	Graphics.simulate_screen(Vector2i(3440, 1440))
	var choices := Graphics.aspect_choices()
	assert_eq(choices[1], [Graphics.NATIVE, "Native  (21:9)"])
	GameSettings.aspect_ratio = Graphics.NATIVE
	assert_eq(get_window().content_scale_aspect, Window.CONTENT_SCALE_ASPECT_KEEP)
	assert_eq(get_window().content_scale_size, Vector2i(1720, 720), "the screen's shape, design height")


# --- Aspect ratios -----------------------------------------------------------------------

func test_fill_is_the_default() -> void:
	assert_eq(GameSettings.aspect_ratio, Graphics.FILL)
	assert_eq(get_window().content_scale_aspect, Window.CONTENT_SCALE_ASPECT_EXPAND)
	assert_eq(get_window().content_scale_size, Graphics.DESIGN_SIZE)


func test_fixed_aspect_keeps_the_picture_that_shape() -> void:
	GameSettings.aspect_ratio = "4:3"
	assert_eq(get_window().content_scale_aspect, Window.CONTENT_SCALE_ASPECT_KEEP, "black bars where needed")
	assert_eq(get_window().content_scale_size, Vector2i(1280, 960), "taller, never narrower than the design")
	GameSettings.aspect_ratio = "21:9"
	assert_eq(get_window().content_scale_size, Vector2i(1707, 720), "wider, never shorter")


# --- Saved settings ------------------------------------------------------------------------

func test_old_saved_positions_are_converted() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(GameSettings.SECTION, "window_resolution", 8)  # was 1920 x 1080
	cfg.set_value(GameSettings.SECTION, "aspect_ratio", 1)  # was 16:9
	cfg.save(TMP_PATH)
	GameSettings.load_settings(TMP_PATH)
	assert_eq(GameSettings.window_resolution, "1920x1080")
	assert_eq(GameSettings.aspect_ratio, "16:9")


# --- Keep or revert --------------------------------------------------------------------------

func _open_display_tab() -> Control:
	SceneRouter._settings_request = { "menu": SettingsCatalog.USER, "return_to": SceneRouter.MAIN_MENU }
	var screen: Control = add_temp(SettingsScene.instantiate())
	screen.show_tab(2)  # Display
	return screen


func _pick(screen: Control, key: String, value: Variant) -> void:
	var dropdown: OptionButton = screen.get_option(key)
	for i in dropdown.item_count:
		var choice_value: Variant = _value_at(key, i)
		var same_value: bool = typeof(choice_value) == typeof(value) and choice_value == value
		if same_value or dropdown.get_item_text(i).begins_with(str(value)):
			dropdown.select(i)
			dropdown.item_selected.emit(i)
			return
	fail("no %s choice %s" % [key, value])


func _value_at(key: String, index: int) -> Variant:
	for tab: Dictionary in SettingsCatalog.tabs(SettingsCatalog.USER):
		for section: Dictionary in tab["sections"]:
			for item: Dictionary in section["items"]:
				if item["key"] == key:
					return SettingsCatalog.choices_for(item)[index][0]
	return null


func test_dropdowns_show_the_detected_choices() -> void:
	var screen := _open_display_tab()
	var resolution: OptionButton = screen.get_option("window_resolution")
	assert_eq(resolution.get_item_text(0), "Native  (2560 × 1440)")
	assert_eq(resolution.selected, 0)
	var aspect: OptionButton = screen.get_option("aspect_ratio")
	assert_eq(aspect.get_item_text(1), "Native  (16:9)")


func test_display_change_reverts_unless_kept() -> void:
	var screen := _open_display_tab()
	screen.revert_seconds = 1
	_pick(screen, "aspect_ratio", "4:3")
	assert_eq(GameSettings.aspect_ratio, "4:3", "tried right away")
	assert_not_null(screen.get_node_or_null("KeepGraphicsDialog"), "asks")
	await wait_seconds(1.3)
	assert_eq(GameSettings.aspect_ratio, Graphics.FILL, "no answer: back to the old one")
	assert_eq(get_window().content_scale_aspect, Window.CONTENT_SCALE_ASPECT_EXPAND)


func test_keep_keeps_the_new_display_settings() -> void:
	var screen := _open_display_tab()
	screen.revert_seconds = 1
	_pick(screen, "aspect_ratio", "16:10")
	var dialog: ConfirmationDialog = screen.get_node("KeepGraphicsDialog")
	dialog.get_ok_button().pressed.emit()
	await wait_seconds(1.3)
	assert_eq(GameSettings.aspect_ratio, "16:10", "kept")


func test_revert_button_goes_back_at_once() -> void:
	var screen := _open_display_tab()
	_pick(screen, "window_mode", "Fullscreen")
	var dialog: ConfirmationDialog = screen.get_node("KeepGraphicsDialog")
	dialog.get_cancel_button().pressed.emit()
	assert_eq(GameSettings.window_mode, Graphics.WindowMode.WINDOWED)


func test_other_settings_dont_ask() -> void:
	var screen := _open_display_tab()
	_pick(screen, "player_hud_position", "Screen corners")
	assert_null(screen.get_node_or_null("KeepGraphicsDialog"))
