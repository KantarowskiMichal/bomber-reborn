extends TestCase
## Integration tests: a whole Game scene, as the menus start it.

const GameScene := preload("res://game/game.tscn")
const TestGameScene := preload("res://game/test_game.tscn")


func _start(scene: PackedScene = GameScene) -> Game:
	return add_temp(scene.instantiate())


func test_quick_game_spawns_two_players_in_corners() -> void:
	var game := _start()
	assert_eq(game.players.size(), 2)
	_assert_on(game, [Vector2i(1, 1), Vector2i(11, 9)])
	assert_false(game.get_node("ScoreHud").visible, "no score bar outside a match")


func test_players_get_starting_stats_and_colors() -> void:
	GameSettings.starting_max_bombs = 2
	var game := _start()
	for player in game.players:
		assert_eq(player.max_bombs, 2)
		assert_eq(player.player_color, PlayerModels.get_color(Lobby.players[player.get_player_id() - 1]["model"]))


## The players stand on exactly `cells` (in any order).
func _assert_on(game: Node, cells: Array, message := "") -> void:
	var on: Array = game.players.map(func(player: Player) -> Vector2i: return player.grid_pos)
	on.sort()
	var expected := cells.duplicate()
	expected.sort()
	assert_eq(on, expected, message)


func test_spawn_points_are_dealt_out_at_random() -> void:
	var cells: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3), Vector2i(4, 4)]
	assert_eq(Game.shuffled_spawns(cells, 42), Game.shuffled_spawns(cells, 42), "the same seed: the same deal")
	var deals := {}
	for seed_value in 30:
		var dealt := Game.shuffled_spawns(cells, seed_value)
		var sorted := dealt.duplicate()
		sorted.sort()
		assert_eq(sorted, cells, "every point, once")
		deals[str(dealt)] = true
	assert_true(deals.size() > 5, "different rounds, different deals")


func test_custom_level_spawns_are_used() -> void:
	GameSettings.custom_level_path = "res://levels/classic.json"
	var game := _start()
	var level := LevelData.load_file("res://levels/classic.json")
	_assert_on(game, [level.get_spawn_points()[0], level.get_spawn_points()[1]])


func test_every_built_in_level_starts() -> void:
	for preset in LevelLibrary.PRESETS:
		GameSettings.custom_level_path = preset["path"]
		var game := _start()
		await get_tree().process_frame
		var spawns := LevelData.load_file(preset["path"]).get_spawn_points()
		_assert_on(game, [spawns[0], spawns[1]], preset["name"])
		game.free()


func test_missing_level_falls_back_to_the_default_level() -> void:
	GameSettings.custom_level_path = "user://levels/__missing__.json"
	var game := _start()
	assert_eq(game.players.size(), 2)
	var arena: Arena = game.get_node("Arena")
	var spawns := LevelData.load_file(LevelLibrary.DEFAULT_LEVEL).get_spawn_points()
	assert_has([spawns[0], spawns[1]], game.players[0].grid_pos)


func test_quick_game_round_ends_when_a_player_dies() -> void:
	GameSettings.draw_window = 0.0
	var game := _start()
	game.players[0].kill()
	await get_tree().process_frame
	assert_true(game.game_over)
	assert_true(game.get_node("RoundResult").visible)
	assert_false(get_tree().paused, "belts and power-ups carry on behind the result")
	assert_eq(game.players[1].process_mode, Node.PROCESS_MODE_DISABLED, "but the players are frozen")


func test_match_round_awards_point_and_advances_level() -> void:
	var levels: Array[String] = ["res://levels/classic.json", "res://levels/open_arena.json"]
	MatchState.start(levels, 3, false)
	GameSettings.draw_window = 0.0
	var game := _start()
	assert_true(game.get_node("ScoreHud").visible)
	game.players[1].kill()
	await get_tree().process_frame
	assert_eq(MatchState.get_score(1), 1, "Player 1 survived and scores")
	assert_eq(MatchState.current_index, 1, "next round uses the next level")
	assert_eq(game.players[0].process_mode, Node.PROCESS_MODE_DISABLED, "the winner is frozen")
	assert_true(game.get_node("RoundResult").visible)


