extends TestCase
## Lives (GameSettings.starting_lives): killed with a life to spare, a
## player loses one and comes back on a safe tile, unhurtable for a moment,
## keeping their power-ups. Extra life power-ups add more.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const GameScene := preload("res://game/game.tscn")

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.starting_lives = 2
	GameSettings.lives_respawn_delay = 0.2
	GameSettings.lives_respawn_invulnerability = 3.0


func _build() -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#########", "#.......#", "#.......#", "#.......#", "#########"]))
	player = PlayerScene.instantiate()
	player.player_id = 1
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	player.apply_starting_stats()


func test_everyone_starts_with_the_lives_set() -> void:
	_build()
	assert_eq(player.lives, 2)


func test_losing_a_life_keeps_them_in_the_round_and_brings_them_back() -> void:
	_build()
	player.max_bombs = 3
	player.has_kick = true
	player.apply_curse(Player.CurseType.INVERT)
	var died := [false]
	player.died.connect(func(_p: Player) -> void: died[0] = true)
	arena.kill_player(player, Vector2.ZERO)
	assert_false(died[0], "not out of the round")
	assert_true(player.is_respawning)
	assert_false(player.is_alive, "out of sight for now")
	assert_eq(player.lives, 1)
	assert_true(arena.powerups.is_empty(), "nothing dropped")
	await wait_seconds(0.3)
	assert_true(player.is_alive, "back")
	assert_false(player.is_respawning)
	assert_true(player.is_invulnerable(), "can't be hurt for a moment")
	assert_eq(player.max_bombs, 3, "power-ups kept")
	assert_true(player.has_kick)
	assert_false(player.has_active_curse(), "the curse is over")


func test_they_come_back_somewhere_safe() -> void:
	_build()
	arena.place_bomb(Vector2i(4, 2), 3)
	arena.kill_player(player, Vector2.ZERO)
	await wait_seconds(0.3)
	assert_false(arena.is_in_bomb_reach(player.grid_pos), "out of the bomb's reach")


func test_the_last_life_is_the_end() -> void:
	GameSettings.starting_lives = 1
	_build()
	var died := [false]
	player.died.connect(func(_p: Player) -> void: died[0] = true)
	arena.kill_player(player, Vector2.ZERO)
	assert_true(died[0])
	assert_false(player.is_respawning)


func test_an_extra_life_adds_one_up_to_the_most() -> void:
	GameSettings.max_lives = 3
	_build()
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.LIFE).try_collect(player)
	assert_eq(player.lives, 3)
	arena.spawn_powerup(Vector2i(3, 1), Powerup.Type.LIFE).try_collect(player)
	assert_eq(player.lives, 3, "no more than the most")


func test_no_limit_by_default() -> void:
	GameSettings.starting_lives = 1
	_build()
	for x in range(2, 6):
		arena.spawn_powerup(Vector2i(x, 1), Powerup.Type.LIFE).try_collect(player)
	assert_eq(player.lives, 5)


func test_the_round_goes_on_while_a_player_comes_back() -> void:
	GameSettings.draw_window = 0.0
	var game: Game = add_temp(GameScene.instantiate())
	await get_tree().process_frame
	game.players[0].kill()
	await get_tree().process_frame
	assert_false(game.game_over, "they've a life left")
	game.players[1].lives = 1
	game.players[1].kill()
	await get_tree().process_frame
	assert_true(game.game_over)
	assert_eq(game.round_winners, [game.players[0]], "the one coming back wins")


func test_starting_powers_are_not_dropped_on_death() -> void:
	GameSettings.starting_speed_powerups = 2
	GameSettings.starting_has_pierce = true
	GameSettings.starting_has_radar = true
	var player: Player = add_temp(preload("res://game/player/player.tscn").instantiate())
	player.apply_starting_stats()
	assert_almost_eq(player.speed_bonus, 2 * GameSettings.speed_powerup_bonus)
	assert_true(player.has_pierce)
	assert_true(player.has_radar)
	assert_eq(player.collected_powerups(), [] as Array[Powerup.Type], "theirs from the start: not picked up")
