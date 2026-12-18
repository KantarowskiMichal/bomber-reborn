extends TestCase
## Launcher landing zones (LevelData.launch_zones): a launcher with an id
## lobs only into the zone with that id (none: anywhere, as ever), zones can
## overlap - and a lobbed bomb keeps its landing cell to itself.

const ArenaScene := preload("res://game/arena/arena.tscn")
const EditorScene := preload("res://ui/level_editor/level_editor.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.bomb_fuse_time = 10.0


func _until(condition: Callable, seconds := 2.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func _build(level: LevelData) -> Arena:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	return arena


## Two launchers (ids 1 and 2) in a 9 x 4 room.
func _level() -> LevelData:
	var level := level_from_rows(["#########", "#L.....L#", "#.......#", "#########"])
	level.set_config(Vector2i(7, 1), LevelData.Layer.FLOOR, { "id": 2 })
	return level


# --- The level ----------------------------------------------------------------------------

func test_a_launcher_has_an_id() -> void:
	var level := _level()
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), { "id": 1, "channel": 0, "invert": false }, "1 by default")
	assert_eq(level.get_config(Vector2i(7, 1), LevelData.Layer.FLOOR), { "id": 2, "channel": 0, "invert": false })


func test_zones_overlap_and_are_saved() -> void:
	var level := _level()
	level.set_launch_zone(Vector2i(3, 2), 2)
	level.set_launch_zone(Vector2i(3, 2), 1)
	level.set_launch_zone(Vector2i(3, 2), 1)
	assert_eq(level.get_launch_zones(Vector2i(3, 2)), [1, 2], "both, once each")
	var loaded := LevelData.from_json(level.to_json())
	assert_eq(loaded.get_launch_zones(Vector2i(3, 2)), [1, 2])
	assert_eq(loaded.get_config(Vector2i(7, 1), LevelData.Layer.FLOOR), { "id": 2, "channel": 0, "invert": false })
	assert_eq(loaded.launch_zone_cells(2), [Vector2i(3, 2)] as Array[Vector2i])
	level.set_launch_zone(Vector2i(3, 2), 1, false)
	assert_eq(level.get_launch_zones(Vector2i(3, 2)), [2])
	assert_false(LevelData.new(5, 5).to_dict().has("launch_zones"), "only written when there are some")


func test_zones_go_with_their_cell() -> void:
	var level := _level()
	level.set_launch_zone(Vector2i(2, 2), 1)
	level.set_cell(Vector2i(5, 2), level.get_cell(Vector2i(2, 2)))
	assert_eq(level.get_launch_zones(Vector2i(5, 2)), [1], "copied")
	assert_eq(level.resized(4, 4).get_launch_zones(Vector2i(2, 2)), [1], "resized")
	level.set_tile(Vector2i(2, 2), LevelData.Tile.EMPTY)
	assert_eq(level.get_launch_zones(Vector2i(2, 2)), [], "a cleared cell has none")


# --- In the game ---------------------------------------------------------------------------

func test_without_a_zone_a_launcher_lobs_anywhere() -> void:
	_build(_level())
	assert_eq(arena.launch_targets(Vector2i(1, 1)).size(), 13, "every free tile but its own (the other launcher too)")


func test_a_launcher_lobs_only_into_its_zone() -> void:
	var level := _level()
	for cell in [Vector2i(3, 2), Vector2i(4, 2), Vector2i(0, 0)]:  # (0, 0): a wall - skipped
		level.set_launch_zone(cell, 1)
	level.set_launch_zone(Vector2i(6, 2), 2)
	level.set_launch_zone(Vector2i(4, 2), 2)
	_build(level)
	var ones := arena.launch_targets(Vector2i(1, 1))
	ones.sort()
	assert_eq(ones, [Vector2i(3, 2), Vector2i(4, 2)] as Array[Vector2i])
	var twos := arena.launch_targets(Vector2i(7, 1))
	twos.sort()
	assert_eq(twos, [Vector2i(4, 2), Vector2i(6, 2)] as Array[Vector2i], "overlapping at (4, 2)")