func test_match_win_does_not_advance_level() -> void:
	var levels: Array[String] = ["res://levels/classic.json", "res://levels/open_arena.json"]
	MatchState.start(levels, 1, false)
	GameSettings.draw_window = 0.0
	var game := _start()
	game.players[0].kill()
	await get_tree().process_frame
	assert_eq(MatchState.get_score(2), 1)
	assert_eq(MatchState.current_index, 0)


func test_pause_menu_freezes_the_game() -> void:
	var game := _start()
	var pause_menu: PauseMenu = game.get_node("PauseMenu")
	pause_menu.open()
	assert_true(get_tree().paused)
	assert_false(game.get_node("Arena").can_process(), "arena stops while paused")
	assert_true(pause_menu.can_process(), "pause menu keeps working")
	pause_menu.close()
	assert_false(get_tree().paused)


func test_the_editors_playtest_can_go_back_to_the_editor() -> void:
	SceneRouter._playtest_path = "res://levels/classic.json"
	var game := _start()
	var editor_button: Button = game.get_node("PauseMenu").find_child("EditorButton", true, false)
	SceneRouter._playtest_path = ""
	assert_true(editor_button.visible, "a playtest has Back to Editor")
	var plain := _start()
	assert_false((plain.get_node("PauseMenu").find_child("EditorButton", true, false) as Button).visible,
		"a game that isn't one doesn't")


func test_test_arena_has_all_powerups() -> void:
	var game := _start(TestGameScene)
	var arena: Arena = game.get_node("Arena")
	assert_eq(arena.width, TestLevel.WIDTH)
	assert_eq(arena.powerups.size(), (TestLevel.ALL_POWERUPS.size() + TestLevel.ALL_CURSES.size()
		+ TestLevel.ALL_BLESSINGS.size() + TestLevel.ALL_ITEMS.size()) * 2)


func test_the_large_test_arena_is_solo_and_follows_the_player() -> void:
	var game := _start(preload("res://game/test_game_large.tscn"))
	var arena: Arena = game.get_node("Arena")
	assert_eq(arena.width, TestLevel.LARGE_WIDTH)
	assert_eq(game.players.size(), 1 + TestLevel.LARGE_DUMMIES.size(), "the player and the dummies")
	assert_eq(game.players[0].grid_pos, TestLevel.LARGE_START, "in the pickup hall")
	assert_true(game.players[0].is_local())
	for dummy in game.players.slice(1):
		assert_false(dummy.is_local(), "dummies aren't played")
		assert_has(TestLevel.LARGE_DUMMIES, dummy.grid_pos)
	assert_true(game.camera.follows_players(), "the camera follows")
	assert_eq(arena.powerups.size(), TestLevel.ALL_POWERUPS.size() + TestLevel.ALL_CURSES.size()
		+ TestLevel.ALL_BLESSINGS.size() + TestLevel.ALL_ITEMS.size(), "one of every pickup")
	assert_true(Powerup.on_extra_large_level)


func test_the_large_test_arena_has_every_tile() -> void:
	var level := TestLevel.create_large()
	assert_true(level.extra_large)
	var found := {}
	for layer in LevelData.Layer.size():
		for x in level.width:
			for y in level.height:
				found[level.get_tile(Vector2i(x, y), layer)] = true
	for tile: int in LevelData.Tile.values():
		if tile in [LevelData.Tile.TELEPORTER_2, LevelData.Tile.TELEPORTER_3, LevelData.Tile.TELEPORTER_4,
				LevelData.Tile.POWERUP] or LevelData.is_spawn(tile) and tile > LevelData.Tile.SPAWN_5:
			continue  # (old pads are read as TELEPORTER; pickups are placed by the game)
		assert_true(found.has(tile), LevelData.Tile.keys()[LevelData.Tile.values().find(tile)])


