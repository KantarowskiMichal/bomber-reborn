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
	player.player_id = 5
	player.set_model(2)
	assert_eq(player.get_player_id(), 5)
	assert_eq(player.get_color_name(), "Red")
	assert_eq(player.player_color, PlayerModels.get_color(2))


func test_device_picks_input_actions() -> void:
	_setup(["1"])
	player.device = "kb_ijkl"
	assert_eq(player._action("bomb"), &"kb_ijkl_bomb")
	player.device = "joy3"
	assert_eq(player._action("bomb"), &"joy3_bomb", "changing device clears the cache")

func test_moves_onto_empty_tile() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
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
	await wait_seconds(GameSettings.bomb_move_delay * 0.5 + 0.02)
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
	player.free_bomb_slot()
	player.use_bomb_action()
	assert_eq(placed.size(), 1)


func test_bomb_count_never_goes_negative() -> void:
	_setup(["1"])
	player.free_bomb_slot()
	assert_eq(player.current_bombs, 0)


func test_bomb_slot_returns_after_reload_time() -> void:
	_setup(["1"])
	GameSettings.bomb_reload_time = 0.2
	GameSettings.bomb_fuse_time = 5.0  # independent of the fuse
	player.increment_bomb_count()
	assert_eq(player.current_bombs, 1)
	await wait_seconds(0.1)
	assert_eq(player.current_bombs, 1, "still in use")
	await wait_seconds(0.15)
	assert_eq(player.current_bombs, 0, "back after the reload time")


func test_throw_when_standing_on_bomb() -> void:
	_setup(["1....."])
	arena.place_bomb(Vector2i(0, 0), 1)
	player.has_throw = true
	player.facing_direction = Vector2i.RIGHT
	player.use_bomb_action()
	assert_false(arena.has_bomb_at(Vector2i(0, 0)), "bomb was thrown")


func test_deflect_bomb_flying_over_player() -> void:
	_setup([".1....", "......", "......"])
	GameSettings.bomb_fly_delay = 0.05
	GameSettings.bomb_throw_distance = 3
	arena.place_bomb(Vector2i(0, 0), 1)
	arena.throw_bomb(Vector2i(0, 0), Vector2i.RIGHT)
	assert_null(arena.get_flying_bomb_at(Vector2i(1, 0)), "not over the player's tile yet")
	await wait_seconds(GameSettings.bomb_fly_delay * 0.5 + 0.01)
	var bomb := arena.get_flying_bomb_at(Vector2i(1, 0))
	assert_not_null(bomb, "bomb is over the player's tile")
	player.has_throw = true
	player.facing_direction = Vector2i.DOWN
	player.use_bomb_action()
	assert_eq(player.current_bombs, 0, "deflecting doesn't place a bomb")
	await wait_seconds(0.4)
	assert_eq(bomb.grid_pos, Vector2i(1, 2), "sent the way the player faces")


func test_no_deflect_without_throw() -> void:
	_setup([".1....", "......"])
	GameSettings.bomb_fly_delay = 0.05
	arena.place_bomb(Vector2i(0, 0), 1)
	arena.throw_bomb(Vector2i(0, 0), Vector2i.RIGHT)
	await wait_seconds(GameSettings.bomb_fly_delay * 0.5 + 0.01)
	var bomb := arena.get_flying_bomb_at(Vector2i(1, 0))
	assert_not_null(bomb, "over the player's tile")
	player.facing_direction = Vector2i.DOWN
	player.use_bomb_action()
	await wait_seconds(0.4)
	assert_ne(bomb.grid_pos.y, 2, "kept flying right")
	assert_eq(bomb.grid_pos.y, 0)


