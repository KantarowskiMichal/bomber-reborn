extends TestCase
## The level editor's tools: tile settings, selecting, copy / cut / paste,
## rotating, deleting, undo, import / export, the palette - and configurable
## tiles (teleporter ids and colors, placed power-ups) in levels and games.

const EditorScene := preload("res://ui/level_editor/level_editor.tscn")
const ArenaScene := preload("res://game/arena/arena.tscn")
const GameScene := preload("res://game/game.tscn")
const TMP_FILE := "user://test_tmp_export.json"

var editor: Control
var level: LevelData


func after_each() -> void:
	if FileAccess.file_exists(TMP_FILE):
		DirAccess.remove_absolute(TMP_FILE)


func _open() -> void:
	editor = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	editor._set_level(LevelData.new(9, 7))
	level = editor._level


func _click(cell: Vector2i, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	editor._on_cell_pressed(cell, button, shift)
	editor._on_released(button)


func _hover(cell: Vector2i) -> void:
	editor._canvas.hover_cell = cell
	editor._on_hovered(cell)


func _key(keycode: Key, ctrl := false, shift := false) -> bool:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	return editor.handle_key(event)


func _select(from: Vector2i, to: Vector2i) -> void:
	editor._on_cell_pressed(from, MOUSE_BUTTON_LEFT, true)
	editor._on_cell_dragged(to, MOUSE_BUTTON_LEFT)
	editor._on_released(MOUSE_BUTTON_LEFT)


## A busy cell: ice, a crate on it, poison mist over both.
func _fill_busy(cell: Vector2i) -> void:
	level.set_tile(cell, LevelData.Tile.ICE)
	level.set_tile(cell, LevelData.Tile.SOFT_BLOCK)
	level.set_tile(cell, LevelData.Tile.POISON_MIST)


# --- Level data: settings -----------------------------------------------------------

func test_teleporters_have_an_id_and_a_color() -> void:
	var data := LevelData.new(5, 5)
	data.set_tile(Vector2i(1, 1), LevelData.Tile.TELEPORTER)
	assert_eq(data.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), LevelData.default_config(LevelData.Tile.TELEPORTER))
	data.set_config(Vector2i(1, 1), LevelData.Layer.FLOOR, { "id": 7.0, "color": Color.RED, "junk": 1 })
	assert_eq(data.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), { "id": 7, "color": "ff0000", "channel": 0, "invert": false },
		"whole ids, colors as text, nothing else")


func test_settings_survive_saving_and_go_with_their_tile() -> void:
	var data := LevelData.new(5, 5)
	data.set_tile(Vector2i(1, 1), LevelData.Tile.TELEPORTER, { "id": 12, "color": "123456" })
	data.set_tile(Vector2i(2, 1), LevelData.Tile.POWERUP, { "type": Powerup.Type.CURSE_BOMBS })
	var copy := LevelData.from_json(data.to_json())
	assert_eq(copy.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), { "id": 12, "color": "123456", "channel": 0, "invert": false })
	assert_false(data.to_json().contains("invert"), "unwired: not written out")
	assert_eq(copy.get_config(Vector2i(2, 1), LevelData.Layer.SOLID)["type"], Powerup.Type.CURSE_BOMBS)
	copy.set_tile(Vector2i(1, 1), LevelData.Tile.ICE)
	assert_eq(copy.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR), {}, "replaced: its settings go too")
	assert_eq(copy.resized(2, 2).configs.size(), 0, "cut off by resizing: gone")


func test_old_per_color_teleporters_become_ids() -> void:
	var data := LevelData.from_dict({ "width": 2, "height": 1, "tiles": [[23], [25]] })
	assert_eq(data.get_tile(Vector2i(1, 0), LevelData.Layer.FLOOR), LevelData.Tile.TELEPORTER)
	assert_eq(data.get_config(Vector2i(1, 0), LevelData.Layer.FLOOR),
		{ "id": 3, "color": LevelData.TELEPORTER_COLORS[2].to_html(false), "channel": 0, "invert": false })
	assert_eq(data.get_config(Vector2i(0, 0), LevelData.Layer.FLOOR)["id"], 1)


func test_rotating_turns_belts_and_arrows_only() -> void:
	assert_eq(LevelData.rotated(LevelData.Tile.CONVEYOR_RIGHT, 1), LevelData.Tile.CONVEYOR_DOWN)
	assert_eq(LevelData.rotated(LevelData.Tile.ARROW_UP, -1), LevelData.Tile.ARROW_LEFT)
	assert_eq(LevelData.rotated(LevelData.Tile.CONVEYOR_LEFT, 2), LevelData.Tile.CONVEYOR_RIGHT)
	assert_eq(LevelData.rotated(LevelData.Tile.ICE, 1), LevelData.Tile.ICE)


# --- In the game --------------------------------------------------------------------

func test_placed_power_ups_lie_there_from_the_start() -> void:
	var data := level_from_rows(["#####", "#...#", "#####"])
	data.set_tile(Vector2i(2, 1), LevelData.Tile.POWERUP, { "type": Powerup.Type.KICK })
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(data)
	assert_true(arena.powerups.has(Vector2i(2, 1)))
	assert_eq(arena.powerups[Vector2i(2, 1)].type, Powerup.Type.KICK)
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.POWERUP)


