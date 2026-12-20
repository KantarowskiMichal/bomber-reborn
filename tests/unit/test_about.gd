extends TestCase
## What the game must show its players: the Godot license and the notices of
## the third-party parts built into the engine (Licenses), and the privacy
## policy - all on the About screen, off the main menu.

const AboutScene := preload("res://ui/about/about_screen.tscn")
const MainMenuScene := preload("res://ui/main_menu/main_menu.tscn")


func after_each() -> void:
	if Platform.simulated:
		Platform.simulated = false
		Graphics.apply()  # (the window back as it was, for the tests after)


func test_the_engine_license_and_every_notice_are_there() -> void:
	assert_true(Licenses.engine_notice().contains("Permission is hereby granted"), "Godot's MIT license")
	var parts := Licenses.components()
	assert_true(parts.size() > 10)
	assert_true(parts.any(func(part: Dictionary) -> bool: return (part["name"] as String).contains("FreeType")))
	var texts := Licenses.license_texts()
	for part in parts:
		assert_false((part["copyright"] as Array).is_empty(), part["name"])
		# "Expat and Zlib", "Unlicense or MIT-0": each license named has its text.
		for license_name in (part["license"] as String).replace(" or ", " and ").split(" and "):
			assert_true(texts.has(license_name), "%s: %s" % [part["name"], license_name])
	var plain := Licenses.plain_text()
	for license_name: String in texts:
		assert_true(plain.contains("License: " + license_name), license_name)


func test_the_about_screen_shows_the_licenses_and_the_privacy_policy() -> void:
	var about: Control = add_temp(AboutScene.instantiate())
	var shown := ""
	for box in about.find_children("*", "RichTextLabel", true, false):
		shown += (box as RichTextLabel).get_parsed_text() + "\n"
	assert_true(shown.contains("This game uses Godot Engine"))
	assert_true(shown.contains("Permission is hereby granted"))
	assert_true(shown.contains("FreeType"))
	assert_true(shown.contains("Open Font License"), "the default font's")
	assert_true(shown.contains("collects no personal data"), "the policy, from PRIVACY.md")
	assert_false(shown.contains("## "), "its markdown headings shown plainly")


func test_the_privacy_policy_ships_with_every_game_build() -> void:
	assert_true(FileAccess.file_exists("res://PRIVACY.md"))
	var presets := ConfigFile.new()
	assert_eq(presets.load("res://export_presets.cfg"), OK)
	var checked := 0
	for section in presets.get_sections():
		if not section.ends_with(".options") and presets.get_value(section, "dedicated_server", false) == false:
			assert_true((presets.get_value(section, "include_filter", "") as String).contains("PRIVACY.md"),
				presets.get_value(section, "name"))
			checked += 1
	assert_eq(checked, 3, "Linux, Windows and Android")


func test_the_main_menu_opens_about_on_phones_too() -> void:
	var menu: Control = add_temp(MainMenuScene.instantiate())
	assert_true(menu.get_node("%AboutButton").visible)
	_temp_nodes.erase(menu)
	menu.free()
	Platform.simulated = true
	menu = add_temp(MainMenuScene.instantiate())
	assert_true(menu.get_node("%AboutButton").visible)
	Audio.stop_music(false)  # the menu's music - stopped a frame before the end
	await get_tree().process_frame