func test_bomb_lost_in_hole_still_returns_its_slot() -> void:
	GameSettings.bomb_reload_time = 0.3
	var game := _start()
	var player: Player = game.players[0]
	player.use_bomb_action()
	assert_eq(player.current_bombs, 1)
	# The bomb disappears without exploding (as when it falls into a hole).
	var arena: Arena = game.get_node("Arena")
	var bomb: Bomb = arena.bombs[player.grid_pos]
	arena.bombs.erase(player.grid_pos)
	bomb.queue_free()
	await wait_seconds(0.4)
	assert_eq(player.current_bombs, 0)


# --- Round end: draw window ------------------------------------------------------

func _start_match(wins_needed: int = 3) -> Game:
	var levels: Array[String] = ["res://levels/classic.json"]
	MatchState.start(levels, wins_needed, false)
	return _start()


func test_survivor_wins_after_draw_window() -> void:
	GameSettings.draw_window = 0.2
	var game := _start()
	game.players[0].kill()
	assert_false(game.game_over, "waiting for a possible draw")
	await wait_seconds(0.3)
	assert_true(game.game_over)
	assert_eq(game.round_winners, [game.players[1]])


func test_deaths_within_window_are_a_draw() -> void:
	GameSettings.draw_window = 0.3
	var game := _start()
	game.players[0].kill()
	await wait_seconds(0.1)
	game.players[1].kill()
	await get_tree().process_frame
	assert_true(game.game_over)
	assert_eq(game.round_winners.size(), 2, "draw between both")
	assert_true(game.get_node("RoundResult").visible)


func test_death_after_window_does_not_change_winner() -> void:
	GameSettings.draw_window = 0.1
	var game := _start()
	game.players[0].kill()
	await wait_seconds(0.2)
	game.players[1].kill()
	assert_eq(game.round_winners, [game.players[1]])


func test_zero_window_decides_at_once() -> void:
	GameSettings.draw_window = 0.0
	var game := _start()
	game.players[0].kill()
	await get_tree().process_frame
	assert_eq(game.round_winners, [game.players[1]])


func test_zero_window_same_frame_deaths_pick_random_winner() -> void:
	GameSettings.draw_window = 0.0
	var game := _start()
	game.players[0].kill()
	game.players[1].kill()  # same frame, e.g. the same explosion
	await get_tree().process_frame
	assert_true(game.game_over)
	assert_eq(game.round_winners.size(), 1, "tie broken at random")


func test_match_draw_without_points() -> void:
	GameSettings.draw_window = 0.3
	GameSettings.draw_awards_points = false
	var game := _start_match()
	game.players[0].kill()
	game.players[1].kill()
	await get_tree().process_frame
	assert_eq(MatchState.get_score(1), 0)
	assert_eq(MatchState.get_score(2), 0)


func test_match_draw_with_points() -> void:
	GameSettings.draw_window = 0.3
	GameSettings.draw_awards_points = true
	var game := _start_match()
	game.players[0].kill()
	game.players[1].kill()
	await get_tree().process_frame
	assert_eq(MatchState.get_score(1), 1)
	assert_eq(MatchState.get_score(2), 1)


func test_draw_points_can_end_match_for_both() -> void:
	GameSettings.draw_window = 0.3
	GameSettings.draw_awards_points = true
	var game := _start_match(1)
	game.players[0].kill()
	game.players[1].kill()
	await get_tree().process_frame
	assert_eq(MatchState.current_index, 0, "match over - level not advanced")
	assert_true(game.get_node("RoundResult").visible)


func test_eight_players_from_the_lobby() -> void:
	Lobby.players.clear()
	for i in 8:
		Lobby.players.append({ "device": Controls.joypad_device(i), "model": 7 - i })
	var game := _start()
	assert_eq(game.players.size(), 8)
	var cells := {}
	for i in 8:
		var player: Player = game.players[i]
		assert_eq(player.get_player_id(), i + 1)
		assert_eq(player.device, "joy%d" % i)
		assert_eq(player.model, 7 - i)
		cells[player.grid_pos] = true
	assert_eq(cells.size(), 8, "everyone spawns on their own tile")