func test_bombs_curse_only_drops_bombs() -> void:
	_setup(["1....."])
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void: placed.append(cell))
	arena.place_bomb(Vector2i(0, 0), 1)
	player.has_throw = true
	player.facing_direction = Vector2i.RIGHT
	player.apply_curse(Player.CurseType.BOMBS)
	player._handle_curse_effects(0.0)
	assert_true(arena.has_bomb_at(Vector2i(0, 0)), "the bomb we stand on isn't thrown")
	assert_true(placed.is_empty())
	player.spawn_at(Vector2i(3, 0))
	player.max_bombs = 1
	player._handle_curse_effects(GameSettings.curse_bombs_interval)
	assert_eq(placed, [Vector2i(3, 0)], "drops a bomb when the tile is free")


func test_a_bomb_pushed_into_cant_be_walked_through() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_setup(["1...."])
	var bomb := arena.place_bomb(Vector2i(2, 0), 1)
	player.free_move(Vector2.ZERO, 1.0 / 60.0)  # sees it lying there
	# Ends up overlapping it without it appearing there (pushed in at speed,
	# or the bomb slid up next to us).
	player.position = bomb.position - Vector2(40, 0)
	var start := player.position
	for i in 60:
		player.free_move(Vector2.RIGHT, 1.0 / 60.0)
	assert_eq(player.grid_pos, Vector2i(1, 0), "can't walk through it")
	assert_true(player.position.x <= start.x + 0.01, "no further in (no kick)")


func test_a_bomb_placed_under_you_is_passable() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_setup(["1...."])
	arena.place_bomb(Vector2i(0, 0), 1)
	for i in 60:
		player.free_move(Vector2.RIGHT, 1.0 / 60.0)
	assert_true(player.grid_pos.x >= 1, "walked off it")


func test_only_a_players_tile_stops_a_sliding_bomb() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_setup(["1...."])
	player.position = Grid.grid_to_world(Vector2i(0, 0)) + Vector2(30, 0)  # leaning far into (1, 0)
	assert_true(arena.can_bomb_move_to(Vector2i(1, 0)), "only part of us is there")
	assert_false(arena.can_bomb_move_to(Vector2i(0, 0)), "our own tile")


## The bombs curse with a game placing the bombs it drops (as the Game does).
func _bombs_cursed(thrown: bool) -> void:
	GameSettings.curse_bombs_thrown = thrown
	player.bomb_placed.connect(func(cell: Vector2i) -> void:
		if arena.place_bomb(cell, player.bomb_range):
			player.increment_bomb_count())
	player.max_bombs = 3
	player.facing_direction = Vector2i.RIGHT
	player.apply_curse(Player.CurseType.BOMBS)


func _flying_bombs() -> Array:
	return arena.get_children().filter(func(child: Node) -> bool: return child is Bomb and child.is_flying)


func test_bombs_curse_throws_each_bomb_at_once_with_throw() -> void:
	_setup(["1......."])
	_bombs_cursed(true)
	player.has_throw = true
	player._handle_curse_effects(0.0)
	assert_false(arena.has_bomb_at(Vector2i(0, 0)), "not left lying there")
	var flying := _flying_bombs()
	assert_eq(flying.size(), 1, "thrown")
	assert_eq((flying[0] as Bomb)._fly_direction, Vector2i.RIGHT, "the way the player faces")
	assert_eq(player.current_bombs, 1, "counts as one of theirs")


func test_bombs_curse_throws_nothing_without_throw() -> void:
	_setup(["1......."])
	_bombs_cursed(true)
	player._handle_curse_effects(0.0)
	assert_true(arena.has_bomb_at(Vector2i(0, 0)), "lies where it was dropped")
	assert_true(_flying_bombs().is_empty())


func test_bombs_curse_drops_bombs_when_the_setting_is_off() -> void:
	_setup(["1......."])
	_bombs_cursed(false)
	player.has_throw = true
	player._handle_curse_effects(0.0)
	assert_true(arena.has_bomb_at(Vector2i(0, 0)), "lies where it was dropped")


