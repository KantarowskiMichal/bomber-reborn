extends TestCase

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena
var player: Player


## Builds an arena from rows and puts Player 1 on the "1" tile.
func _setup(rows: Array[String]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(arena.get_player_spawn_cell(0))
	arena.register_player(player)


func test_spawn_at_sets_cell_and_position() -> void:
	_setup(["#####", "#..1#", "#####"])
	assert_eq(player.grid_pos, Vector2i(3, 1))
	assert_eq(player.position, Grid.grid_to_world(Vector2i(3, 1)))


func test_identity() -> void:
	_setup(["1"])
	assert_eq(player.get_player_id(), 1)
	assert_eq(player.get_color_name(), "Green")
	player.player_number = Player.PlayerNumber.PLAYER_2
	assert_eq(player.get_player_id(), 2)
	assert_eq(player.get_color_name(), "Blue")


func test_moves_onto_empty_tile() -> void:
	_setup(["#1.#"])
	assert_true(player.try_move(Vector2i.RIGHT))
	assert_eq(player.grid_pos, Vector2i(2, 0))
	assert_eq(player.position, Grid.grid_to_world(Vector2i(2, 0)), "SNAP mode moves instantly")
	assert_eq(player.facing_direction, Vector2i.RIGHT)


func test_walls_block_movement() -> void:
	_setup(["#1s"])
	assert_false(player.try_move(Vector2i.LEFT))
	assert_false(player.try_move(Vector2i.RIGHT))
	assert_eq(player.grid_pos, Vector2i(1, 0))
	assert_eq(player.facing_direction, Vector2i.RIGHT, "still turns to face the wall")


func test_falling_into_hole_kills() -> void:
	_setup(["1o"])
	var died := []
	player.died.connect(func(p: Player) -> void: died.append(p))
	player.try_move(Vector2i.RIGHT)
	assert_false(player.is_alive)
	assert_false(player.visible)
	assert_eq(died, [player])


func test_kill_only_fires_once() -> void:
	_setup(["1"])
	var count := [0]
	player.died.connect(func(_p: Player) -> void: count[0] += 1)
	player.kill()
	player.kill()
	assert_eq(count[0], 1)


func test_ice_starts_and_stops_sliding() -> void:
	_setup(["1ii."])
	player.try_move(Vector2i.RIGHT)
	assert_true(player.is_sliding)
	player.try_move(Vector2i.RIGHT)
	assert_true(player.is_sliding)
	player.try_move(Vector2i.RIGHT)
	assert_false(player.is_sliding, "off the ice")


func test_hitting_a_wall_stops_sliding() -> void:
	_setup(["1i#"])
	player.try_move(Vector2i.RIGHT)
	assert_true(player.is_sliding)
	player.try_move(Vector2i.RIGHT)
	assert_false(player.is_sliding)


func test_bombs_block_players_without_kick() -> void:
	_setup(["1..."])
	arena.place_bomb(Vector2i(1, 0), 1)
	player.has_kick = false
	assert_false(player.try_move(Vector2i.RIGHT))
	assert_eq(player.grid_pos, Vector2i(0, 0))


func test_kick_pushes_bomb_instead_of_moving() -> void:
	_setup(["1..."])
	arena.place_bomb(Vector2i(1, 0), 1)
	player.has_kick = true
	assert_true(player.try_move(Vector2i.RIGHT))
	assert_eq(player.grid_pos, Vector2i(0, 0), "player stays put")
	assert_true(arena.has_bomb_at(Vector2i(2, 0)))


func test_bomb_action_requests_a_bomb() -> void:
	_setup(["1.."])
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void: placed.append(cell))
	player.max_bombs = 1
	player.use_bomb_action()
	assert_eq(placed, [Vector2i(0, 0)])


func test_bomb_limit_is_respected() -> void:
	_setup(["1.."])
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void: placed.append(cell))
	player.max_bombs = 1
	player.increment_bomb_count()
	player.use_bomb_action()
	assert_true(placed.is_empty())
	player.on_bomb_exploded()
	player.use_bomb_action()
	assert_eq(placed.size(), 1)


func test_bomb_count_never_goes_negative() -> void:
	_setup(["1"])
	player.on_bomb_exploded()
	assert_eq(player.current_bombs, 0)


func test_throw_when_standing_on_bomb() -> void:
	_setup(["1....."])
	arena.place_bomb(Vector2i(0, 0), 1)
	player.has_throw = true
	player.facing_direction = Vector2i.RIGHT
	player.use_bomb_action()
	assert_false(arena.has_bomb_at(Vector2i(0, 0)), "bomb was thrown")


func test_move_cooldown_modifiers() -> void:
	_setup(["1"])
	var base := GameSettings.player_move_cooldown
	assert_almost_eq(player.get_move_cooldown(), base)
	player.speed_multiplier = 0.75
	assert_almost_eq(player.get_move_cooldown(), base * 0.75)
	player.is_sliding = true
	assert_almost_eq(player.get_move_cooldown(), base * 0.75 * Player.ICE_SLIDE_MULTIPLIER)
	player.is_sliding = false
	player.apply_curse(Player.CurseType.SPEED)
	assert_almost_eq(player.get_move_cooldown(), base * 0.75 * Player.CURSE_SPEED_MULTIPLIER)


func test_invert_curse_flips_input() -> void:
	_setup(["1"])
	assert_eq(player.apply_curse_to_direction(Vector2i.UP), Vector2i.UP)
	player.apply_curse(Player.CurseType.INVERT)
	assert_eq(player.apply_curse_to_direction(Vector2i.UP), Vector2i.DOWN)


func test_curse_expires() -> void:
	_setup(["1"])
	player.apply_curse(Player.CurseType.INVERT)
	assert_true(player.has_active_curse())
	player._process(GameSettings.curse_duration + 0.1)
	assert_false(player.has_active_curse())


func test_starting_stats_come_from_settings() -> void:
	_setup(["1"])
	GameSettings.starting_max_bombs = 3
	GameSettings.starting_bomb_range = 4
	GameSettings.starting_has_kick = true
	player.apply_starting_stats()
	assert_eq(player.max_bombs, 3)
	assert_eq(player.bomb_range, 4)
	assert_true(player.has_kick)
	assert_false(player.has_throw)


func test_shapes() -> void:
	assert_eq(PlayerShapes.star(10).size(), 10)
	assert_eq(PlayerShapes.triangle(10).size(), 3)
	assert_eq(PlayerShapes.for_player(3, 10).size(), 6)
	assert_eq(PlayerShapes.for_player(4, 10).size(), 12)
	for point in PlayerShapes.for_player(1, 10):
		assert_true(point.length() <= 10.001)