func test_a_rejoining_machine_gets_only_the_power_ups_still_there() -> void:
	var data := level_from_rows(["#######", "#1...2#", "#######"])
	data.set_tile(Vector2i(2, 1), LevelData.Tile.POWERUP, { "type": Powerup.Type.KICK })
	data.set_tile(Vector2i(3, 1), LevelData.Tile.POWERUP, { "type": Powerup.Type.SPEED })
	data.save_file(TMP_FILE)
	GameSettings.custom_level_path = TMP_FILE
	var game: Game = add_temp(GameScene.instantiate())
	var arena: Arena = game.get_node("Arena")
	arena.powerups[Vector2i(2, 1)].force_destroy()
	await get_tree().process_frame
	var rejoin := game.round_data_for_rejoin()
	var sent := LevelData.from_dict(rejoin["level"])
	assert_eq(sent.get_tile(Vector2i(3, 1), LevelData.Layer.SOLID), LevelData.Tile.EMPTY, "not in the level")
	assert_eq(rejoin["state"]["powerups"].size(), 1, "the one left, as it is now")


# --- Tile settings in the editor ------------------------------------------------------

func test_right_click_sets_up_a_teleporter() -> void:
	await _open()
	editor._select_brush(LevelData.Tile.TELEPORTER, {})
	_click(Vector2i(2, 2))
	_click(Vector2i(2, 2), MOUSE_BUTTON_RIGHT)
	var popup: TileConfigPopup = editor._config_popup
	assert_true(popup.visible, "the settings opened")
	var id: SpinBox = popup.find_child("TeleporterId", true, false)
	var color: ColorPicker = popup.find_child("TeleporterColor", true, false)
	id.value = 4
	color.color = Color.RED
	color.color_changed.emit(Color.RED)
	assert_eq(level.get_config(Vector2i(2, 2), LevelData.Layer.FLOOR), { "id": 4, "color": "ff0000", "channel": 0, "invert": false })
	_click(Vector2i(5, 2))
	assert_eq(level.get_config(Vector2i(5, 2), LevelData.Layer.FLOOR)["id"], 4, "the next pad painted is its twin")
	popup.hide()


func test_a_bridge_goes_by_the_match_till_given_its_own_timing() -> void:
	await _open()
	GameSettings.brittle_bridge_delay = 1.5
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BRITTLE_BRIDGE)
	editor.configure(Vector2i(1, 1))
	var popup: TileConfigPopup = editor._config_popup
	var custom: CheckBox = popup.find_child("BridgeCustom", true, false)
	var delay: SpinBox = popup.find_child("Bridge_delay", true, false)
	assert_false(custom.button_pressed)
	assert_false(delay.editable, "the match's, greyed out")
	assert_almost_eq(delay.value, 1.5, 0.001, "showing the match's")
	custom.button_pressed = true
	assert_true(delay.editable)
	delay.value = 0.4
	var config := level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)
	assert_eq(config["custom"], true)
	assert_almost_eq(config["delay"], 0.4, 0.001)
	assert_eq(config["regrows"], GameSettings.brittle_bridge_regrows, "started from the match's")
	custom.button_pressed = false
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["custom"], false)
	popup.hide()


func test_a_bridges_look_is_picked_in_its_settings() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BRITTLE_BRIDGE)
	editor.configure(Vector2i(1, 1))
	var styles: OptionButton = editor._config_popup.find_child("BridgeStyle", true, false)
	assert_eq(styles.item_count, LevelData.BRIDGE_STYLES[LevelData.Tile.BRITTLE_BRIDGE].size())
	assert_eq(styles.get_item_metadata(styles.selected), "hover")
	styles.select(2)
	styles.item_selected.emit(2)
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["style"], "glass")
	editor._config_popup.hide()


func test_a_gates_and_a_buttons_look_are_picked_in_their_settings() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.GATE)
	level.set_tile(Vector2i(2, 1), LevelData.Tile.BUTTON)
	for case: Array in [[Vector2i(1, 1), "GateStyle", LevelData.Layer.SOLID, LevelData.GATE_STYLES],
			[Vector2i(2, 1), "ButtonStyle", LevelData.Layer.FLOOR, LevelData.BUTTON_STYLES]]:
		editor.configure(case[0])
		var styles: OptionButton = editor._config_popup.find_child(case[1], true, false)
		assert_eq(styles.item_count, (case[3] as Array).size())
		assert_eq(styles.get_item_metadata(styles.selected), case[3][0])
		styles.select(2)
		styles.item_selected.emit(2)
		assert_eq(level.get_config(case[0], case[2])["style"], case[3][2])
		editor._config_popup.hide()


