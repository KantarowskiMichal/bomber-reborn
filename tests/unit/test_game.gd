extends TestCase
## Integration tests: a whole Game scene, as the menus start it.

const GameScene := preload("res://game/game.tscn")
const TestGameScene := preload("res://game/test_game.tscn")


func _start(scene: PackedScene = GameScene) -> Game:
	return add_temp(scene.instantiate())


func test_quick_game_spawns_two_players_in_corners() -> void:
	var game := _start()
	assert_eq(game.players.size(), 2)
	assert_eq(game.players[0].grid_pos, Vector2i(1, 1))
	assert_eq(game.players[1].grid_pos, Vector2i(11, 9))
	assert_false(game.get_node("ScoreHud").visible, "no score bar outside a match")


func test_players_get_starting_stats_and_colors() -> void:
	GameSettings.starting_max_bombs = 2
	var game := _start()
	for player in game.players:
		assert_eq(player.max_bombs, 2)
		assert_eq(player.player_color, Player.COLORS[player.get_player_id()])


func test_custom_level_spawns_are_used() -> void:
	GameSettings.custom_level_path = "res://levels/classic.json"
	var game := _start()
	var level := LevelData.load_file("res://levels/classic.json")
	assert_eq(game.players[0].grid_pos, level.get_spawn_points()[0])
	assert_eq(game.players[1].grid_pos, level.get_spawn_points()[1])


func test_missing_level_falls_back_to_random_arena() -> void:
	GameSettings.custom_level_path = "user://levels/__missing__.json"
	var game := _start()
	assert_eq(game.players.size(), 2)
	assert_eq(game.get_node("Arena").width, LevelData.DEFAULT_WIDTH)


func test_quick_game_round_ends_when_a_player_dies() -> void:
	var game := _start()
	game.players[0].kill()
	assert_true(game.game_over)
	assert_true(game.get_node("RoundResult").visible)
	assert_false(get_tree().paused, "quick game isn't paused, Space restarts")


func test_match_round_awards_point_and_advances_level() -> void:
	var levels: Array[String] = ["res://levels/classic.json", "res://levels/open_arena.json"]
	MatchState.start(levels, 3, false)
	var game := _start()
	assert_true(game.get_node("ScoreHud").visible)
	game.players[1].kill()
	assert_eq(MatchState.get_score(1), 1, "Player 1 survived and scores")
	assert_eq(MatchState.current_index, 1, "next round uses the next level")
	assert_true(get_tree().paused)
	assert_true(game.get_node("RoundResult").visible)


func test_match_win_does_not_advance_level() -> void:
	var levels: Array[String] = ["res://levels/classic.json", "res://levels/open_arena.json"]
	MatchState.start(levels, 1, false)
	var game := _start()
	game.players[0].kill()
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


func test_test_arena_has_all_powerups() -> void:
	var game := _start(TestGameScene)
	var arena: Arena = game.get_node("Arena")
	assert_eq(arena.width, TestLevel.WIDTH)
	assert_eq(arena.powerups.size(), TestLevel.ALL_POWERUPS.size() * 2)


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
