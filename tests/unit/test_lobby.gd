extends TestCase

const TMP_PATH := "user://test_tmp_lobby.cfg"


func after_each() -> void:
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(TMP_PATH)


## A slot as the Lobby makes it: a guest's (no name, a plain outfit) by default.
static func _expected(device: String, model: int, character := Characters.GUEST) -> Dictionary:
	var look := Characters.look_of(character)
	return { "peer": 1, "device": device, "model": model, "character": character,
		"name": look["name"], "outfit": look["outfit"] }


func test_default_is_two_keyboard_players() -> void:
	assert_eq(Lobby.player_count(), 2)
	assert_eq(Lobby.players[0], _expected("kb_arrows", 0))
	assert_eq(Lobby.players[1], _expected("kb_wasd", 1))
	assert_true(Lobby.can_start())


func test_add_player_takes_free_device_and_model() -> void:
	assert_true(Lobby.add_player())
	assert_eq(Lobby.players[2], _expected("kb_ijkl", 2))


func test_add_player_takes_a_free_character() -> void:
	var mike := Characters.create("Mike")
	Lobby.set_character(0, mike["id"])
	var anna := Characters.create("Anna")
	Lobby.add_player()
	assert_eq(Lobby.players[2]["character"], anna["id"], "Mike's taken")
	Lobby.add_player()
	assert_eq(Lobby.players[3]["character"], Characters.GUEST, "none left: a guest")


func test_adding_with_no_free_device_leaves_it_not_selected() -> void:
	Lobby.add_player()  # IJKL - all keyboard layouts used, no controllers
	assert_true(Lobby.add_player())
	assert_eq(Lobby.player_count(), 4)
	assert_eq(Lobby.players[3]["device"], Lobby.NO_DEVICE)
	assert_false(Lobby.can_start(), "someone has no controls")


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
	assert_eq(Lobby.players[2], _expected("kb_ijkl", 7))


func test_load_drops_invalid_and_duplicate_entries() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("lobby", "players", [
		{ "device": "kb_wasd", "model": 3, "name": "" },
		{ "device": "kb_wasd", "model": 4 },   # same device
		{ "device": "joy1", "model": 3 },      # same model
		{ "device": "mouse", "model": 5 },     # unknown device
		{ "device": "joy1", "model": 99 },     # unknown model
		{ "device": "joy1", "model": 6, "character": "gone" },  # a deleted character: a guest
	])
	cfg.save(TMP_PATH)
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.players, [_expected("kb_wasd", 3), _expected("joy1", 6)])


func test_player_colors_are_all_different() -> void:
	assert_eq(PlayerModels.count(), Lobby.MAX_PLAYERS, "one color per possible player")
	var names := {}
	var colors := {}
	for model in PlayerModels.count():
		names[PlayerModels.get_model_name(model)] = true
		colors[PlayerModels.get_color(model)] = true
	assert_eq(names.size(), PlayerModels.count())
	assert_eq(colors.size(), PlayerModels.count())


func test_players_can_have_the_same_shape() -> void:
	var a := Characters.create("A")
	var b := Characters.create("B")
	Characters.dress(a["id"], "shape", "star")
	Characters.dress(b["id"], "shape", "star")
	assert_true(Lobby.set_character(0, a["id"]))
	assert_true(Lobby.set_character(1, b["id"]))
	assert_eq(Lobby.players[0]["outfit"]["shape"], Lobby.players[1]["outfit"]["shape"])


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
	assert_eq(first.get_item_text(0), "Not selected")
	assert_eq(first.selected, 1, "shows its own model, not \"Not selected\"")
	assert_false(first.is_item_disabled(0), "anyone can be not selected")
	assert_false(first.is_item_disabled(1), "its own model")
	assert_true(first.is_item_disabled(2), "player 2's model")
	assert_false(first.is_item_disabled(3))


func test_screen_picking_a_model_updates_lobby() -> void:
	var screen := _open_screen()
	var first: OptionButton = _model_options(screen)[0]
	first.select(5)
	first.item_selected.emit(5)
	await get_tree().process_frame
	assert_eq(Lobby.players[0]["model"], 4)
	var second: OptionButton = _model_options(screen)[1]
	assert_true(second.is_item_disabled(5), "now taken for player 2")