func test_r_turns_a_timed_bridge_the_brush_and_a_selection() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TIMED_BRIDGE)
	editor._canvas.hover_cell = Vector2i(1, 1)
	editor.rotate(1)
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["vertical"], true, "the one under the mouse")
	editor.rotate(2)
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["vertical"], true, "a half turn: the same way")
	editor._canvas.hover_cell = Vector2i(-1, -1)
	editor._select_brush(LevelData.Tile.TIMED_BRIDGE, {})
	editor.rotate(-1)
	_click(Vector2i(3, 3))
	assert_eq(level.get_config(Vector2i(3, 3), LevelData.Layer.FLOOR)["vertical"], true, "painted with the turned brush")
	var block: Dictionary = editor.rotated_block({ "size": Vector2i(1, 1),
		"cells": [[[LevelData.Tile.EMPTY, {}], [LevelData.Tile.TIMED_BRIDGE, { "vertical": false }], [LevelData.Tile.EMPTY, {}], {}]] }, 1)
	assert_eq(block["cells"][0][LevelData.Layer.FLOOR][1]["vertical"], true, "turned with a selection")


func test_a_timed_bridges_start_in_its_cycle_is_always_its_own() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TIMED_BRIDGE)
	editor.configure(Vector2i(1, 1))
	var popup: TileConfigPopup = editor._config_popup
	var offset: SpinBox = popup.find_child("Bridge_offset", true, false)
	assert_true(offset.editable)
	offset.value = 2.0
	assert_almost_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["offset"], 2.0, 0.001)
	popup.hide()


func _spawner_editor() -> SpawnerSequenceEditor:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BOMB_SPAWNER, { "sequence": "open L 1s; fire 0.5s" })
	editor.configure(Vector2i(1, 1))
	return editor._config_popup.find_child("SpawnerSequence", true, false)


## Picks step `index` in the list, then gives its setting `name`.
func _step_setting(sequence: SpawnerSequenceEditor, index: int, name: String) -> Control:
	(sequence.find_child("Step%d" % index, true, false).find_child("Select", true, false) as Button).pressed.emit()
	return sequence.find_child("StepDetails", true, false).find_child(name, true, false)


func test_the_spawner_blocks_set_what_a_random_arm_picks() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	sequence.set_text("arm random 1s")
	(_step_setting(sequence, 0, "Pick_none") as Button).button_pressed = false
	var text: LineEdit = sequence.find_child("SequenceText", true, false)
	assert_eq(text.text, "arm random kick throw 1s", "kick and throw only")
	(_step_setting(sequence, 0, "Weight_kick") as SpinBox).value = 3
	(_step_setting(sequence, 0, "Each") as Button).button_pressed = true
	(_step_setting(sequence, 0, "Side_L") as Button).button_pressed = true
	assert_eq(text.text, "arm L random kick:3 throw each 1s")
	var line: Button = sequence.find_child("Step0", true, false).find_child("Select", true, false)
	assert_eq(line.text, "1. Arm L: random kick ×3 / throw, per bomb  · 1s", "the list says it in words")
	editor._config_popup.hide()


func test_the_spawner_blocks_set_a_fire_steps_sides_fuse_and_range() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	sequence.set_text("fire 0.3s")
	(_step_setting(sequence, 0, "Side_U") as Button).button_pressed = true
	(_step_setting(sequence, 0, "Fuse") as SpinBox).value = 2.0
	(_step_setting(sequence, 0, "Range") as SpinBox).value = 4
	assert_eq((sequence.find_child("SequenceText", true, false) as LineEdit).text, "fire U fuse 2 range 4 0.3s")
	editor._config_popup.hide()


func test_a_ready_made_spawner_sequence_can_be_picked() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	var presets: OptionButton = sequence.find_child("Presets", true, false)
	presets.select(2)
	presets.item_selected.emit(2)
	assert_eq((sequence.find_child("SequenceText", true, false) as LineEdit).text, SpawnerSequenceEditor.PRESETS[1][1])
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.SOLID)["sequence"], SpawnerSequenceEditor.PRESETS[1][1])
	assert_eq(presets.selected, 0, "back to the prompt")
	editor._config_popup.hide()


func _spawner_sequence() -> String:
	return level.get_config(Vector2i(1, 1), LevelData.Layer.SOLID)["sequence"]


func test_a_spawners_steps_show_as_blocks_and_as_text() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	assert_eq(sequence.find_child("Steps", true, false).get_child_count(), 2, "a row per step")
	assert_eq((sequence.find_child("SequenceText", true, false) as LineEdit).text, "open L 1s; fire 0.5s")
	editor._config_popup.hide()


func test_adding_a_block_writes_the_text() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	(sequence.find_child("Add_wait", true, false) as Button).pressed.emit()
	assert_eq(_spawner_sequence(), "open L 1s; fire 0.5s; wait 1s")
	assert_eq(sequence.selected, 2, "the new step is picked")
	(_step_setting(sequence, 0, "Side_R") as Button).button_pressed = true
	(_step_setting(sequence, 0, "Time") as SpinBox).value = 2.0
	assert_eq(_spawner_sequence(), "open L R 2s; fire 0.5s; wait 1s")
	(_step_setting(sequence, 1, "Together") as Button).button_pressed = true
	assert_eq(_spawner_sequence(), "open L R 2s & fire 0.5s; wait 1s")
	(_step_setting(sequence, 2, "TimeMax") as SpinBox).value = 3.0
	assert_eq(_spawner_sequence(), "open L R 2s & fire 0.5s; wait 1-3s", "a random time")
	editor._config_popup.hide()