func test_bombs_curse_never_deflects() -> void:
	GameSettings.bomb_fly_delay = 0.05
	_setup([".1......", "........"])
	arena.place_bomb(Vector2i(0, 0), 1)
	arena.throw_bomb(Vector2i(0, 0), Vector2i.RIGHT)
	await wait_seconds(GameSettings.bomb_fly_delay * 0.5 + 0.01)
	var bomb := arena.get_flying_bomb_at(Vector2i(1, 0))
	assert_not_null(bomb, "flying over the player")
	_bombs_cursed(true)
	player.has_throw = true
	player.facing_direction = Vector2i.DOWN
	player._handle_curse_effects(0.0)
	assert_eq(bomb._fly_direction, Vector2i.RIGHT, "not batted away")


func test_bombs_curse_drops_one_every_interval() -> void:
	GameSettings.curse_bombs_interval = 1.0
	_setup(["1......."])
	_bombs_cursed(false)
	player._handle_curse_effects(0.0)
	assert_eq(player.current_bombs, 1, "the first at once")
	player.spawn_at(Vector2i(2, 0))
	player._handle_curse_effects(0.6)
	assert_eq(player.current_bombs, 1, "not yet")
	player._handle_curse_effects(0.5)
	assert_eq(player.current_bombs, 2, "after the interval")


func test_bombs_curse_drops_a_due_bomb_as_soon_as_theres_one() -> void:
	GameSettings.curse_bombs_interval = 1.0
	_setup(["1......."])
	_bombs_cursed(false)
	player.max_bombs = 1
	player._handle_curse_effects(0.0)
	assert_eq(player.current_bombs, 1)
	player.spawn_at(Vector2i(2, 0))
	player._handle_curse_effects(1.5)
	assert_eq(player.current_bombs, 1, "due, but no bomb to drop")
	player.free_bomb_slot()
	player._handle_curse_effects(0.01)
	assert_true(arena.has_bomb_at(Vector2i(2, 0)), "dropped the moment there's one")
	player.free_bomb_slot()
	player.spawn_at(Vector2i(4, 0))
	player._handle_curse_effects(0.5)
	assert_false(arena.has_bomb_at(Vector2i(4, 0)), "then the full wait again")
	player._handle_curse_effects(0.6)
	assert_true(arena.has_bomb_at(Vector2i(4, 0)))


func test_no_dropping_bombs_by_hand_with_the_bombs_curse() -> void:
	_setup(["1......."])
	_bombs_cursed(false)
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void: placed.append(cell))
	player.use_bomb_action()
	assert_true(placed.is_empty(), "the button doesn't drop one")
	player.clear_curses()
	player.use_bomb_action()
	assert_eq(placed.size(), 1, "it does again once the curse is over")


func test_speed_and_cooldown() -> void:
	_setup(["1"])
	GameSettings.player_speed = 4.0
	assert_almost_eq(player.get_speed(), 4.0)
	assert_almost_eq(player.get_move_cooldown(), 0.25)

	player.speed_bonus = 1.0
	assert_almost_eq(player.get_speed(), 5.0, 0.0001, "power-ups add speed")
	assert_almost_eq(player.get_move_cooldown(), 0.2)

	player.is_sliding = true
	assert_almost_eq(player.get_move_cooldown(), 0.2 * Player.ICE_SLIDE_MULTIPLIER)
	player.is_sliding = false


func test_speed_curse_sets_fixed_speed() -> void:
	_setup(["1"])
	GameSettings.curse_speed = 8.0
	player.speed_bonus = 3.0
	player.apply_curse(Player.CurseType.SPEED)
	assert_almost_eq(player.get_speed(), 8.0, 0.0001, "ignores power-ups")
	GameSettings.player_speed = 20.0
	assert_almost_eq(player.get_speed(), 8.0, 0.0001, "and the base speed")


func test_invert_curse_flips_input() -> void:
	_setup(["1"])
	assert_eq(player.apply_curse_to_direction(Vector2.UP), Vector2.UP)
	player.apply_curse(Player.CurseType.INVERT)
	assert_eq(player.apply_curse_to_direction(Vector2(1, -1)), Vector2(-1, 1))


