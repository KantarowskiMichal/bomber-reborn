extends TestCase

const TMP_DIR := "user://test_tmp_level_data"


func after_each() -> void:
	if not DirAccess.dir_exists_absolute(TMP_DIR):
		return
	for file_name in DirAccess.get_files_at(TMP_DIR):
		DirAccess.remove_absolute(TMP_DIR.path_join(file_name))
	DirAccess.remove_absolute(TMP_DIR)


func test_new_level_is_default_size_and_empty() -> void:
	var level := LevelData.new()
	assert_eq(level.width, 13)
	assert_eq(level.height, 11)
	for x in range(level.width):
		for y in range(level.height):
			assert_eq(level.get_tile(Vector2i(x, y)), LevelData.Tile.EMPTY)


func test_set_and_get_tile() -> void:
	var level := LevelData.new(5, 5)
	level.set_tile(Vector2i(2, 3), LevelData.Tile.ICE)
	assert_eq(level.get_tile(Vector2i(2, 3)), LevelData.Tile.ICE)
	assert_eq(level.layers[LevelData.Layer.FLOOR][2][3], LevelData.Tile.ICE, "layers are stored column-major")


# --- Layers -------------------------------------------------------------------------

func test_each_tile_goes_in_its_layer() -> void:
	assert_eq(LevelData.layer_of(LevelData.Tile.HARD_BLOCK), LevelData.Layer.SOLID)
	assert_eq(LevelData.layer_of(LevelData.Tile.SOFT_BLOCK), LevelData.Layer.SOLID)
	assert_eq(LevelData.layer_of(LevelData.Tile.WARP), LevelData.Layer.SOLID)
	for tile in [LevelData.Tile.ICE, LevelData.Tile.HOLE, LevelData.Tile.CONVEYOR_UP, LevelData.Tile.LAUNCHER,
			LevelData.Tile.TELEPORTER, LevelData.Tile.STICKY, LevelData.Tile.ARROW_LEFT, LevelData.Tile.SPAWN_3]:
		assert_eq(LevelData.layer_of(tile), LevelData.Layer.FLOOR, str(tile))
	assert_eq(LevelData.layer_of(LevelData.Tile.SPEED_MIST), LevelData.Layer.EFFECT)
	assert_eq(LevelData.layer_of(LevelData.Tile.POISON_MIST), LevelData.Layer.EFFECT)


func test_a_cell_holds_one_tile_per_layer() -> void:
	var level := LevelData.new(5, 5)
	var cell := Vector2i(2, 2)
	level.set_tile(cell, LevelData.Tile.ICE)
	level.set_tile(cell, LevelData.Tile.SOFT_BLOCK)
	level.set_tile(cell, LevelData.Tile.POISON_MIST)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.ICE)
	assert_eq(level.get_tile(cell, LevelData.Layer.SOLID), LevelData.Tile.SOFT_BLOCK)
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.POISON_MIST)
	assert_eq(level.get_tile(cell), LevelData.Tile.POISON_MIST, "without a layer: the one on top")
	level.set_tile(cell, LevelData.Tile.SPEED_MIST)
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.SPEED_MIST, "replaces its own layer")
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.ICE, "the others stay")
	level.clear_layer(cell, LevelData.Layer.SOLID)
	assert_eq(level.get_tile(cell, LevelData.Layer.SOLID), LevelData.Tile.EMPTY)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.ICE)
	level.set_tile(cell, LevelData.Tile.EMPTY)
	for layer in LevelData.Layer.size():
		assert_eq(level.get_tile(cell, layer), LevelData.Tile.EMPTY, "EMPTY clears the whole cell")


func test_a_hole_takes_the_whole_cell() -> void:
	var level := LevelData.new(5, 5)
	var cell := Vector2i(2, 2)
	level.set_tile(cell, LevelData.Tile.ICE)
	level.set_tile(cell, LevelData.Tile.SOFT_BLOCK)
	level.set_tile(cell, LevelData.Tile.SPEED_MIST)
	level.set_tile(cell, LevelData.Tile.HOLE)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.HOLE)
	assert_eq(level.get_tile(cell, LevelData.Layer.SOLID), LevelData.Tile.EMPTY, "nothing stands on it")
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.EMPTY, "no mist over it")
	level.set_tile(cell, LevelData.Tile.POISON_MIST)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.EMPTY, "mist put there takes the hole out")
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.POISON_MIST)


