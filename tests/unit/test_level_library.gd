extends TestCase

const TMP_DIR := "user://test_tmp_level_library"


func before_each() -> void:
	LevelLibrary.ensure_user_dir(TMP_DIR)


func after_each() -> void:
	if not DirAccess.dir_exists_absolute(TMP_DIR):
		return
	for file_name in DirAccess.get_files_at(TMP_DIR):
		DirAccess.remove_absolute(TMP_DIR.path_join(file_name))
	DirAccess.remove_absolute(TMP_DIR)


func _touch(file_name: String) -> void:
	FileAccess.open(TMP_DIR.path_join(file_name), FileAccess.WRITE).store_string("{}")


func test_sanitize_name() -> void:
	assert_eq(LevelLibrary.sanitize_name("  My Level "), "My_Level")
	assert_eq(LevelLibrary.sanitize_name("a/b"), "a_b")


func test_user_level_path() -> void:
	assert_eq(LevelLibrary.user_level_path("My Level", TMP_DIR), TMP_DIR + "/My_Level.json")


func test_list_user_levels_returns_sorted_json_files() -> void:
	_touch("zeta.json")
	_touch("alpha.json")
	_touch("notes.txt")
	var levels := LevelLibrary.list_user_levels(TMP_DIR)
	assert_eq(levels.size(), 2)
	assert_eq(levels[0]["name"], "alpha")
	assert_eq(levels[1]["name"], "zeta")
	assert_eq(levels[0]["path"], TMP_DIR + "/alpha.json")


func test_list_user_levels_of_missing_dir_is_empty() -> void:
	assert_eq(LevelLibrary.list_user_levels("user://no_such_dir_here").size(), 0)


func test_display_name() -> void:
	assert_eq(LevelLibrary.display_name("res://levels/classic.json"), "Classic")
	assert_eq(LevelLibrary.display_name("user://levels/my_map.json"), "my_map")


func test_is_user_level() -> void:
	assert_true(LevelLibrary.is_user_level("user://levels/a.json"))
	assert_false(LevelLibrary.is_user_level("res://levels/classic.json"))


func test_delete_level() -> void:
	_touch("gone.json")
	assert_eq(LevelLibrary.delete_level(TMP_DIR.path_join("gone.json")), OK)
	assert_eq(LevelLibrary.list_user_levels(TMP_DIR).size(), 0)


func test_presets_exist_on_disk() -> void:
	for preset in LevelLibrary.PRESETS:
		assert_true(FileAccess.file_exists(preset["path"]), preset["path"])


func test_every_built_in_level_loads_and_has_crates() -> void:
	for entry in LevelLibrary.PRESETS:
		var level := LevelData.load_file(entry["path"])
		assert_not_null(level, "%s loads" % entry["name"])
		if not level:
			continue
		var crates := 0
		for x in level.width:
			for y in level.height:
				if level.get_tile(Vector2i(x, y)) == LevelData.Tile.SOFT_BLOCK:
					crates += 1
		assert_true(crates >= 12, "%s has crates for power-ups" % entry["name"])
		assert_has([4, 6, 8], level.get_spawn_points().size(), "%s spawns" % entry["name"])


func test_some_built_in_levels_fit_eight() -> void:
	var eight := LevelLibrary.PRESETS.filter(func(entry: Dictionary) -> bool:
		return LevelLibrary.player_capacity(entry["path"]) >= 8)
	assert_true(eight.size() >= 40)


func test_some_long_built_in_levels_fit_six() -> void:
	var six := LevelLibrary.PRESETS.filter(func(entry: Dictionary) -> bool:
		return LevelLibrary.player_capacity(entry["path"]) == 6)
	assert_true(six.size() >= 6)