func test_curse_expires() -> void:
	_setup(["1"])
	player.apply_curse(Player.CurseType.INVERT)
	assert_true(player.has_active_curse())
	player._process(Player.curse_duration(Player.CurseType.INVERT) + 0.1)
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
	assert_eq(PlayerShapes.by_name("hexagon", 10).size(), 6)
	assert_eq(PlayerShapes.by_name("unknown", 10).size(), 12, "falls back to a circle")
	for shape in PlayerShapes.NAMES:
		for point in PlayerShapes.by_name(shape, 10):
			assert_true(point.length() <= 10.001, "%s fits in its circle" % shape)


# --- FREE movement ------------------------------------------------------------

## Runs free_move for `seconds` in 1/60 s frames.
func _free_move_for(input: Vector2, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		player.free_move(input, 1.0 / 60.0)


func _hitbox_radius() -> float:
	return GameSettings.player_hitbox_size * 0.5


func test_to_cardinal() -> void:
	assert_eq(Player.to_cardinal(Vector2.ZERO), Vector2i.ZERO)
	assert_eq(Player.to_cardinal(Vector2(1, 0)), Vector2i.RIGHT)
	assert_eq(Player.to_cardinal(Vector2(0.9, 0.3)), Vector2i.RIGHT, "dominant axis wins")
	assert_eq(Player.to_cardinal(Vector2(1, -1).normalized()), Vector2i.UP, "ties go vertical")
	assert_eq(Player.to_cardinal(Vector2(-1, 1).normalized()), Vector2i.DOWN)


func test_free_moves_diagonally() -> void:
	_setup([".....", ".....", "..1..", ".....", "....."])
	var start := player.position
	_free_move_for(Vector2(1, 1).normalized(), 0.05)
	var moved := player.position - start
	assert_true(moved.x > 0.0 and moved.y > 0.0, "moved down-right: %s" % moved)
	assert_almost_eq(moved.x, moved.y)
	assert_eq(player.facing_direction, Vector2i.DOWN, "diagonal facing snaps to vertical")


func test_free_stops_instantly_on_normal_ground() -> void:
	_setup(["..1.."])
	_free_move_for(Vector2.RIGHT, 0.05)
	var stopped_at := player.position
	_free_move_for(Vector2.ZERO, 0.1)
	assert_eq(player.velocity, Vector2.ZERO)
	assert_eq(player.position, stopped_at)


func test_free_slides_along_wall_when_pushing_diagonally() -> void:
	_setup(["#######", "#..1..#", "#######"])
	var start := player.position
	_free_move_for(Vector2(1, -1).normalized(), 0.1)
	assert_almost_eq(player.position.y, 64.0 + _hitbox_radius(), 0.001, "pressed against the top wall")
	assert_true(player.position.x > start.x, "still moving right along the wall")
	assert_eq(player.velocity.y, 0.0, "wall cancels the blocked axis")


func test_free_never_overlaps_a_corner() -> void:
	_setup([".#.", "..1", "..."])
	# Push up-left into the wall's bottom-right corner for a while.
	_free_move_for(Vector2(-1, -1).normalized(), 0.5)
	var corner := Vector2(128, 64)
	assert_true(player.position.distance_to(corner) >= _hitbox_radius() - 0.01)


func test_ice_keeps_momentum_without_input() -> void:
	_setup(["iiiiiiiii1"])
	player.spawn_at(Vector2i(1, 0))
	player.velocity = Vector2(200, 0)
	var start := player.position
	player.free_move(Vector2.ZERO, 1.0 / 60.0)
	assert_true(player.velocity.x > 150.0, "barely slowed down: %s" % player.velocity)
	assert_true(player.position.x > start.x, "still gliding")


func test_ice_steering_is_gradual() -> void:
	_setup(["iiiii", "iiiii", "iiiii", "iiiii", "1iiii"])
	player.spawn_at(Vector2i(2, 2))
	player.velocity = Vector2(200, 0)
	player.free_move(Vector2.DOWN, 1.0 / 60.0)
	assert_true(player.velocity.x > 150.0, "keeps most sideways speed")
	assert_true(player.velocity.y > 0.0 and player.velocity.y < 50.0, "slowly turns down")


func test_free_hole_kills() -> void:
	_setup(["1o"])
	_free_move_for(Vector2.RIGHT, 0.5)
	assert_false(player.is_alive)


## Bomb hitbox edge facing the player, for a bomb in `cell` approached from the left.
func _bomb_left_edge(cell: Vector2i) -> float:
	return arena.bombs[cell].get_hitbox_rect().position.x


func test_free_kick_on_collision() -> void:
	_setup(["1.......#"])
	player.has_kick = true
	var bomb := arena.place_bomb(Vector2i(2, 0), 1)
	player.free_move(Vector2.RIGHT, 1.0 / 60.0)
	assert_false(bomb.is_moving, "not touching yet")
	_free_move_for(Vector2.RIGHT, 1.0)
	assert_true(bomb.is_moving, "kicked once the hitboxes met")
	assert_eq(bomb._move_direction, Vector2i.RIGHT)


func test_free_kick_does_not_round_corners() -> void:
	_setup(["1.......#", "........."])
	player.has_kick = true
	player.position.y += 28.0  # only clips the bomb's corner
	var y := player.position.y
	arena.place_bomb(Vector2i(2, 0), 1)
	_free_move_for(Vector2.RIGHT, 0.3)
	assert_eq(player.position.y, y, "no sideways jerk when kicking")


func test_free_kick_when_moving_diagonally() -> void:
	_setup(["1.......", "........", "........"])
	player.has_kick = true
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	# Left of the bomb, a little below its center, moving up-right: we run
	# into its left side, so it's kicked right.
	player.position = bomb.position + Vector2(-50, 10)
	player.grid_pos = Grid.world_to_grid(player.position)
	_free_move_for(Vector2(1, -1).normalized(), 0.5)
	assert_true(bomb.is_moving)
	assert_eq(bomb._move_direction, Vector2i.RIGHT)


func test_free_kick_direction_comes_from_collision_side() -> void:
	_setup(["........", "........", "1......."])
	player.has_kick = true
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	# Left of the bomb and a bit above it, moving straight down: we hit the
	# bomb's top-left corner from its left side, so it's kicked right.
	var away := 24.0 + _hitbox_radius() * 0.9  # just clear of the bomb's corner
	player.position = bomb.position - Vector2(away, away)
	player.grid_pos = Grid.world_to_grid(player.position)
	_free_move_for(Vector2.DOWN, 0.2)
	assert_true(bomb.is_moving)
	assert_eq(bomb._move_direction, Vector2i.RIGHT)


func test_free_no_kick_without_room_behind_bomb() -> void:
	_setup(["1..#"])
	player.has_kick = true
	var bomb := arena.place_bomb(Vector2i(2, 0), 1)
	_free_move_for(Vector2.RIGHT, 1.0)
	assert_false(bomb.is_moving)
	assert_almost_eq(player.position.x, _bomb_left_edge(Vector2i(2, 0)) - _hitbox_radius(), 0.001)


func test_free_rounds_corner_of_unkickable_bomb() -> void:
	_setup(["1.......", "........"])
	var bomb := arena.place_bomb(Vector2i(2, 0), 1)
	player.position.y += 28.0
	var y := player.position.y
	_free_move_for(Vector2.RIGHT, 1.0)
	assert_false(bomb.is_moving)
	assert_true(player.position.y > y, "slid down around the bomb's corner")


func test_free_walking_off_own_bomb_is_smooth() -> void:
	_setup(["#######", "#..1..#", "#######"])
	var bomb := arena.place_bomb(player.grid_pos, 1)
	var max_step := float(Grid.TILE_SIZE) / player.get_move_cooldown() / 60.0
	var last := player.position
	for i in 30:
		player.free_move(Vector2.RIGHT, 1.0 / 60.0)
		assert_true(player.position.distance_to(last) <= max_step + 0.001,
			"jerked %s px in one frame" % player.position.distance_to(last))
		last = player.position
	assert_true(player.grid_pos.x > bomb.grid_pos.x, "left the bomb's cell")
	# Once clear of it, the bomb is solid again.
	_free_move_for(Vector2.LEFT, 0.5)
	assert_almost_eq(player.position.x, bomb.get_hitbox_rect().end.x + _hitbox_radius(), 0.001)


func test_free_without_kick_bomb_blocks() -> void:
	_setup(["1.."])
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	_free_move_for(Vector2.RIGHT, 0.3)
	assert_false(bomb.is_moving)
	assert_almost_eq(player.position.x, _bomb_left_edge(Vector2i(1, 0)) - _hitbox_radius(), 0.001)


# --- Grid modes: tap vs hold ----------------------------------------------------

## Lets the move cooldown run out, as if enough time had passed.
func _end_cooldown() -> void:
	player._move_timer = 0.0


func test_hold_to_move_is_default() -> void:
	assert_true(GameSettings.hold_to_move)


func test_tap_moves_one_step_per_press() -> void:
	GameSettings.hold_to_move = false
	_setup(["1....."])
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(1, 0))
	_end_cooldown()
	player.grid_move(Vector2.RIGHT, Vector2i.ZERO)  # still held, not pressed again
	assert_eq(player.grid_pos, Vector2i(1, 0), "holding doesn't keep moving")
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(2, 0))