func test_typing_the_text_changes_the_blocks() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	var text: LineEdit = sequence.find_child("SequenceText", true, false)
	text.text_changed.emit("arm random 0.5s; open random 2 1s; fire 0.3s")
	assert_eq(_spawner_sequence(), "arm random 0.5s; open random 2 1s; fire 0.3s")
	assert_eq(sequence.find_child("Steps", true, false).get_child_count(), 3)
	editor._config_popup.hide()


func test_text_that_cant_be_read_is_marked_and_changes_nothing() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	(sequence.find_child("SequenceText", true, false) as LineEdit).text_changed.emit("open L 1s; jump")
	var error: Label = sequence.find_child("SequenceError", true, false)
	assert_true(error.visible)
	assert_true("12" in error.text, "says where (counting from 1): " + error.text)
	assert_eq(_spawner_sequence(), "open L 1s; fire 0.5s", "kept as it was")
	editor._config_popup.hide()


func test_moving_and_taking_out_blocks() -> void:
	var sequence: SpawnerSequenceEditor = await _spawner_editor()
	(_step_setting(sequence, 1, "MoveUp") as Button).pressed.emit()
	assert_eq(_spawner_sequence(), "fire 0.5s; open L 1s")
	assert_eq(sequence.selected, 0, "still picked, where it went")
	(_step_setting(sequence, 0, "Delete") as Button).pressed.emit()
	assert_eq(_spawner_sequence(), "open L 1s")
	editor._config_popup.hide()


func test_quick_colors_set_the_pad_color() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TELEPORTER)
	editor.configure(Vector2i(1, 1))
	var popup: TileConfigPopup = editor._config_popup
	var swatches := popup.find_children("*", "Button", true, false).filter(func(b: Node) -> bool:
		return (b as Button).tooltip_text == "#" + LevelData.TELEPORTER_COLORS[2].to_html(false))
	assert_eq(swatches.size(), 1, "a swatch for each usual color")
	(swatches[0] as Button).pressed.emit()
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["color"], LevelData.TELEPORTER_COLORS[2].to_html(false))
	popup.hide()


func test_tile_settings_stay_on_the_screen() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TELEPORTER)
	var popup: TileConfigPopup = editor._config_popup
	var screen := get_viewport().get_visible_rect().size
	for corner in [Vector2i.ZERO, Vector2i(screen)]:
		popup.edit(level, Vector2i(1, 1))
		popup.show_at(corner)
		await get_tree().process_frame
		var rect := Rect2(popup.position, popup.size)
		assert_true(Rect2(Vector2.ZERO, screen).encloses(rect), "clicked at %s: %s on %s" % [corner, rect, screen])
		popup.hide()


func test_a_spawners_settings_stay_on_the_screen() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BOMB_SPAWNER, { "sequence": SpawnerSequenceEditor.PRESETS[3][1] })
	var popup: TileConfigPopup = editor._config_popup
	var screen := get_viewport().get_visible_rect().size
	for corner in [Vector2i.ZERO, Vector2i(screen)]:
		popup.edit(level, Vector2i(1, 1))
		popup.show_at(corner)
		await get_tree().process_frame
		var rect := Rect2(popup.position, popup.size)
		assert_true(Rect2(Vector2.ZERO, screen).encloses(rect), "clicked at %s: %s on %s" % [corner, rect, screen])
		popup.hide()


func test_one_cell_can_have_several_tiles_to_set_up() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TELEPORTER)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.POWERUP)
	editor.configure(Vector2i(1, 1))
	var popup: TileConfigPopup = editor._config_popup
	assert_not_null(popup.find_child("TeleporterId", true, false))
	var types: OptionButton = popup.find_child("PowerupType", true, false)
	assert_not_null(types)
	types.select(types.get_item_index(Powerup.Type.THROW))
	types.item_selected.emit(types.selected)
	assert_eq(level.get_config(Vector2i(1, 1), LevelData.Layer.SOLID)["type"], Powerup.Type.THROW)
	popup.hide()


func test_nothing_to_set_up_says_so() -> void:
	await _open()
	editor.configure(Vector2i(1, 1))
	assert_false(editor._config_popup.visible)


# --- Painting and deleting --------------------------------------------------------------

func test_middle_click_deletes_the_top_tile_shift_the_cell() -> void:
	await _open()
	_fill_busy(Vector2i(1, 1))
	_click(Vector2i(1, 1), MOUSE_BUTTON_MIDDLE)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.EFFECT), LevelData.Tile.EMPTY, "the mist first")
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.SOLID), LevelData.Tile.SOFT_BLOCK)
	_click(Vector2i(1, 1), MOUSE_BUTTON_MIDDLE)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.SOLID), LevelData.Tile.EMPTY, "then the crate")
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.FLOOR), LevelData.Tile.ICE)
	_fill_busy(Vector2i(2, 1))
	_click(Vector2i(2, 1), MOUSE_BUTTON_MIDDLE, true)
	assert_eq(level.get_tile(Vector2i(2, 1)), LevelData.Tile.EMPTY, "Shift: the whole cell")


