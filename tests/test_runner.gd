extends Node
## Finds and runs every test in res://tests/unit, prints a report and quits
## with exit code 0 (all passed) or 1 (something failed).
##
## Run from the project folder:
##   godot --headless --path . res://tests/test_runner.tscn
##   godot --headless --path . res://tests/test_runner.tscn -- arena   (only files containing "arena")
## or simply: ./tests/run_tests.sh [filter...] (several: files containing any of them)
##
## Each test starts from default settings and no match; nothing is written to
## your real settings file.

const TEST_DIR := "res://tests/unit"

var _passed := 0
var _failed := 0


func _ready() -> void:
	Log.level = Log.Level.ERROR  # keep the report readable
	await get_tree().process_frame  # (the tree is set up: tests can add nodes anywhere, e.g. a GameServer)
	for file_name in _find_test_files(OS.get_cmdline_user_args()):
		await _run_suite(TEST_DIR.path_join(file_name))

	print("\n%d tests: %d passed, %d failed" % [_passed + _failed, _passed, _failed])
	Audio.quit_game(1 if _failed > 0 else 0)


func _find_test_files(filters: PackedStringArray) -> Array[String]:
	var files: Array[String] = []
	for file_name in DirAccess.get_files_at(TEST_DIR):
		if file_name.begins_with("test_") and file_name.ends_with(".gd") \
				and (filters.is_empty() or Array(filters).any(func(filter: String) -> bool: return filter in file_name)):
			files.append(file_name)
	files.sort()
	return files


func _run_suite(path: String) -> void:
	var suite: TestCase = load(path).new()
	suite.name = path.get_file().get_basename()
	add_child(suite)
	print("\n%s" % path.get_file())

	for method in suite.get_method_list():
		var test_name: String = method["name"]
		if not test_name.begins_with("test_"):
			continue
		_reset_global_state()
		suite._begin_test()
		suite.before_each()
		await suite.call(test_name)
		suite.after_each()
		var failures := suite._end_test()

		if failures.is_empty():
			_passed += 1
			print("  ✓ %s" % test_name)
		else:
			_failed += 1
			print("  ✗ %s" % test_name)
			for failure in failures:
				print("      %s" % failure)

	suite.free()


func _reset_global_state() -> void:
	GameSettings.save_to_user_file = false
	Lobby.save_to_user_file = false
	Characters.save_to_user_file = false
	Controls.save_to_user_file = false
	get_tree().paused = false
	GameSettings.reset_to_defaults()
	GameSettings.custom_level_path = ""
	# (kept by a reset, like the player's own picks would be)
	GameSettings.match_levels = []
	GameSettings.match_wins = GameSettings.DEFAULTS.match_wins
	GameSettings.match_shuffle = false
	GameSettings.debug_bomb_cells = false
	GameSettings.debug_invincible = false
	GameSettings.debug_show_fps = false
	GameSettings.debug_show_net = false
	GameSettings.language = GameSettings.Language.ENGLISH  # (the tests check the English text)
	MatchState.end()
	Controls.simulate_joypads([])  # no controllers, whatever is plugged in
	Platform.simulated = false  # a computer (Platform.has_touchscreen: none, headless)
	Controls.reset_profiles()  # the built-in controls, not the player's own
	Characters.characters.clear()
	Lobby.reset_to_default()
	Powerup.on_extra_large_level = false
