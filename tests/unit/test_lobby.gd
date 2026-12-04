extends TestCase

const TMP_PATH := "user://test_tmp_lobby.cfg"


func after_each() -> void:
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(TMP_PATH)


func test_default_is_two_keyboard_players() -> void:
	assert_eq(Lobby.player_count(), 2)
	assert_eq(Lobby.players[0], { "device": "kb_arrows", "model": 0, "name": "" })
	assert_eq(Lobby.players[1], { "device": "kb_wasd", "model": 1, "name": "" })
	assert_true(Lobby.can_start())


func test_add_player_takes_free_device_and_model() -> void:
	assert_true(Lobby.add_player())
	assert_eq(Lobby.players[2], { "device": "kb_ijkl", "model": 2, "name": "" })


func test_cannot_add_without_free_device() -> void:
	Lobby.add_player()  # IJKL - all keyboard layouts used, no controllers
	assert_false(Lobby.add_player())
	assert_eq(Lobby.player_count(), 3)


func test_models_are_exclusive() -> void:
	assert_false(Lobby.set_model(0, 1), "Blue is taken by player 2")
	assert_eq(Lobby.players[0]["model"], 0)
	assert_true(Lobby.set_model(0, 5))
	assert_eq(Lobby.players[0]["model"], 5)
	assert_true(Lobby.set_model(1, 0), "Green is free again")


func test_devices_are_exclusive() -> void:
	assert_false(Lobby.set_device(0, "kb_wasd"))
	assert_true(Lobby.set_device(0, "kb_ijkl"))
	assert_eq(Lobby.players[0]["device"], "kb_ijkl")


func test_unplugged_controller_blocks_start() -> void:
	Lobby.set_device(1, "joy0")  # no controllers in the test run
	assert_eq(Lobby.players_without_device(), [1])
	assert_false(Lobby.can_start())


func test_needs_two_players() -> void:
	Lobby.remove_player(1)
	assert_false(Lobby.can_start())


func test_save_and_load() -> void:
	Lobby.add_player()
	Lobby.set_model(2, 7)
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.player_count(), 3)
	assert_eq(Lobby.players[2], { "device": "kb_ijkl", "model": 7, "name": "" })


func test_load_drops_invalid_and_duplicate_entries() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("lobby", "players", [
		{ "device": "kb_wasd", "model": 3, "name": "" },
		{ "device": "kb_wasd", "model": 4 },   # same device
		{ "device": "joy1", "model": 3 },      # same model
		{ "device": "mouse", "model": 5 },     # unknown device
		{ "device": "joy1", "model": 99 },     # unknown model
		{ "device": "joy1", "model": 6, "name": "  Bombastic Maximus  " },
	])
	cfg.save(TMP_PATH)
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.players, [
		{ "device": "kb_wasd", "model": 3, "name": "" },
		{ "device": "joy1", "model": 6, "name": "Bombastic Ma" },  # trimmed, cut to 12
	])


func test_player_models_are_all_different() -> void:
	assert_eq(PlayerModels.count(), Lobby.MAX_PLAYERS, "one model per possible player")
	var names := {}
	var shapes := {}
	var colors := {}
	for model in PlayerModels.count():
		names[PlayerModels.get_model_name(model)] = true
		shapes[PlayerModels.get_shape(model)] = true
		colors[PlayerModels.get_color(model)] = true
	assert_eq(names.size(), PlayerModels.count())
	assert_eq(shapes.size(), PlayerModels.count())
	assert_eq(colors.size(), PlayerModels.count())


# --- Players screen ---------------------------------------------------------------

func _open_screen() -> Control:
	return add_temp(preload("res://ui/lobby/lobby.tscn").instantiate())


func _model_options(screen: Control) -> Array:
	return screen.find_children("*", "OptionButton", true, false).filter(
		func(o: OptionButton) -> bool: return o.get_meta("focus_key", "").begins_with("model_"))


func test_screen_shows_a_row_per_player() -> void:
	var screen := _open_screen()
	assert_eq(screen.get_node("%PlayerList").get_child_count(), 2)
	screen.get_node("%AddButton").pressed.emit()
	await get_tree().process_frame
	assert_eq(screen.get_node("%PlayerList").get_child_count(), 3)


func test_screen_greys_out_taken_models() -> void:
	var screen := _open_screen()
	var first: OptionButton = _model_options(screen)[0]
	assert_false(first.is_item_disabled(0), "its own model")
	assert_true(first.is_item_disabled(1), "player 2's model")
	assert_false(first.is_item_disabled(2))


func test_screen_picking_a_model_updates_lobby() -> void:
	var screen := _open_screen()
	var first: OptionButton = _model_options(screen)[0]
	first.select(4)
	first.item_selected.emit(4)
	await get_tree().process_frame
	assert_eq(Lobby.players[0]["model"], 4)
	var second: OptionButton = _model_options(screen)[1]
	assert_true(second.is_item_disabled(4), "now taken for player 2")



# --- Names -------------------------------------------------------------------------

func test_name_falls_back_to_color() -> void:
	assert_eq(Lobby.display_name(0), "Green")
	Lobby.set_player_name(0, "  Michal ")
	assert_eq(Lobby.players[0]["name"], "Michal")
	assert_eq(Lobby.display_name(0), "Michal")
	Lobby.set_player_name(0, "   ")
	assert_eq(Lobby.display_name(0), "Green", "blank means no name")


func test_names_are_saved() -> void:
	Lobby.set_player_name(1, "Ana")
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.display_name(1), "Ana")


func test_typing_a_name_does_not_rebuild_the_screen() -> void:
	var screen := _open_screen()
	var edit: LineEdit = screen.find_children("*", "LineEdit", true, false)[0]
	edit.text = "Zed"
	edit.text_changed.emit("Zed")
	await get_tree().process_frame
	assert_true(is_instance_valid(edit) and not edit.is_queued_for_deletion(), "same text field")
	assert_eq(Lobby.players[0]["name"], "Zed")