func test_dragging_paints_a_stroke_and_undo_takes_it_back() -> void:
	await _open()
	editor._select_brush(LevelData.Tile.SOFT_BLOCK, {})
	editor._on_cell_pressed(Vector2i(1, 1), MOUSE_BUTTON_LEFT, false)
	for x in range(2, 5):
		editor._on_cell_dragged(Vector2i(x, 1), MOUSE_BUTTON_LEFT)
	editor._on_released(MOUSE_BUTTON_LEFT)
	for x in range(1, 5):
		assert_eq(editor._level.get_tile(Vector2i(x, 1)), LevelData.Tile.SOFT_BLOCK)
	assert_true(_key(KEY_Z, true))
	for x in range(1, 5):
		assert_eq(editor._level.get_tile(Vector2i(x, 1)), LevelData.Tile.EMPTY, "the whole stroke at once")
	assert_true(_key(KEY_Y, true))
	assert_eq(editor._level.get_tile(Vector2i(4, 1)), LevelData.Tile.SOFT_BLOCK, "and redo")


# --- Selecting, copying, pasting ------------------------------------------------------

func test_shift_drag_selects() -> void:
	await _open()
	_select(Vector2i(4, 3), Vector2i(2, 1))
	assert_eq(editor._selection, Rect2i(2, 1, 3, 3), "either way round")
	assert_eq(level.get_tile(Vector2i(3, 2)), LevelData.Tile.EMPTY, "selecting doesn't paint")


func test_copy_then_paste_keeps_every_tile_and_setting() -> void:
	await _open()
	_fill_busy(Vector2i(1, 1))
	level.set_tile(Vector2i(2, 1), LevelData.Tile.TELEPORTER, { "id": 9, "color": "abcdef" })
	_select(Vector2i(1, 1), Vector2i(2, 1))
	assert_true(_key(KEY_C, true))
	assert_true(editor.is_pasting(), "copying starts pasting")
	assert_false(editor._canvas.preview_cells.is_empty(), "with a preview")
	_hover(Vector2i(5, 4))
	assert_eq(editor._canvas.preview_origin, Vector2i(5, 4), "the preview follows the mouse")
	_click(Vector2i(5, 4))
	for x in 2:
		assert_eq(level.get_cell(Vector2i(5 + x, 4)), level.get_cell(Vector2i(1 + x, 1)), "cell %d copied whole" % x)
	assert_true(editor.is_pasting(), "still pasting: click again for another")
	_click(Vector2i(0, 0), MOUSE_BUTTON_RIGHT)
	assert_false(editor.is_pasting(), "right-click is done")
	assert_true(editor._canvas.preview_cells.is_empty())


func test_cut_moves_cells() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.HARD_BLOCK)
	_hover(Vector2i(1, 1))
	assert_true(_key(KEY_X, true), "nothing selected: the cell under the mouse")
	assert_eq(level.get_tile(Vector2i(1, 1)), LevelData.Tile.EMPTY)
	_click(Vector2i(6, 5))
	assert_eq(level.get_tile(Vector2i(6, 5)), LevelData.Tile.HARD_BLOCK)
	assert_true(_key(KEY_ESCAPE))
	assert_false(editor.is_pasting())


func test_pasting_a_spawn_moves_it() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.SPAWN_1)
	_hover(Vector2i(1, 1))
	_key(KEY_C, true)
	_click(Vector2i(4, 4))
	assert_eq(level.get_spawn_points(), { 0: Vector2i(4, 4) })


func test_delete_clears_the_selection() -> void:
	await _open()
	_fill_busy(Vector2i(2, 2))
	_select(Vector2i(1, 1), Vector2i(3, 3))
	assert_true(_key(KEY_DELETE))
	assert_eq(level.get_tile(Vector2i(2, 2)), LevelData.Tile.EMPTY)


func test_select_all() -> void:
	await _open()
	assert_true(_key(KEY_A, true))
	assert_eq(editor._selection, Rect2i(0, 0, 9, 7))


# --- Rotating -------------------------------------------------------------------------

func test_r_turns_what_is_being_pasted() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.CONVEYOR_RIGHT)
	level.set_tile(Vector2i(2, 1), LevelData.Tile.HARD_BLOCK)
	_select(Vector2i(1, 1), Vector2i(2, 1))
	_key(KEY_C, true)
	_hover(Vector2i(5, 3))
	assert_true(_key(KEY_R))
	assert_eq(editor._clipboard["size"], Vector2i(1, 2), "2 x 1 turned is 1 x 2")
	editor._on_cell_pressed(Vector2i(5, 3), MOUSE_BUTTON_LEFT, false)
	var origin: Vector2i = editor._canvas.preview_origin
	assert_eq(level.get_tile(origin), LevelData.Tile.CONVEYOR_DOWN, "the belt turned with it, on top")
	assert_eq(level.get_tile(origin + Vector2i(0, 1)), LevelData.Tile.HARD_BLOCK, "the wall below it")