func test_nothing_stands_on_a_belt_but_mist_hangs_over_it() -> void:
	var level := LevelData.new(5, 5)
	var cell := Vector2i(2, 2)
	level.set_tile(cell, LevelData.Tile.SOFT_BLOCK)
	level.set_tile(cell, LevelData.Tile.CONVEYOR_UP)
	assert_eq(level.get_tile(cell, LevelData.Layer.SOLID), LevelData.Tile.EMPTY, "the belt took the crate out")
	level.set_tile(cell, LevelData.Tile.POISON_MIST)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.CONVEYOR_UP, "mist goes over a belt")
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.POISON_MIST)
	level.set_tile(cell, LevelData.Tile.HARD_BLOCK)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.EMPTY, "a wall put there takes the belt out")
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.POISON_MIST, "the mist stays")
	level.set_tile(cell, LevelData.Tile.CONVEYOR_DOWN)
	level.clear_layer(cell, LevelData.Layer.SOLID)
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.EMPTY, "clearing what stands there clears the belt")


func test_overlapping_tiles_in_a_file_cant_both_stay() -> void:
	var level := LevelData.from_dict({ "width": 1, "height": 1, "solid": [[2]], "floor": [[5]], "effect": [[28]] })
	assert_eq(level.get_tile(Vector2i.ZERO, LevelData.Layer.FLOOR), LevelData.Tile.CONVEYOR_UP, "the floor wins")
	assert_eq(level.get_tile(Vector2i.ZERO, LevelData.Layer.SOLID), LevelData.Tile.EMPTY)
	assert_eq(level.get_tile(Vector2i.ZERO, LevelData.Layer.EFFECT), LevelData.Tile.SPEED_MIST)


func test_layers_survive_saving_and_resizing() -> void:
	var level := LevelData.new(5, 5)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.ICE)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.HARD_BLOCK)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.SPEED_MIST)
	var copy := LevelData.from_json(level.to_json())
	for layer in LevelData.Layer.size():
		assert_eq(copy.get_tile(Vector2i(1, 1), layer), level.get_tile(Vector2i(1, 1), layer))
	var bigger := level.resized(6, 6)
	assert_eq(bigger.get_tile(Vector2i(1, 1), LevelData.Layer.EFFECT), LevelData.Tile.SPEED_MIST)


func test_old_single_layer_files_still_load() -> void:
	var level := LevelData.from_dict({ "width": 2, "height": 2, "tiles": [[1, 4], [9, 2]] })
	assert_eq(level.get_tile(Vector2i(0, 0), LevelData.Layer.SOLID), LevelData.Tile.HARD_BLOCK)
	assert_eq(level.get_tile(Vector2i(0, 1), LevelData.Layer.FLOOR), LevelData.Tile.ICE)
	assert_eq(level.get_tile(Vector2i(1, 0), LevelData.Layer.FLOOR), LevelData.Tile.SPAWN_1)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.SOLID), LevelData.Tile.SOFT_BLOCK)
	assert_eq(level.get_spawn_points(), { 0: Vector2i(1, 0) })


func test_out_of_bounds_access_is_safe() -> void:
	var level := LevelData.new(5, 5)
	level.set_tile(Vector2i(-1, 0), LevelData.Tile.HARD_BLOCK)
	level.set_tile(Vector2i(5, 5), LevelData.Tile.HARD_BLOCK)
	assert_eq(level.get_tile(Vector2i(99, 99)), LevelData.Tile.EMPTY)
	assert_false(level.is_in_bounds(Vector2i(5, 0)))
	assert_true(level.is_in_bounds(Vector2i(4, 4)))


func test_paint_keeps_spawns_unique() -> void:
	var level := LevelData.new(5, 5)
	level.paint(Vector2i(1, 1), LevelData.Tile.SPAWN_1)
	level.paint(Vector2i(3, 3), LevelData.Tile.SPAWN_1)
	assert_eq(level.get_tile(Vector2i(1, 1)), LevelData.Tile.EMPTY, "old spawn removed")
	assert_eq(level.get_tile(Vector2i(3, 3)), LevelData.Tile.SPAWN_1)


func test_paint_allows_repeated_normal_tiles() -> void:
	var level := LevelData.new(5, 5)
	level.paint(Vector2i(1, 1), LevelData.Tile.SOFT_BLOCK)
	level.paint(Vector2i(2, 1), LevelData.Tile.SOFT_BLOCK)
	assert_eq(level.get_tile(Vector2i(1, 1)), LevelData.Tile.SOFT_BLOCK)
	assert_eq(level.get_tile(Vector2i(2, 1)), LevelData.Tile.SOFT_BLOCK)


