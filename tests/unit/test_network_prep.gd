extends TestCase
## Groundwork for online play: the network session, players belonging to
## machines, seeded rounds, pausing for everyone and waiting for players.

const GameScene := preload("res://game/game.tscn")
const ArenaScene := preload("res://game/arena/arena.tscn")


func after_each() -> void:
	Net.leave_now()


func _until(condition: Callable, seconds := 3.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func _start(round_seed := 0) -> Game:
	GameSettings.round_countdown = false
	var game: Game = GameScene.instantiate()
	game.round_seed = round_seed
	return add_temp(game)


# --- The session -----------------------------------------------------------------------

func test_offline_this_machine_hosts_everything() -> void:
	assert_false(Net.is_online())
	assert_true(Net.is_host())
	assert_eq(Net.local_peer_id(), Net.HOST_PEER)


func test_hosting_runs_the_server_here_and_joins_it_as_owner() -> void:
	assert_eq(Net.host(Net.DEFAULT_PORT + 37), OK)
	assert_true(Net.is_hosting())
	assert_not_null(Net.local_server)
	assert_true(Net.local_server.session.is_host(), "the server decides")
	assert_true(await _until(func() -> bool: return Net.state == NetSession.State.JOINED and Net.is_owner()))
	assert_true(Net.is_online())
	assert_false(Net.is_host(), "this machine plays like everyone else")
	var server := Net.local_server
	Net.leave()
	assert_false(Net.is_online())
	assert_null(Net.local_server, "the server stops with it")
	assert_false(server.session.is_online())


func test_versions_must_match() -> void:
	assert_true(Net.is_compatible(Net.PROTOCOL_VERSION, Net.game_version()))
	assert_false(Net.is_compatible(Net.PROTOCOL_VERSION + 1, Net.game_version()))
	assert_false(Net.is_compatible(Net.PROTOCOL_VERSION, "0.0.0-other"))


func test_players_belong_to_machines() -> void:
	var game := _start()
	for player in game.players:
		assert_eq(player.peer, Net.HOST_PEER)
		assert_true(player.is_local())
	game.players[1].peer = 2
	assert_false(game.players[1].is_local(), "another machine reads their input")


# --- Seeded rounds -----------------------------------------------------------------------

func _drops(effects_draws: int) -> Array:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.seed_random(77)
	arena.build(level_from_rows(["sssss", "sssss"]))
	for i in effects_draws:
		arena.effects_rng.randf()  # e.g. death animations being picked
	GameSettings.powerup_drop_chance = 0.5
	for x in 5:
		for y in 2:
			arena._on_soft_block_destroyed(Vector2i(x, y))
	var drops := []
	for pos: Vector2i in arena.powerups:
		drops.append([pos, arena.powerups[pos].type])
	return drops


func test_same_seed_same_drops_whatever_the_effects_do() -> void:
	var plain := _drops(0)
	assert_false(plain.is_empty())
	assert_eq(_drops(0), plain, "same seed, same drops")
	assert_eq(_drops(25), plain, "death effects don't change what drops")


# --- Pausing for everyone -----------------------------------------------------------------------

func test_pause_menu_says_whose_controller_paused() -> void:
	Lobby.set_device(1, "joy0")
	var game := _start()
	var start := InputEventJoypadButton.new()
	start.device = 0
	start.button_index = JOY_BUTTON_START
	assert_eq(game._who_paused(start), game.players[1].get_display_name())
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	assert_eq(game._who_paused(escape), "", "a keyboard can be shared: no name")
	var menu: PauseMenu = game.get_node("PauseMenu")
	menu.open("Blue")
	assert_true(get_tree().paused)
	assert_eq(menu.get_node("%PausedBy").text, "by Blue")
	menu.close()


# --- Waiting for players -----------------------------------------------------------------------

func _game_with_controller_player() -> Game:
	Controls.simulate_joypads([0])
	Lobby.set_device(1, "joy0")
	GameSettings.draw_window = 0.0
	var game := _start()
	await get_tree().process_frame
	return game


func test_unplugged_controller_pauses_until_it_is_back() -> void:
	var game: Game = await _game_with_controller_player()
	var overlay: DisconnectOverlay = game.get_node("DisconnectOverlay")
	Controls.simulate_joypads([])
	assert_true(get_tree().paused, "everyone waits")
	assert_true(overlay.visible)
	assert_true(overlay.get_message().contains(game.players[1].get_display_name()), overlay.get_message())
	Controls.simulate_joypads([0])
	assert_false(get_tree().paused, "back: carry on")
	assert_false(overlay.visible)


func test_continue_without_them() -> void:
	var game: Game = await _game_with_controller_player()
	Controls.simulate_joypads([])
	game._continue_without_missing()
	assert_false(get_tree().paused)
	assert_false(game.players[1].is_alive, "out of the round")
	assert_true(game.players[1].visible == false)
	await get_tree().process_frame
	assert_true(game.game_over, "only one player left: round over")


func test_waiting_is_general_and_reasons_stack() -> void:
	var game := _start()
	var overlay: DisconnectOverlay = game.get_node("DisconnectOverlay")
	game.wait_for_players("connection", [game.players[0]] as Array[Player], "Green lost connection")
	assert_true(get_tree().paused)
	assert_true(overlay.get_message().contains("Green lost connection"))
	game.wait_for_players("controllers", [game.players[1]] as Array[Player], "Blue's controller is disconnected")
	game.wait_for_players("connection", [] as Array[Player], "")
	assert_true(get_tree().paused, "still waiting for the other reason")
	assert_false(overlay.get_message().contains("Green"))
	game.wait_for_players("controllers", [] as Array[Player], "")
	assert_false(get_tree().paused, "nothing left to wait for")


func test_pause_menu_closing_keeps_waiting() -> void:
	var game := _start()
	var menu: PauseMenu = game.get_node("PauseMenu")
	menu.open()
	game.wait_for_players("connection", [game.players[0]] as Array[Player], "Green lost connection")
	menu.close()
	assert_true(get_tree().paused, "still waiting for Green")
	game.wait_for_players("connection", [] as Array[Player], "")
	assert_false(get_tree().paused)