func test_r_turns_the_selection_in_place() -> void:
	await _open()
	level.set_tile(Vector2i(2, 3), LevelData.Tile.ARROW_UP)
	level.set_tile(Vector2i(3, 3), LevelData.Tile.ICE)
	level.set_tile(Vector2i(4, 3), LevelData.Tile.SOFT_BLOCK)
	_select(Vector2i(2, 3), Vector2i(4, 3))
	assert_true(_key(KEY_R))
	assert_eq(editor._selection, Rect2i(3, 2, 1, 3), "turned round its middle")
	assert_eq(level.get_tile(Vector2i(3, 2)), LevelData.Tile.ARROW_RIGHT)
	assert_eq(level.get_tile(Vector2i(3, 3)), LevelData.Tile.ICE)
	assert_eq(level.get_tile(Vector2i(3, 4)), LevelData.Tile.SOFT_BLOCK)
	assert_eq(level.get_tile(Vector2i(2, 3)), LevelData.Tile.EMPTY, "moved off its old cells")
	assert_true(_key(KEY_R, false, true))
	assert_eq(level.get_tile(Vector2i(2, 3)), LevelData.Tile.ARROW_UP, "Shift+R turns it back")


func test_r_turns_the_belt_under_the_mouse_keeping_its_mist() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.CONVEYOR_UP)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.SPEED_MIST)
	_hover(Vector2i(1, 1))
	_key(KEY_R)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.FLOOR), LevelData.Tile.CONVEYOR_RIGHT)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.EFFECT), LevelData.Tile.SPEED_MIST)


func test_r_turns_the_brush() -> void:
	await _open()
	editor._select_brush(LevelData.Tile.ARROW_RIGHT, {})
	_hover(LevelCanvas.NO_CELL)
	_key(KEY_R)
	assert_eq(editor._brush_tile, LevelData.Tile.ARROW_DOWN)
	_click(Vector2i(3, 3))
	assert_eq(level.get_tile(Vector2i(3, 3)), LevelData.Tile.ARROW_DOWN)


# --- Import / export ----------------------------------------------------------------

func test_export_then_import() -> void:
	await _open()
	_fill_busy(Vector2i(2, 2))
	level.set_tile(Vector2i(3, 3), LevelData.Tile.TELEPORTER, { "id": 5 })
	assert_true(editor.export_level(TMP_FILE.trim_suffix(".json")), "the extension is added")
	editor._set_level(LevelData.new())
	assert_true(editor.import_level(TMP_FILE))
	assert_eq(editor._level.width, 9)
	assert_eq(editor._level.get_cell(Vector2i(2, 2)), level.get_cell(Vector2i(2, 2)))
	assert_eq(editor._level.get_config(Vector2i(3, 3), LevelData.Layer.FLOOR)["id"], 5)
	assert_eq(editor._name_edit.text, "test_tmp_export", "named after the file")
	assert_false(editor.import_level("user://does/not/exist.json"))


# --- Palette --------------------------------------------------------------------------

func test_the_sidebar_has_tiles_paint_and_level_pages() -> void:
	await _open()
	var tabs: TabContainer = editor._palette
	var names: Array[String] = []
	for i in tabs.get_tab_count():
		names.append(String(tabs.get_child(i).name))
	assert_eq(names, ["Tiles", "Paint", "Level"] as Array[String])
	_key(KEY_F2)
	assert_eq(tabs.current_tab, 1)
	assert_eq(editor._brush_tile, editor.PAINT_BRUSH, "the Paint page takes the paint brush up")
	_key(KEY_F1)
	assert_eq(editor._brush_tile, LevelData.Tile.HARD_BLOCK, "and the Tiles page the tile brush again")


func test_searching_the_tiles() -> void:
	await _open()
	editor._tile_search.text = "ice"
	editor._tile_search.text_changed.emit("ice")
	var shown: Array = editor._palette_buttons.filter(func(slot: Array) -> bool:
		return (slot[0] as Control).visible)
	assert_eq(shown.size(), 1)
	assert_eq(shown[0][1], LevelData.Tile.ICE)
	editor._tile_search.text_changed.emit("curse")
	for slot: Array in editor._palette_buttons:
		if slot[1] == LevelData.Tile.POWERUP and int(slot[2]["type"]) in editor.CURSES:
			assert_true((slot[0] as Control).visible, "a whole section by its name")
	assert_false(editor._palette_buttons[0][0].visible, "not the rest")
	editor._tile_search.text_changed.emit("")
	assert_true(editor._palette_buttons.all(func(slot: Array) -> bool: return (slot[0] as Control).visible))


func test_every_power_up_and_curse_has_a_button() -> void:
	await _open()
	var types := {}
	for slot: Array in editor._palette_buttons:
		if slot[1] == LevelData.Tile.POWERUP:
			types[slot[2]["type"]] = true
	assert_eq(types.size(), Powerup.INFO.size())


func test_palette_buttons_show_the_game_tiles() -> void:
	await _open()
	for slot: Array in editor._palette_buttons:
		var tile: int = slot[1]
		if not LevelData.is_spawn(tile):
			assert_true((slot[0] as PaletteSwatch).painter.is_valid(), "%s has its picture" % slot[0].tooltip_text)


func test_turning_the_brush_turns_its_button() -> void:
	await _open()
	editor._select_brush(LevelData.Tile.CONVEYOR_RIGHT, {})
	_hover(LevelCanvas.NO_CELL)
	_key(KEY_R)
	var belt: Array = editor._palette_buttons.filter(func(slot: Array) -> bool:
		return LevelData.is_conveyor(slot[1]))[0]
	assert_eq(belt[1], LevelData.Tile.CONVEYOR_DOWN)
	assert_true((belt[0] as Button).button_pressed)