func test_tap_during_cooldown_is_not_lost() -> void:
	GameSettings.hold_to_move = false
	_setup(["1....."])
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	player.grid_move(Vector2.ZERO, Vector2i.RIGHT)  # pressed again too early
	assert_eq(player.grid_pos, Vector2i(1, 0))
	_end_cooldown()
	player.grid_move(Vector2.ZERO, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(2, 0), "queued press runs after the cooldown")


func test_hold_setting_keeps_moving() -> void:
	_setup(["1....."])
	GameSettings.hold_to_move = true
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	_end_cooldown()
	player.grid_move(Vector2.RIGHT, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(2, 0))


func test_speed_curse_forces_hold_to_move() -> void:
	_setup(["1....."])
	player.apply_curse(Player.CurseType.SPEED)
	assert_true(player.can_hold_to_move())
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	_end_cooldown()
	player.grid_move(Vector2.RIGHT, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(2, 0))


func test_ice_slide_continues_without_input_in_tap_mode() -> void:
	_setup(["1iii."])
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	assert_true(player.is_sliding)
	for i in 4:
		_end_cooldown()
		player.grid_move(Vector2.ZERO, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(4, 0), "slid to the end of the ice")


func test_cell_marker_follows_grid_pos() -> void:
	_setup(["1..."])
	var marker: CellMarker = player.get_node("CellMarker")
	assert_eq(marker.position, Grid.grid_to_world_corner(Vector2i(0, 0)))
	player.set_color(Color.RED)
	assert_eq(marker.color, Color.RED)
	player.try_move(Vector2i.RIGHT)
	player._process(0.0)
	assert_eq(marker.global_position, Grid.grid_to_world_corner(Vector2i(1, 0)))