func test_a_bomb_lands_in_the_zone() -> void:
	var level := _level()
	level.set_launch_zone(Vector2i(5, 2), 1)
	_build(level)
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	assert_true(await _until(func() -> bool: return bomb.is_lobbed))
	assert_true(await _until(func() -> bool: return arena.bombs.get(Vector2i(5, 2)) == bomb, 3.0))


func test_a_lobbed_bombs_landing_cell_is_kept_for_it() -> void:
	var level := _level()
	level.set_launch_zone(Vector2i(4, 2), 1)
	level.set_launch_zone(Vector2i(4, 2), 2)
	_build(level)
	var first := arena.place_bomb(Vector2i(1, 1), 1)
	assert_true(await _until(func() -> bool: return first.is_lobbed))
	assert_eq(arena.launch_targets(Vector2i(7, 1)), [] as Array[Vector2i], "taken while it's in the air")
	var second := arena.place_bomb(Vector2i(7, 1), 2)
	await wait_seconds(0.2)
	assert_false(second.is_lobbed, "nowhere to go: it waits in its launcher")
	assert_true(await _until(func() -> bool: return arena.bombs.get(Vector2i(4, 2)) == first, 3.0))
	assert_false(arena._lob_landings.has(Vector2i(4, 2)), "free again once it's down")


func test_a_bomb_gone_in_the_air_frees_its_landing_cell() -> void:
	_build(_level())
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	assert_true(await _until(func() -> bool: return bomb.is_lobbed))
	assert_eq(arena._lob_landings.size(), 1)
	bomb.free()
	assert_true(arena._lob_landings.is_empty())


# --- In the editor -------------------------------------------------------------------------

var editor: Control


func _open() -> LevelData:
	editor = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	editor._set_level(LevelData.new(9, 7))
	return editor._level


func _click(cell: Vector2i, button := MOUSE_BUTTON_LEFT) -> void:
	editor._on_cell_pressed(cell, button, false)
	editor._on_released(button)


func test_painting_a_landing_zone() -> void:
	var level: LevelData = await _open()
	editor._select_brush(editor.LAUNCH_ZONE, { "id": 3 })
	assert_eq(editor._canvas.shown_zone_id, 3, "its zone shows")
	_click(Vector2i(2, 2))
	_click(Vector2i(3, 2))
	assert_eq(level.launch_zone_cells(3).size(), 2)
	_click(Vector2i(3, 2), MOUSE_BUTTON_MIDDLE)
	assert_eq(level.launch_zone_cells(3), [Vector2i(2, 2)] as Array[Vector2i], "middle-click takes one out")
	editor._select_brush(LevelData.Tile.HARD_BLOCK, {})
	assert_eq(editor._canvas.shown_zone_id, -1, "zones only show for a launcher")


func test_the_launcher_and_zone_brushes_share_an_id() -> void:
	var level: LevelData = await _open()
	editor._select_brush(LevelData.Tile.LAUNCHER, {})
	editor._brush_id_spin.value = 4
	_click(Vector2i(1, 1))
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), { "id": 4, "channel": 0, "invert": false })
	assert_eq(editor._canvas.shown_zone_id, 4)
	var zone: Array = editor._palette_buttons.filter(func(slot: Array) -> bool: return slot[1] == editor.LAUNCH_ZONE)[0]
	(zone[0] as Button).pressed.emit()
	assert_eq(editor._brush_id(), 4, "the zone brush paints that launcher's zone")


func test_right_clicking_a_launcher_shows_its_zone() -> void:
	var level: LevelData = await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.LAUNCHER, { "id": 7 })
	editor._select_brush(LevelData.Tile.HARD_BLOCK, {})
	_click(Vector2i(1, 1), MOUSE_BUTTON_RIGHT)
	assert_true(editor._config_popup.visible)
	assert_eq(editor._canvas.shown_zone_id, 7)
	var spin: SpinBox = editor._config_popup.find_child("LauncherId", true, false)
	spin.value = 8
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), { "id": 8, "channel": 0, "invert": false })
	assert_eq(editor._canvas.shown_zone_id, 8)
	editor._config_popup.hide()
	assert_eq(editor._canvas.shown_zone_id, -1, "gone with the settings")