# --- Level rules ----------------------------------------------------------------------

func test_level_rules_are_set_in_the_editor() -> void:
	await _open()
	GameSettings.starting_max_bombs = 2
	editor._show_rules()
	var dialog: LevelRulesScreen = editor._rules_screen
	assert_false(dialog.is_set("starting_max_bombs"), "a new level has none")
	assert_eq(editor._rules_button.text, "Level Rules...")
	dialog.set_rule("starting_max_bombs", true)
	assert_eq(level.settings, { "starting_max_bombs": 2 }, "starts at the player's own value")
	(dialog._rows["starting_max_bombs"][1] as HSlider).value = 5
	dialog.set_rule("starting_has_kick", true)
	(dialog._rows["starting_has_kick"][1] as CheckButton).button_pressed = true
	assert_eq(level.settings, { "starting_max_bombs": 5, "starting_has_kick": true })
	assert_eq(editor._rules_button.text, "Level Rules (2)...")
	dialog.set_rule("starting_has_kick", false)
	assert_eq(level.settings, { "starting_max_bombs": 5 }, "unticked: not the level's any more")
	editor.undo()
	assert_true(editor._level.settings.is_empty(), "one undo step for the visit")
	dialog.close()


func test_level_rules_dropdowns_and_reopening() -> void:
	await _open()
	level.settings = { "bomb_blast_warning": GameSettings.BlastWarning.ALWAYS }
	editor._show_rules()
	var dialog: LevelRulesScreen = editor._rules_screen
	assert_true(dialog.is_set("bomb_blast_warning"), "shows what the level has")
	dialog.show_tab_of("bomb_blast_warning")
	assert_true((dialog._rows["bomb_blast_warning"][0] as CheckBox).button_pressed)
	var dropdown: OptionButton = dialog._rows["bomb_blast_warning"][1]
	assert_eq(dropdown.selected, GameSettings.BlastWarning.ALWAYS, "options are valued by position")
	dialog.show_tab_of("player_speed")
	assert_false((dialog._rows["player_speed"][1] as HSlider).editable, "unticked rules can't be changed")
	dialog._clear_all()
	assert_true(level.settings.is_empty())
	dialog.close()


func test_level_rules_have_the_match_settings_tabs() -> void:
	await _open()
	GameSettings.show_advanced_settings = false
	level.settings = { "bomb_move_delay": 0.1 }  # an advanced rule
	editor._show_rules()
	var dialog: LevelRulesScreen = editor._rules_screen
	var tabs := SettingsCatalog.tabs(SettingsCatalog.MATCH)
	assert_eq(dialog._tab_buttons.map(func(button: Button) -> String: return button.text),
		tabs.map(func(tab: Dictionary) -> String: return tab["tab"]), "the same tabs")
	assert_true(dialog._tab_buttons[0].button_pressed)
	dialog._tab_buttons[1].pressed.emit()
	assert_eq(dialog.current_tab(), 1)
	assert_true(dialog._tab_buttons[1].button_pressed and not dialog._tab_buttons[0].button_pressed)
	assert_true(dialog._sections.get_child(0) is PanelContainer, "a card per section")
	dialog.show_tab_of("bomb_move_delay")
	assert_true(dialog._rows.has("bomb_move_delay"), "an advanced rule the level sets always shows")
	assert_false(dialog._rows.has("bomb_fly_delay"), "other advanced ones (same tab) only with Show advanced")
	dialog.set_rule("bomb_fly_delay", true)
	assert_true(dialog._advanced_toggle.button_pressed, "switched on to get at it")
	assert_true(level.settings.has("bomb_fly_delay"))
	GameSettings.show_advanced_settings = false
	dialog.close()


func test_clearing_the_grid_keeps_the_level_rules() -> void:
	await _open()
	level.settings = { "starting_has_kick": true }
	editor._on_clear()
	assert_eq(editor._level.settings, { "starting_has_kick": true })


func test_level_rules_are_saved_with_the_level() -> void:
	await _open()
	level.settings = { "starting_bomb_range": 4 }
	assert_true(editor.export_level(TMP_FILE))
	assert_eq(LevelData.load_file(TMP_FILE).settings, { "starting_bomb_range": 4 })


func test_level_rules_is_a_screen_over_the_editor() -> void:
	await _open()
	var screen: LevelRulesScreen = editor._rules_screen
	assert_false(screen.visible, "closed at first")
	editor._rules_button.pressed.emit()
	await get_tree().process_frame
	assert_true(screen.visible)
	assert_eq(screen.size, editor.size, "fills the editor - nothing sticks out of the window")
	assert_eq(screen.get_index(), editor.get_child_count() - 1, "drawn over everything")
	# Editor shortcuts don't work under it.
	level.set_tile(Vector2i(1, 1), LevelData.Tile.HARD_BLOCK)
	editor._record()
	var undo := InputEventKey.new()
	undo.keycode = KEY_Z
	undo.ctrl_pressed = true
	undo.pressed = true
	editor._unhandled_key_input(undo)
	assert_eq(editor._history.size(), 1, "no undo while the screen is open")
	# B / Esc: back to the editor.
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	screen._input(cancel)
	assert_false(screen.visible, "closed")