func test_resized_keeps_overlapping_tiles() -> void:
	var level := LevelData.new(5, 5)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.HOLE)
	level.set_tile(Vector2i(4, 4), LevelData.Tile.HOLE)
	var bigger := level.resized(7, 7)
	assert_eq(bigger.width, 7)
	assert_eq(bigger.get_tile(Vector2i(1, 1)), LevelData.Tile.HOLE)
	assert_eq(bigger.get_tile(Vector2i(6, 6)), LevelData.Tile.EMPTY)
	var smaller := level.resized(3, 3)
	assert_eq(smaller.get_tile(Vector2i(1, 1)), LevelData.Tile.HOLE)
	assert_eq(level.width, 5, "original is not modified")


func test_get_spawn_points() -> void:
	var level := level_from_rows(["1..", "...", "..2"])
	assert_eq(level.get_spawn_points(), { 0: Vector2i(0, 0), 1: Vector2i(2, 2) })


func test_tile_classification() -> void:
	assert_true(LevelData.is_spawn(LevelData.Tile.SPAWN_3))
	assert_false(LevelData.is_spawn(LevelData.Tile.ICE))
	assert_true(LevelData.is_conveyor(LevelData.Tile.CONVEYOR_LEFT))
	assert_false(LevelData.is_conveyor(LevelData.Tile.HOLE))
	assert_eq(LevelData.spawn_index(LevelData.Tile.SPAWN_1), 0)
	assert_eq(LevelData.spawn_index(LevelData.Tile.SPAWN_4), 3)


func test_dict_round_trip() -> void:
	var level := level_from_rows(["#s.", "o1>", "i.#"])
	var copy := LevelData.from_dict(level.to_dict())
	assert_eq(copy.width, 3)
	assert_eq(copy.height, 3)
	assert_eq(copy.to_dict(), level.to_dict())


func test_json_round_trip() -> void:
	var level := level_from_rows(["#s.", "o1>"])
	var copy := LevelData.from_json(level.to_json())
	assert_not_null(copy)
	assert_eq(copy.to_dict(), level.to_dict())


func test_from_dict_fills_missing_data() -> void:
	var level := LevelData.from_dict({ "tiles": [[1, 1]] })
	assert_eq(level.width, LevelData.DEFAULT_WIDTH)
	assert_eq(level.height, LevelData.DEFAULT_HEIGHT)
	assert_eq(level.get_tile(Vector2i(0, 1)), LevelData.Tile.HARD_BLOCK)
	assert_eq(level.get_tile(Vector2i(0, 2)), LevelData.Tile.EMPTY, "short column padded")
	assert_eq(level.get_tile(Vector2i(1, 0)), LevelData.Tile.EMPTY, "missing column padded")


func test_from_json_rejects_invalid_input() -> void:
	assert_null(LevelData.from_json("not json"))
	assert_null(LevelData.from_json("[1, 2, 3]"))


func test_save_and_load_file() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	var path := TMP_DIR.path_join("level.json")
	var level := level_from_rows(["#####", "#1.2#", "#####"])
	assert_eq(level.save_file(path), OK)
	var loaded := LevelData.load_file(path)
	assert_not_null(loaded)
	assert_eq(loaded.to_dict(), level.to_dict())


func test_load_missing_file_returns_null() -> void:
	assert_null(LevelData.load_file("user://does/not/exist.json"))


func test_presets_are_valid() -> void:
	for preset in LevelLibrary.PRESETS:
		var level := LevelData.load_file(preset["path"])
		assert_not_null(level, preset["name"])
		if level == null:
			continue
		var most := 60 if level.extra_large else 25  # (extra large: the camera follows)
		assert_true(level.width >= 9 and level.width <= most and level.height >= 9 and level.height <= most,
			"%s is a sensible size" % preset["name"])
		var spawns := level.get_spawn_points()
		assert_true(spawns.has(0) and spawns.has(1), "%s has spawns for both players" % preset["name"])
		for x in range(level.width):
			assert_eq(level.get_tile(Vector2i(x, 0)), LevelData.Tile.HARD_BLOCK, "%s top border" % preset["name"])


func test_spawns_for_players_five_to_eight() -> void:
	assert_true(LevelData.is_spawn(LevelData.Tile.SPAWN_8))
	assert_eq(LevelData.spawn_index(LevelData.Tile.SPAWN_5), 4)
	assert_eq(LevelData.spawn_index(LevelData.Tile.SPAWN_8), 7)
	var level := LevelData.new(5, 5)
	level.paint(Vector2i(1, 1), LevelData.Tile.SPAWN_7)
	level.paint(Vector2i(3, 3), LevelData.Tile.SPAWN_7)
	assert_eq(level.get_spawn_points(), { 6: Vector2i(3, 3) }, "unique like the others")
	var copy := LevelData.from_json(level.to_json())
	assert_eq(copy.get_tile(Vector2i(3, 3)), LevelData.Tile.SPAWN_7, "saved and loaded")
