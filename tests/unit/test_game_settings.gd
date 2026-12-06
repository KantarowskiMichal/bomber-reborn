extends TestCase

const GameSettingsScript := preload("res://autoload/game_settings.gd")
const TMP_PATH := "user://test_tmp_settings.cfg"

var settings: Node


func before_each() -> void:
	# A fresh instance (not added to the tree, so _ready doesn't load the real file).
	settings = GameSettingsScript.new()


func after_each() -> void:
	settings.free()
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(TMP_PATH)


func test_vars_start_at_defaults() -> void:
	for key: String in GameSettingsScript.DEFAULTS:
		assert_eq(settings.get(key), GameSettingsScript.DEFAULTS[key], key)


func test_default_rules_are_classic() -> void:
	assert_eq(settings.starting_max_bombs, 1)
	assert_eq(settings.starting_bomb_range, 1)
	assert_false(settings.starting_has_kick)
	assert_false(settings.starting_has_throw)
	assert_eq(settings.movement_mode, GameSettingsScript.MovementMode.FREE)


func test_reset_keeps_volumes_and_level() -> void:
	settings.master_volume = 30
	settings.music_volume = 0
	settings.custom_level_path = "res://levels/classic.json"
	settings.bomb_fuse_time = 4.0
	settings.reset_to_defaults()
	assert_eq(settings.master_volume, 30)
	assert_eq(settings.music_volume, 0)
	assert_eq(settings.custom_level_path, "res://levels/classic.json")
	assert_eq(settings.bomb_fuse_time, GameSettingsScript.DEFAULTS["bomb_fuse_time"])


func test_save_and_load_round_trip() -> void:
	settings.bomb_fuse_time = 3.5
	settings.starting_has_kick = true
	settings.custom_level_path = "res://levels/classic.json"
	assert_eq(settings.save_settings(TMP_PATH), OK)

	var loaded: Node = GameSettingsScript.new()
	loaded.load_settings(TMP_PATH)
	assert_almost_eq(loaded.bomb_fuse_time, 3.5)
	assert_true(loaded.starting_has_kick)
	assert_eq(loaded.custom_level_path, "res://levels/classic.json")
	loaded.free()


func test_loading_missing_file_keeps_defaults() -> void:
	settings.load_settings("user://definitely_missing.cfg")
	assert_almost_eq(settings.bomb_fuse_time, GameSettingsScript.DEFAULTS["bomb_fuse_time"])


func test_reset_restores_defaults_but_keeps_selected_level() -> void:
	settings.bomb_fuse_time = 4.0
	settings.custom_level_path = "user://levels/mine.json"
	settings.reset_to_defaults()
	assert_almost_eq(settings.bomb_fuse_time, GameSettingsScript.DEFAULTS["bomb_fuse_time"])
	assert_eq(settings.custom_level_path, "user://levels/mine.json")


func test_reads_legacy_upper_case_keys() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "BOMB_FUSE_TIME", 2.5)
	cfg.set_value("settings", "STARTING_MAX_BOMBS", 3)
	cfg.set_value("state", "CUSTOM_LEVEL_PATH", "res://levels/frost_garden.json")
	cfg.save(TMP_PATH)

	settings.load_settings(TMP_PATH)
	assert_almost_eq(settings.bomb_fuse_time, 2.5)
	assert_eq(settings.starting_max_bombs, 3)
	assert_eq(settings.custom_level_path, "res://levels/frost_garden.json")


func test_old_step_time_becomes_speed() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(GameSettingsScript.SECTION, "player_move_cooldown", 0.25)
	cfg.save(TMP_PATH)
	settings.load_settings(TMP_PATH)
	assert_almost_eq(settings.player_speed, 4.0)


func test_legacy_upper_case_step_time_becomes_speed() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "PLAYER_MOVE_COOLDOWN", 0.5)
	cfg.save(TMP_PATH)
	settings.load_settings(TMP_PATH)
	assert_almost_eq(settings.player_speed, 2.0)


func test_saved_speed_wins_over_old_step_time() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(GameSettingsScript.SECTION, "player_speed", 6.0)
	cfg.set_value(GameSettingsScript.SECTION, "player_move_cooldown", 0.25)
	cfg.save(TMP_PATH)
	settings.load_settings(TMP_PATH)
	assert_almost_eq(settings.player_speed, 6.0)
