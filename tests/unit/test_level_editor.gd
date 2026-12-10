extends TestCase
## Big levels: the editor allows them and zooms its grid out to fit; the
## game zooms its camera out to show the whole arena.

const EditorScene := preload("res://ui/level_editor/level_editor.tscn")
const GameScene := preload("res://game/game.tscn")
const TMP_LEVEL := "user://test_tmp_big_level.json"


func after_each() -> void:
	if FileAccess.file_exists(TMP_LEVEL):
		DirAccess.remove_absolute(TMP_LEVEL)


func test_cells_shrink_to_fit_the_level() -> void:
	var room := Vector2(801, 601)
	assert_eq(LevelCanvas.fitting_cell_size(Vector2i(13, 11), room), LevelCanvas.MAX_CELL_SIZE, "small: full size")
	assert_eq(LevelCanvas.fitting_cell_size(Vector2i(99, 75), room), 8, "big: 8 px cells fit 99 x 75")
	assert_eq(LevelCanvas.fitting_cell_size(Vector2i(99, 99), Vector2(201, 201)), LevelCanvas.MIN_CELL_SIZE,
		"never smaller than the minimum (then it scrolls)")


func test_editor_takes_big_sizes_and_fits_them() -> void:
	var editor: Control = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	editor._width_spin.value = 99
	editor._height_spin.value = 99
	assert_eq(int(editor._width_spin.value), 99, "99 wide is allowed")
	editor._on_apply_size()
	await get_tree().process_frame
	assert_eq(editor._level.width, 99)
	assert_eq(editor._level.height, 99)
	var canvas: LevelCanvas = editor._canvas
	var room: Vector2 = editor._canvas_scroll.size
	assert_true(canvas.cell_size < LevelCanvas.MAX_CELL_SIZE, "zoomed out")
	if canvas.cell_size > LevelCanvas.MIN_CELL_SIZE:
		assert_true(canvas.custom_minimum_size.x <= room.x and canvas.custom_minimum_size.y <= room.y,
			"the whole level fits: %s in %s" % [canvas.custom_minimum_size, room])


func test_painting_hits_the_right_cell_when_zoomed_out() -> void:
	var editor: Control = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	editor._set_level(LevelData.new(61, 61))
	await get_tree().process_frame
	var canvas: LevelCanvas = editor._canvas
	var size := canvas.cell_size
	assert_eq(canvas.cell_at(Vector2(size * 10 + 1, size * 20 + 1)), Vector2i(10, 20))


func test_game_zooms_out_to_show_a_big_level() -> void:
	var level := LevelData.new(61, 41)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.SPAWN_1)
	level.set_tile(Vector2i(59, 39), LevelData.Tile.SPAWN_2)
	assert_eq(level.save_file(TMP_LEVEL), OK)
	GameSettings.custom_level_path = TMP_LEVEL
	var game: Game = add_temp(GameScene.instantiate())
	var camera: Camera2D = game.get_node("Camera2D")
	var view: Vector2 = game.get_viewport_rect().size
	var shown := view / camera.zoom
	var arena: Vector2 = game.get_node("Arena").get_pixel_size()
	assert_true(camera.zoom.x < 1.0, "zoomed out")
	assert_true(shown.x >= arena.x - 0.5 and shown.y >= arena.y - 0.5, "the whole arena is on screen")
	assert_eq(camera.position, arena * 0.5, "centered")


func test_any_size_works_not_just_odd() -> void:
	var editor: Control = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	editor._width_spin.value = 14
	editor._height_spin.value = 12
	assert_eq(int(editor._width_spin.value), 14, "even width kept")
	editor._on_apply_size()
	assert_eq(editor._level.width, 14)
	assert_eq(editor._level.height, 12)


func test_game_runs_an_even_sized_level() -> void:
	var level := LevelData.new(14, 12)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.SPAWN_1)
	level.set_tile(Vector2i(12, 10), LevelData.Tile.SPAWN_2)
	assert_eq(level.save_file(TMP_LEVEL), OK)
	GameSettings.custom_level_path = TMP_LEVEL
	var game: Game = add_temp(GameScene.instantiate())
	var arena: Arena = game.get_node("Arena")
	assert_eq(Vector2i(arena.width, arena.height), Vector2i(14, 12))
	assert_has([Vector2i(1, 1), Vector2i(12, 10)], game.players[1].grid_pos, "on one of the spawn points")


func test_the_editor_fits_a_720_high_screen() -> void:
	var viewport: SubViewport = add_temp(SubViewport.new())
	viewport.size = Vector2i(1280, 720)  # the game's base size
	var editor: Control = load("res://ui/level_editor/level_editor.tscn").instantiate()
	viewport.add_child(editor)
	for i in 3:
		await get_tree().process_frame
	var screen := Rect2(0, 0, 1280, 720)
	var header: Control = editor.get_node("Margin/Layout/Header")
	assert_true(screen.encloses(header.get_global_rect()), "the top bar is on screen: %s" % header.get_global_rect())
	var status: Control = editor.get_node("%Status")
	assert_true(screen.encloses(status.get_global_rect()), "and the status line")
	var sidebar: Control = editor.get_node("Margin/Layout/Main/Sidebar")
	assert_true(screen.encloses(sidebar.get_global_rect()), "and the sidebar: %s" % sidebar.get_global_rect())
	var palette: Control = editor.get_node("%Palette")
	assert_true(palette.size.y >= 380.0, "with room for the tiles: %s" % palette.size)
	# The tile grid has several buttons a row.
	var row_y := {}
	for slot: Array in editor._palette_buttons.slice(0, 6):
		row_y[(slot[0] as Control).global_position.y] = true
	assert_true(row_y.size() < 6, "tiles side by side")