# --- SMOOTH mode: the step counts once the player is halfway -------------------

## Starts a SMOOTH step right (as grid_move would) and returns its duration.
func _start_smooth_step_right() -> float:
	GameSettings.movement_mode = GameSettings.MovementMode.SMOOTH
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	return player.get_move_cooldown()


func test_smooth_switches_cell_halfway() -> void:
	_setup(["1...."])
	var step_time := _start_smooth_step_right()
	player._update_smooth_movement(step_time * 0.4)
	assert_eq(player.grid_pos, Vector2i(0, 0), "not halfway yet")
	player._update_smooth_movement(step_time * 0.15)
	assert_eq(player.grid_pos, Vector2i(1, 0), "past halfway")
	player._update_smooth_movement(step_time)
	assert_eq(player.position, Grid.grid_to_world(Vector2i(1, 0)))


func test_smooth_hole_kills_only_halfway() -> void:
	_setup(["1o"])
	var step_time := _start_smooth_step_right()
	player._update_smooth_movement(step_time * 0.4)
	assert_true(player.is_alive, "still on the edge")
	player._update_smooth_movement(step_time * 0.2)
	assert_false(player.is_alive)


func test_smooth_step_cancelled_if_cell_gets_blocked() -> void:
	_setup(["1...."])
	var step_time := _start_smooth_step_right()
	player._update_smooth_movement(step_time * 0.3)
	arena.place_bomb(Vector2i(1, 0), 1)  # e.g. a kicked bomb slid in
	player._update_smooth_movement(step_time * 0.3)
	assert_eq(player.grid_pos, Vector2i(0, 0))
	player._update_smooth_movement(step_time)
	assert_eq(player.position, Grid.grid_to_world(Vector2i(0, 0)), "walked back")