# --- Characters ------------------------------------------------------------------

func test_a_player_is_their_character() -> void:
	assert_eq(Lobby.display_name(0), "Green", "a guest: called by their color")
	var mike := Characters.create("Mike")
	Characters.dress(mike["id"], "hat", "crown")
	assert_true(Lobby.set_character(0, mike["id"]))
	assert_eq(Lobby.display_name(0), "Mike")
	assert_eq(Lobby.players[0]["outfit"]["hat"], "crown")


func test_a_character_is_one_player_but_guests_are_many() -> void:
	var mike := Characters.create("Mike")
	assert_true(Lobby.set_character(0, mike["id"]))
	assert_false(Lobby.set_character(1, mike["id"]), "taken")
	assert_true(Lobby.is_character_taken(mike["id"], 1))
	assert_true(Lobby.set_character(0, Characters.GUEST))
	assert_true(Lobby.set_character(1, Characters.GUEST), "two guests")


func test_changing_a_character_shows_in_the_lobby() -> void:
	var mike := Characters.create("Mike")
	Lobby.set_character(0, mike["id"])
	Characters.rename(mike["id"], "Michal")
	Characters.dress(mike["id"], "eyes", "shades")
	assert_eq(Lobby.display_name(0), "Michal")
	assert_eq(Lobby.players[0]["outfit"]["eyes"], "shades")
	Characters.delete(mike["id"])
	assert_eq(Lobby.players[0]["character"], Characters.GUEST, "deleted: a guest now")
	assert_eq(Lobby.display_name(0), "Green")


func test_characters_are_remembered() -> void:
	var ana := Characters.create("Ana")
	Lobby.set_character(1, ana["id"])
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.display_name(1), "Ana")


# --- "Not selected" ----------------------------------------------------------------

func test_any_number_of_players_can_be_not_selected() -> void:
	assert_true(Lobby.set_model(0, Lobby.NO_MODEL))
	assert_true(Lobby.set_model(1, Lobby.NO_MODEL), "not selected twice")
	assert_true(Lobby.set_device(0, Lobby.NO_DEVICE))
	assert_true(Lobby.set_device(1, Lobby.NO_DEVICE))
	assert_true(Lobby.set_model(0, 1), "player 2's old color is free now")
	assert_true(Lobby.set_device(0, "kb_wasd"), "and so are their controls")


func test_not_selected_blocks_start() -> void:
	Lobby.set_model(1, Lobby.NO_MODEL)
	assert_eq(Lobby.unassigned_players(), [1] as Array[int])
	assert_false(Lobby.can_start())
	Lobby.set_model(1, 4)
	Lobby.set_device(0, Lobby.NO_DEVICE)
	assert_eq(Lobby.unassigned_players(), [0] as Array[int])
	assert_eq(Lobby.players_without_device(), [] as Array[int], "not selected isn't unplugged")
	assert_false(Lobby.can_start())


func test_removing_not_selected_players() -> void:
	Lobby.add_player()
	Lobby.set_model(0, Lobby.NO_MODEL)
	Lobby.set_device(2, Lobby.NO_DEVICE)
	Lobby.remove_unassigned_players()
	assert_eq(Lobby.player_count(), 1)
	assert_eq(Lobby.players[0]["device"], "kb_wasd")


func test_not_selected_survives_saving() -> void:
	Lobby.set_model(0, Lobby.NO_MODEL)
	Lobby.set_device(1, Lobby.NO_DEVICE)
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.players[0]["model"], Lobby.NO_MODEL)
	assert_eq(Lobby.players[1]["device"], Lobby.NO_DEVICE)


func test_name_without_a_color() -> void:
	Lobby.set_model(1, Lobby.NO_MODEL)
	assert_eq(Lobby.display_name(1), "Player 2")


func test_screen_shows_not_selected_in_both_dropdowns() -> void:
	Lobby.set_model(1, Lobby.NO_MODEL)
	Lobby.set_device(1, Lobby.NO_DEVICE)
	var screen := _open_screen()
	var model_option: OptionButton = _model_options(screen)[1]
	assert_eq(model_option.get_item_text(model_option.selected), "Not selected")
	var device_option: OptionButton = screen.find_children("*", "OptionButton", true, false).filter(
		func(o: OptionButton) -> bool: return o.get_meta("focus_key", "") == "device_1")[0]
	assert_eq(device_option.get_item_text(device_option.selected), "Not selected")