func test_the_shortcuts_open_beside_the_canvas_not_in_a_popup() -> void:
	await _open()
	var panel: Control = editor.find_child("ShortcutsPanel", true, false)
	assert_false(panel.visible, "hidden at first")
	editor.get_node("%HelpButton").button_pressed = true
	assert_true(panel.visible, "? opens it")
	assert_eq(panel.get_parent(), editor.get_node("%CanvasCard").get_parent(), "beside the canvas")
	assert_true(_key(KEY_F4), "F4 is a shortcut")
	assert_false(panel.visible, "F4 hides it")
	assert_false(editor.get_node("%HelpButton").button_pressed, "the ? button follows")
	_key(KEY_F4)
	assert_true(panel.visible, "F4 shows it again")
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := editor.get_viewport_rect()
	assert_true(screen.encloses(panel.get_global_rect()), "it stays on the screen")
	for window in editor.find_children("*", "Window", true, false):
		assert_false((window as Window).visible, "no popup")


# --- Wiring -------------------------------------------------------------------------

func test_the_wire_brush_wires_a_tile_to_a_buttons_channel() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BUTTON)
	level.set_config(Vector2i(1, 1), LevelData.Layer.FLOOR, { "channel": 3 })
	level.set_tile(Vector2i(5, 1), LevelData.Tile.GATE)
	level.set_tile(Vector2i(5, 3), LevelData.Tile.TIMED_BRIDGE)
	editor._select_brush(editor.WIRE_BRUSH, {})
	assert_eq(editor._canvas.wire_channel, 0, "every wire shown")
	editor._on_cell_pressed(Vector2i(1, 1), MOUSE_BUTTON_LEFT, false)
	_hover(Vector2i(5, 1))
	editor._on_released(MOUSE_BUTTON_LEFT)
	assert_eq(level.get_config(Vector2i(5, 1), LevelData.Layer.SOLID)["channel"], 3, "the gate (a block)")
	editor._on_cell_pressed(Vector2i(5, 3), MOUSE_BUTTON_LEFT, false)
	_hover(Vector2i(1, 1))
	editor._on_released(MOUSE_BUTTON_LEFT)
	assert_eq(level.get_config(Vector2i(5, 3), LevelData.Layer.FLOOR)["channel"], 3, "and dragged the other way")
	editor.undo()
	assert_eq(editor._level.get_config(Vector2i(5, 3), LevelData.Layer.FLOOR)["channel"], 0, "undone")
	_click(Vector2i(5, 1), MOUSE_BUTTON_MIDDLE)
	assert_eq(editor._level.get_config(Vector2i(5, 1), LevelData.Layer.SOLID)["channel"], 0, "middle-click unwires")
	assert_eq(editor._level.get_tile(Vector2i(5, 1), LevelData.Layer.SOLID), LevelData.Tile.GATE, "without deleting it")


func test_a_wire_needs_a_button_at_one_end() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.GATE)
	level.set_tile(Vector2i(3, 1), LevelData.Tile.TELEPORTER)
	editor._select_brush(editor.WIRE_BRUSH, {})
	editor._on_cell_pressed(Vector2i(1, 1), MOUSE_BUTTON_LEFT, false)
	_hover(Vector2i(3, 1))
	editor._on_released(MOUSE_BUTTON_LEFT)
	assert_eq(level.get_config(Vector2i(3, 1), LevelData.Layer.FLOOR)["channel"], 0)


func test_hovering_a_wired_tile_shows_its_channels_wires() -> void:
	await _open()
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BUTTON)
	level.set_tile(Vector2i(4, 1), LevelData.Tile.GATE)
	level.set_tile(Vector2i(6, 1), LevelData.Tile.ICE)
	editor._select_brush(LevelData.Tile.ICE, {})
	_hover(Vector2i(4, 1))
	assert_eq(editor._canvas.wire_channel, 1)
	_hover(Vector2i(6, 1))
	assert_eq(editor._canvas.wire_channel, -1)


func test_wired_tiles_settings_open_with_their_wiring() -> void:
	await _open()
	level.set_tile(Vector2i(2, 2), LevelData.Tile.GAS_VENT)
	editor.configure(Vector2i(2, 2))
	var popup: TileConfigPopup = editor._config_popup
	assert_not_null(popup.find_child("VentInterval", true, false))
	var channel: SpinBox = popup.find_child("WireChannel", true, false)
	channel.value = 2
	assert_eq(level.get_config(Vector2i(2, 2), LevelData.Layer.FLOOR)["channel"], 2)
	var zone: SpinBox = popup.find_child("VentZone", true, false)
	zone.value = 4
	assert_eq(editor._canvas.shown_zone_id, 4, "its zone shown, to paint")
	popup.hide()
	level.set_tile(Vector2i(4, 2), LevelData.Tile.BUTTON)
	editor.configure(Vector2i(4, 2))
	var mode: OptionButton = popup.find_child("ButtonMode", true, false)
	mode.select(3)
	mode.item_selected.emit(3)
	assert_eq(level.get_config(Vector2i(4, 2), LevelData.Layer.FLOOR)["mode"], "timer")
	popup.hide()