# --- FREE mode: conveyors push players ----------------------------------------

func _push_speed() -> float:
	return GameSettings.conveyor_player_push * Grid.TILE_SIZE


func _walk_speed() -> float:
	return player.get_speed() * Grid.TILE_SIZE


func test_conveyor_pushes_standing_player() -> void:
	_setup(["1>>>>>>"])
	player.spawn_at(Vector2i(2, 0))
	var start := player.position
	player.free_move(Vector2.ZERO, 0.1)
	assert_almost_eq(player.velocity.x, _push_speed())
	assert_true(player.position.x > start.x, "drifted along the belt")


func test_conveyor_slows_walking_against_it() -> void:
	_setup(["1<<<<<<"])
	player.spawn_at(Vector2i(2, 0))
	player.free_move(Vector2.RIGHT, 0.01)
	assert_almost_eq(player.velocity.x, _walk_speed() - _push_speed(), 0.01)


func test_conveyor_speeds_up_walking_with_it() -> void:
	_setup(["1>>>>>>"])
	player.spawn_at(Vector2i(2, 0))
	player.free_move(Vector2.RIGHT, 0.01)
	assert_almost_eq(player.velocity.x, _walk_speed() + _push_speed(), 0.01)


func test_conveyor_push_adds_sideways_to_walking() -> void:
	_setup([".....", "1^^^.", "....."])
	player.spawn_at(Vector2i(1, 1))
	player.free_move(Vector2.RIGHT, 0.01)
	assert_almost_eq(player.velocity.x, _walk_speed(), 0.01)
	assert_almost_eq(player.velocity.y, -_push_speed(), 0.01)


func test_no_push_off_conveyor_or_when_disabled() -> void:
	_setup(["1..>>"])
	player.free_move(Vector2.ZERO, 0.1)
	assert_eq(player.velocity, Vector2.ZERO)
	GameSettings.conveyor_player_push = 0.0
	player.spawn_at(Vector2i(3, 0))
	player.free_move(Vector2.ZERO, 0.1)
	assert_eq(player.velocity, Vector2.ZERO)


func test_conveyor_push_stops_at_wall() -> void:
	_setup(["1>>#"])
	player.spawn_at(Vector2i(2, 0))
	_free_move_for(Vector2.ZERO, 2.0)
	assert_almost_eq(player.position.x, 3 * Grid.TILE_SIZE - _hitbox_radius(), 0.001)


# --- HUD data ----------------------------------------------------------------------