func test_screen_says_who_has_nothing_selected() -> void:
	Lobby.set_device(1, Lobby.NO_DEVICE)
	var screen := _open_screen()
	var problem: Label = screen.get_node("%ProblemLabel")
	assert_true(problem.visible)
	assert_true(problem.text.begins_with("Player 2 has no controls"), problem.text)


func test_leaving_with_not_selected_asks_first() -> void:
	Lobby.set_model(1, Lobby.NO_MODEL)
	var screen := _open_screen()
	screen._on_back_pressed()
	var dialog: ConfirmationDialog = screen.get_node_or_null("LeaveDialog")
	assert_not_null(dialog, "asks before leaving")
	assert_true(dialog.dialog_text.contains("Player 2"))
	assert_eq(Lobby.player_count(), 2, "nobody removed yet")
	dialog.get_cancel_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(Lobby.player_count(), 2, "stayed: nobody removed")


func test_leaving_while_a_rebuild_is_queued_is_safe() -> void:
	# "Remove & Leave": players are removed (queuing a rebuild for the end of
	# the frame) and the screen is gone before that rebuild runs.
	Lobby.set_model(1, Lobby.NO_MODEL)
	var screen := _open_screen()
	Lobby.remove_unassigned_players()
	remove_child(screen)
	await get_tree().process_frame
	assert_false(screen.is_inside_tree())
	add_child(screen)  # back in the tree, so it's freed after the test


# --- Party slots (players on several machines) ---------------------------------------

func test_players_belong_to_this_machine_offline() -> void:
	for i in Lobby.player_count():
		assert_eq(Lobby.players[i]["peer"], Net.HOST_PEER)
		assert_true(Lobby.is_local(i))


func test_devices_are_only_exclusive_on_the_same_machine() -> void:
	Lobby.players.append({ "peer": 2, "device": "kb_wasd", "model": 5, "name": "" })  # a friend's keyboard
	assert_false(Lobby.is_device_taken("kb_wasd", 2), "their WASD isn't ours")
	assert_true(Lobby.is_device_taken("kb_wasd", 0), "but ours is still taken here")
	assert_true(Lobby.is_model_taken(5, 0), "models are unique across the party")


func test_only_this_machines_players_are_saved() -> void:
	Lobby.players.append({ "peer": 2, "device": "kb_ijkl", "model": 5, "name": "Remote" })
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.player_count(), 2, "the remote player isn't remembered here")


func test_remote_players_devices_are_not_checked_here() -> void:
	Lobby.players.append({ "peer": 2, "device": "joy3", "model": 5, "name": "" })  # not plugged in here
	assert_eq(Lobby.players_without_device(), [] as Array[int])


# --- Local Play / Online Play ----------------------------------------------------------

func test_online_players_are_set_up_fresh_and_not_saved() -> void:
	var saved := Characters.create("Saved")
	Lobby.set_character(0, saved["id"])
	Lobby.save_lobby(TMP_PATH)
	Lobby.use_online_players()
	assert_eq(Lobby.player_count(), 1, "one player is enough online")
	assert_ne(Lobby.players[0]["device"], Lobby.NO_DEVICE, "with controls")
	Lobby.set_character(0, Characters.create("Online")["id"])
	Lobby.save_lobby(TMP_PATH)
	Lobby.reset_to_default()
	Lobby.load_lobby(TMP_PATH)
	assert_eq(Lobby.players[0]["name"], "Saved", "the local players weren't overwritten")
	assert_false(Lobby.online_setup)


func test_local_play_needs_two_players() -> void:
	Lobby.remove_player(1)
	assert_false(Lobby.can_start())
	var screen := _open_screen()
	assert_true(screen.get_node("%ContinueButton").disabled)
	assert_eq(screen.get_node("%ContinueButton").text, "Continue")
	assert_true(screen.get_node("%MatchSettingsButton").visible)