func test_match_hud_lists_every_player() -> void:
	Lobby.add_player()
	var levels: Array[String] = ["res://levels/classic.json"]
	MatchState.start(levels, 3, false)
	var game := _start()
	assert_eq(game.get_node("ScoreHud/Bar/Row/Scores").get_child_count(), 3)


func test_custom_names_are_used() -> void:
	Lobby.set_character(1, Characters.create("Ana")["id"])
	var game := _start()
	assert_eq(game.players[0].get_display_name(), "Green", "no name: color")
	assert_eq(game.players[1].get_display_name(), "Ana")
	game.players[0].kill()
	await wait_seconds(GameSettings.draw_window + 0.1)
	var label: Label = game.get_node("RoundResult").get_node("%WinnerLabel")
	assert_eq(label.text, "Ana wins!")


# --- Player HUD position ------------------------------------------------------------

func test_hud_above_players_by_default() -> void:
	var game := _start()
	var panels: PlayerPanels = game.get_node("PlayerPanels")
	panels._process(0.0)
	var hud: PlayerHud = game.players[0].get_node("Hud")
	hud._process(0.0)
	assert_true(hud.visible)
	assert_false(panels.visible)


func test_hud_in_screen_corners() -> void:
	GameSettings.player_hud_position = GameSettings.HudPosition.SCREEN_CORNERS
	Lobby.add_player()
	var game := _start()
	var panels: PlayerPanels = game.get_node("PlayerPanels")
	panels._process(0.0)
	var hud: PlayerHud = game.players[0].get_node("Hud")
	hud._process(0.0)
	assert_false(hud.visible, "nothing above the players")
	assert_true(panels.visible)
	assert_eq(panels.panel_count(), 3)
	# Each panel goes to the corner nearest its player's spawn point (who
	# starts where is dealt out at random).
	var corners := { Vector2i(1, 1): "top_left", Vector2i(11, 9): "bottom_right", Vector2i(11, 1): "top_right" }
	for player in game.players:
		assert_eq(panels.get_corner(player), corners[player.grid_pos], "Player %d" % player.get_player_id())


func test_hud_setting_off_hides_both() -> void:
	GameSettings.show_player_hud = false
	GameSettings.player_hud_position = GameSettings.HudPosition.SCREEN_CORNERS
	var game := _start()
	var panels: PlayerPanels = game.get_node("PlayerPanels")
	panels._process(0.0)
	assert_false(panels.visible)


func test_huds_start_with_the_right_visibility() -> void:
	# Checked before any frame runs: nothing may flash up for one frame.
	var game := _start()
	assert_false(game.get_node("PlayerPanels").visible, "no corner panels")
	assert_true(game.players[0].get_node("Hud").visible)
	game.queue_free()
	GameSettings.player_hud_position = GameSettings.HudPosition.SCREEN_CORNERS
	var corners := _start()
	assert_true(corners.get_node("PlayerPanels").visible)
	assert_false(corners.players[0].get_node("Hud").visible, "no HUD above players")


# --- Round start countdown -------------------------------------------------------

func test_countdown_holds_players_until_go() -> void:
	var game := _start()
	assert_false(game.round_started)
	for player in game.players:
		assert_false(player.controls_enabled, "waiting for GO")
	await wait_seconds(RoundCountdown.duration() + 0.1)
	assert_true(game.round_started)
	for player in game.players:
		assert_true(player.controls_enabled)


func test_pausing_pauses_the_countdown() -> void:
	var game := _start()
	game.get_node("PauseMenu").open()
	await wait_seconds(RoundCountdown.duration() + 0.1)
	assert_false(game.round_started, "still counting while paused")
	game.get_node("PauseMenu").close()
	await wait_seconds(RoundCountdown.duration() + 0.1)
	assert_true(game.round_started)


func test_no_countdown_when_turned_off() -> void:
	GameSettings.round_countdown = false
	var game := _start()
	assert_true(game.round_started)
	assert_true(game.players[0].controls_enabled)


func test_test_arena_starts_right_away() -> void:
	var game := _start(TestGameScene)
	assert_true(game.round_started)