func test_bomb_reload_progress() -> void:
	_setup(["1"])
	GameSettings.bomb_reload_time = 2.0
	player.increment_bomb_count()
	player._tick_bomb_reloads(0.5)
	player.increment_bomb_count()
	assert_eq(player.current_bombs, 2)
	var progress := player.get_bomb_reload_progress()
	assert_almost_eq(progress[0], 0.25, 0.001, "first bomb: a quarter reloaded")
	assert_almost_eq(progress[1], 0.0, 0.001)
	player._tick_bomb_reloads(1.6)
	assert_eq(player.current_bombs, 1, "first slot back after 2 s")


func test_curse_time_left() -> void:
	_setup(["1"])
	assert_eq(player.get_curse_time_left(), 0.0)
	player.apply_curse(Player.CurseType.INVERT)
	assert_almost_eq(player.get_curse_time_left(), Player.curse_duration(player.active_curse))


func test_move_cooldown_left() -> void:
	_setup(["1...."])
	assert_eq(player.get_move_cooldown_left(), 0.0)
	player.grid_move(Vector2.RIGHT, Vector2i.RIGHT)
	assert_almost_eq(player.get_move_cooldown_left(), 1.0)


func test_hud_follows_setting() -> void:
	_setup(["1"])
	var hud: PlayerHud = player.get_node("Hud")
	hud._process(0.0)
	assert_true(hud.visible)
	GameSettings.show_player_hud = false
	hud._process(0.0)
	assert_false(hud.visible)


func test_curse_animation_follows_curse() -> void:
	_setup(["1"])
	var sprite: PlayerSprite = player.get_node("Sprite")
	player.apply_curse(Player.CurseType.INVERT)
	player._process(0.1)
	assert_eq(sprite._curse, Player.CurseType.INVERT)
	sprite._process(0.2)
	assert_true(sprite._body.rotation != 0.0, "spinning")
	player.clear_curses()
	player._process(0.0)
	sprite._process(0.0)
	assert_eq(sprite._body.rotation, 0.0, "stops when the curse ends")


# --- Curses spread ---------------------------------------------------------------------

func _second_player(cell: Vector2i) -> Player:
	var other: Player = PlayerScene.instantiate()
	other.arena = arena
	other.player_id = 2
	add_temp(other)
	other.spawn_at(cell)
	arena.register_player(other)
	return other


func test_a_curse_spreads_to_a_player_you_touch() -> void:
	GameSettings.curses_spread = true
	_setup(["1...."])
	var other := _second_player(Vector2i(3, 0))
	player.apply_curse(Player.CurseType.INVERT)
	player.curses[Player.CurseType.INVERT] = 4.0
	arena._spread_curses()
	assert_false(other.has_active_curse(), "not touching yet")
	other.position = player.position + Vector2(GameSettings.player_hitbox_size - 2.0, 0)
	arena._spread_curses()
	assert_eq(other.active_curse, Player.CurseType.INVERT, "caught it")
	assert_eq(other.get_curse_time_left(), Player.curse_duration(other.active_curse), "on a full timer of their own")
	assert_eq(player.active_curse, Player.CurseType.INVERT, "the carrier keeps it")


func test_a_cursed_player_cant_be_infected() -> void:
	GameSettings.curses_spread = true
	_setup(["1...."])
	var other := _second_player(Vector2i(0, 0))
	player.apply_curse(Player.CurseType.INVERT)
	other.apply_curse(Player.CurseType.SPEED)
	arena._spread_curses()
	assert_eq(other.active_curse, Player.CurseType.SPEED)
	assert_eq(player.active_curse, Player.CurseType.INVERT)


func test_curses_dont_spread_when_turned_off() -> void:
	GameSettings.curses_spread = false
	_setup(["1...."])
	var other := _second_player(Vector2i(0, 0))
	player.apply_curse(Player.CurseType.BOMBS)
	arena._spread_curses()
	assert_false(other.has_active_curse())
	other.kill()
	GameSettings.curses_spread = true
	arena._spread_curses()
	assert_false(other.has_active_curse(), "nor to the dead")