# --- Round result: press any button to continue -------------------------------------------

func _end_match_round() -> RoundResult:
	MatchState.start(["res://levels/classic.json"] as Array[String], 3, false)
	GameSettings.draw_window = 0.0
	GameSettings.round_countdown = false
	var game := _start()
	game.players[1].kill()
	await get_tree().process_frame
	return game.get_node("RoundResult")


func _button(event: InputEvent) -> InputEvent:
	event.set("pressed", true)
	return event


func test_round_result_continues_on_any_button_after_a_moment() -> void:
	var result: RoundResult = await _end_match_round()
	var continued := [0]
	for connection in result.continue_requested.get_connections():
		result.continue_requested.disconnect(connection["callable"])  # don't really change scene
	result.continue_requested.connect(func() -> void: continued[0] += 1)

	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	result._input(_button(pad))
	assert_eq(continued[0], 0, "too soon: still mashing from the round")
	assert_false(result.get_node("%Hint").visible, "no prompt yet")

	result._continue_from_msec = 0  # the moment has passed
	result._process(0.0)
	assert_true(result.get_node("%Hint").visible)
	assert_true(result.get_node("%Hint").text.begins_with("Press any button to continue"))
	var motion := InputEventJoypadMotion.new()
	motion.axis_value = 1.0
	result._input(motion)
	assert_eq(continued[0], 0, "moving a stick isn't a button")
	result._input(_button(pad))
	assert_eq(continued[0], 1, "a controller button continues")
	result._input(_button(pad))
	assert_eq(continued[0], 1, "only once")


func test_any_key_or_mouse_button_continues() -> void:
	for event: InputEvent in [InputEventKey.new(), InputEventMouseButton.new()]:
		var result: RoundResult = await _end_match_round()
		for connection in result.continue_requested.get_connections():
			result.continue_requested.disconnect(connection["callable"])
		var continued := [false]
		result.continue_requested.connect(func() -> void: continued[0] = true)
		result._continue_from_msec = 0
		result._input(_button(event))
		assert_true(continued[0], event.get_class())
		get_tree().paused = false
		MatchState.end()


func test_match_over_keeps_its_menu_button() -> void:
	MatchState.start(["res://levels/classic.json"] as Array[String], 1, false)
	GameSettings.draw_window = 0.0
	GameSettings.round_countdown = false
	var game := _start()
	game.players[1].kill()
	await get_tree().process_frame
	var result: RoundResult = game.get_node("RoundResult")
	assert_true(result.get_node("%MenuButton").visible)
	assert_false(result.is_accepting_continue(), "no 'any button' at the end of the match")


# --- Round end: letting death animations finish -------------------------------------

## Only `style` is picked for deaths; player 1 blows themselves up, and
## player 2 has a bomb ticking (that should freeze).
func _blow_up_player_one(style: DeathEffect.Style) -> Game:
	GameSettings.draw_window = 0.0
	GameSettings.bomb_fuse_time = 0.3
	GameSettings.explosion_duration = 0.3
	for key: String in DeathEffect.STYLE_SETTINGS.values():
		GameSettings.set(key, 0)
	GameSettings.set(DeathEffect.STYLE_SETTINGS[style], 1)
	var game := _start()
	game.players[0].use_bomb_action()
	return game


func _until_over(game: Game) -> bool:
	var deadline := Time.get_ticks_msec() + 3000
	while not game.game_over and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return game.game_over


func test_death_animation_finishes_before_the_results() -> void:
	var game := _blow_up_player_one(DeathEffect.Style.GHOST)
	var arena: Arena = game.get_node("Arena")
	GameSettings.bomb_fuse_time = 5.0
	game.players[1].use_bomb_action()
	var ticking: Bomb = arena.bombs[game.players[1].grid_pos]
	assert_true(await _until_over(game))
	assert_true(arena.has_death_animations(), "the ghost is still rising")
	assert_false(game.get_node("RoundResult").visible, "no results yet")
	assert_false(get_tree().paused, "the rest of the arena carries on")
	assert_eq(game.players[1].process_mode, Node.PROCESS_MODE_DISABLED, "the winner stands still")
	var fuse := ticking.fuse_left()
	await wait_seconds(0.3)
	assert_almost_eq(ticking.fuse_left(), fuse, 0.001, "the other bomb doesn't tick")
	var deadline := Time.get_ticks_msec() + int(Game.MAX_ANIMATIONS_WAIT * 1000.0) + 1000
	while not game.get_node("RoundResult").visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(game.get_node("RoundResult").visible, "then the results")
	assert_false(arena.has_death_animations(), "after the animation is over")


func test_bodies_lying_there_burst_when_the_round_is_decided() -> void:
	GameSettings.bodies_stay = true
	var game := _blow_up_player_one(DeathEffect.Style.GORE)
	var arena: Arena = game.get_node("Arena")
	assert_true(await _until_over(game))
	assert_false(game.get_node("RoundResult").visible)
	var deadline := Time.get_ticks_msec() + int(Game.MAX_ANIMATIONS_WAIT * 1000.0) + 1000
	while not game.get_node("RoundResult").visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(game.get_node("RoundResult").visible, "the body didn't wait for fire that never comes")
	assert_false(arena.has_death_animations(), "it burst, and everything landed")
	assert_false(arena.get_splatter()._floor.is_empty(), "leaving stains")


func test_results_at_once_when_not_finishing_animations() -> void:
	GameSettings.finish_death_animations = false
	var game := _blow_up_player_one(DeathEffect.Style.GHOST)
	assert_true(await _until_over(game))
	assert_true(game.get_node("RoundResult").visible)
	assert_true(game.get_node("Arena").has_death_animations(), "cut short, as before")


func test_quick_game_result_keys_work_while_frozen() -> void:
	GameSettings.draw_window = 0.0
	var game := _start()
	var result: RoundResult = game.get_node("RoundResult")
	result.restart_requested.disconnect(game._on_restart_requested)  # don't reload the test scene
	var restarts := []
	var pauses := []
	result.restart_requested.connect(func() -> void: restarts.append(true))
	result.pause_requested.connect(func() -> void: pauses.append(true))
	game.players[0].kill()
	await get_tree().process_frame
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	result._input(esc)
	assert_eq(pauses.size(), 1, "Esc opens the menu")
	var pause_menu: PauseMenu = game.get_node("PauseMenu")
	assert_true(pause_menu.visible)
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	result._unhandled_input(accept)
	assert_true(restarts.is_empty(), "not while the menu is open")
	pause_menu.close()
	assert_eq(game.players[1].process_mode, Node.PROCESS_MODE_DISABLED, "closing the menu leaves the players frozen")
	result._unhandled_input(accept)
	assert_eq(restarts.size(), 1, "Space plays again")


func test_fire_kills_nobody_once_the_winner_is_decided() -> void:
	var game := _blow_up_player_one(DeathEffect.Style.GHOST)
	var arena: Arena = game.get_node("Arena")
	assert_true(await _until_over(game))
	var winner := game.players[1]
	arena._burning_cells[winner.grid_pos] = 1  # fire reaches the winner
	await wait_seconds(0.1)
	assert_true(winner.is_alive, "the winner survives fire that reaches them")


func test_esc_on_a_match_round_result_opens_the_menu() -> void:
	MatchState.start(["res://levels/classic.json", "res://levels/open_arena.json"] as Array[String], 3, false)
	GameSettings.draw_window = 0.0
	var game := _start()
	var result: RoundResult = game.get_node("RoundResult")
	var continued := []
	result.continue_requested.connect(func() -> void: continued.append(true))
	game.players[1].kill()
	await wait_seconds(RoundResult.CONTINUE_DELAY + 0.1)
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	result._input(esc)
	assert_true(game.get_node("PauseMenu").visible, "Esc opens the menu (e.g. to quit to the lobby)")
	assert_true(continued.is_empty(), "instead of continuing")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(result.get_node("%Countdown").paused, "the next round waits while the menu is open")
