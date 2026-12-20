extends TestCase

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func _build(rows: Array[String]) -> Arena:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	return arena


## Grid positions of all live explosion tiles.
func _explosion_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for child in arena.get_children():
		if child is Explosion and not child.is_queued_for_deletion():
			cells.append(child.grid_pos)
	cells.sort()
	return cells


func _cells(list: Array) -> Array[Vector2i]:
	var typed: Array[Vector2i] = []
	typed.assign(list)
	typed.sort()
	return typed


func test_build_creates_grid_from_level() -> void:
	_build(["#####", "#.s.#", "#####"])
	assert_eq(arena.width, 5)
	assert_eq(arena.height, 3)
	assert_eq(arena.get_cell_type(Vector2i(0, 0)), Arena.CellType.HARD_BLOCK)
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.SOFT_BLOCK)
	assert_eq(arena.get_cell_type(Vector2i(1, 1)), Arena.CellType.EMPTY)
	assert_eq(arena.get_pixel_size(), Vector2(320, 192))


func test_out_of_bounds_counts_as_wall() -> void:
	_build(["...", "..."])
	assert_false(arena.is_in_bounds(Vector2i(3, 0)))
	assert_eq(arena.get_cell_type(Vector2i(-1, 0)), Arena.CellType.HARD_BLOCK)
	assert_false(arena.is_tile_walkable(Vector2i(0, -1)))


func test_walkable_tiles() -> void:
	_build(["#s.oi>"])
	assert_false(arena.is_tile_walkable(Vector2i(0, 0)), "hard block")
	assert_false(arena.is_tile_walkable(Vector2i(1, 0)), "soft block")
	assert_true(arena.is_tile_walkable(Vector2i(2, 0)), "empty")
	assert_true(arena.is_tile_walkable(Vector2i(3, 0)), "hole (deadly, but walkable)")
	assert_true(arena.is_tile_walkable(Vector2i(4, 0)), "ice")
	assert_true(arena.is_tile_walkable(Vector2i(5, 0)), "conveyor")


func test_special_tile_queries() -> void:
	_build(["oi^v<>"])
	assert_true(arena.is_hole(Vector2i(0, 0)))
	assert_true(arena.is_ice(Vector2i(1, 0)))
	assert_false(arena.is_ice(Vector2i(0, 0)))
	assert_eq(arena.get_conveyor_direction(Vector2i(2, 0)), Vector2i.UP)
	assert_eq(arena.get_conveyor_direction(Vector2i(3, 0)), Vector2i.DOWN)
	assert_eq(arena.get_conveyor_direction(Vector2i(4, 0)), Vector2i.LEFT)
	assert_eq(arena.get_conveyor_direction(Vector2i(5, 0)), Vector2i.RIGHT)
	assert_eq(arena.get_conveyor_direction(Vector2i(0, 0)), Vector2i.ZERO)


func test_spawns_from_level() -> void:
	_build(["#####", "#.2.#", "#1..#", "#####"])
	assert_eq(arena.get_player_spawn_cell(0), Vector2i(1, 2))
	assert_eq(arena.get_player_spawn_cell(1), Vector2i(2, 1))
	assert_eq(arena.get_player_spawn_position(0), Grid.grid_to_world(Vector2i(1, 2)))
	assert_eq(arena.get_cell_type(Vector2i(1, 2)), Arena.CellType.EMPTY, "spawn tiles are empty floor")


func test_default_spawns_are_corners() -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(LevelData.new(13, 11))
	assert_eq(arena.get_player_spawn_cell(0), Vector2i(1, 1))
	assert_eq(arena.get_player_spawn_cell(1), Vector2i(11, 9))
	assert_eq(arena.get_player_spawn_cell(2), Vector2i(11, 1))
	assert_eq(arena.get_player_spawn_cell(3), Vector2i(1, 9))


func test_can_place_bomb() -> void:
	_build([".io>#s"])
	assert_true(arena.can_place_bomb(Vector2i(0, 0)), "empty")
	assert_true(arena.can_place_bomb(Vector2i(1, 0)), "ice")
	assert_false(arena.can_place_bomb(Vector2i(2, 0)), "hole")
	assert_true(arena.can_place_bomb(Vector2i(3, 0)), "conveyor")
	assert_false(arena.can_place_bomb(Vector2i(4, 0)), "hard block")
	assert_false(arena.can_place_bomb(Vector2i(5, 0)), "soft block")
	assert_false(arena.can_place_bomb(Vector2i(9, 9)), "out of bounds")


func test_place_bomb_occupies_cell() -> void:
	_build(["...."])
	var bomb := arena.place_bomb(Vector2i(1, 0), 2)
	assert_not_null(bomb)
	assert_true(arena.has_bomb_at(Vector2i(1, 0)))
	assert_eq(arena.get_cell_type(Vector2i(1, 0)), Arena.CellType.BOMB)
	assert_eq(bomb.explosion_range, 2)
	assert_false(arena.can_place_bomb(Vector2i(1, 0)), "no second bomb on the same cell")
	assert_null(arena.place_bomb(Vector2i(1, 0), 2))


func test_explosion_spreads_until_walls() -> void:
	_build(["#######", "#.....#", "#######"])
	arena.place_bomb(Vector2i(3, 1), 5).trigger_explosion()
	assert_eq(_explosion_cells(), _cells([Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1)]))
	assert_false(arena.has_bomb_at(Vector2i(3, 1)))
	assert_eq(arena.get_cell_type(Vector2i(3, 1)), Arena.CellType.EMPTY)


func test_explosion_respects_range() -> void:
	_build(["#######", "#.....#", "#######"])
	arena.place_bomb(Vector2i(1, 1), 1).trigger_explosion()
	assert_eq(_explosion_cells(), _cells([Vector2i(1, 1), Vector2i(2, 1)]))


func test_soft_block_is_hit_but_stops_explosion() -> void:
	_build(["#######", "#.s...#", "#######"])
	arena.place_bomb(Vector2i(4, 1), 5).trigger_explosion()
	assert_eq(_explosion_cells(), _cells([Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1)]))


func test_explosion_burns_through_powerups() -> void:
	_build(["#######", "#.....#", "#######"])
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.KICK)
	arena.place_bomb(Vector2i(1, 1), 3).trigger_explosion()
	assert_eq(_explosion_cells(), _cells([Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)]))
	assert_false(arena.powerups.has(Vector2i(2, 1)), "power-up destroyed")
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.EMPTY)


func test_destroyed_soft_block_clears_cell() -> void:
	GameSettings.powerup_drop_chance = 0.0
	_build(["s"])
	_find_soft_block().destroy()
	assert_eq(arena.get_cell_type(Vector2i(0, 0)), Arena.CellType.EMPTY)
	assert_true(arena.powerups.is_empty())


func test_destroyed_soft_block_can_drop_powerup() -> void:
	GameSettings.powerup_drop_chance = 1.0
	_build(["s"])
	_find_soft_block().destroy()
	assert_eq(arena.get_cell_type(Vector2i(0, 0)), Arena.CellType.POWERUP)
	assert_true(arena.powerups.has(Vector2i(0, 0)))


func _find_soft_block() -> SoftBlock:
	for child in arena.get_children():
		if child is SoftBlock:
			return child
	return null


func test_collected_powerup_frees_cell() -> void:
	_build(["..."])
	var powerup := arena.spawn_powerup(Vector2i(1, 0), Powerup.Type.EXTRA_BOMB)
	assert_eq(arena.get_cell_type(Vector2i(1, 0)), Arena.CellType.POWERUP)
	assert_true(arena.is_tile_walkable(Vector2i(1, 0)))
	var player: Player = add_temp(PlayerScene.instantiate())
	powerup.try_collect(player)
	assert_eq(arena.get_cell_type(Vector2i(1, 0)), Arena.CellType.EMPTY)
	assert_false(arena.powerups.has(Vector2i(1, 0)))


func test_bombs_cannot_move_into_players() -> void:
	_build(["...#"])
	assert_true(arena.can_bomb_move_to(Vector2i(1, 0)))
	assert_false(arena.can_bomb_move_to(Vector2i(3, 0)), "wall")
	var player: Player = add_temp(PlayerScene.instantiate())
	player.spawn_at(Vector2i(1, 0))
	arena.register_player(player)
	assert_false(arena.can_bomb_move_to(Vector2i(1, 0)), "player")
	player.is_alive = false
	assert_true(arena.can_bomb_move_to(Vector2i(1, 0)), "dead players don't block")


func test_kicked_bomb_slides_to_next_tile() -> void:
	_build(["#.....#"])
	arena.place_bomb(Vector2i(1, 0), 1)
	arena.kick_bomb(Vector2i(1, 0), Vector2i.RIGHT)
	assert_true(arena.has_bomb_at(Vector2i(1, 0)), "still on its tile until it's halfway across")
	await wait_seconds(GameSettings.bomb_move_delay * 0.5 + 0.02)
	assert_false(arena.has_bomb_at(Vector2i(1, 0)))
	assert_true(arena.has_bomb_at(Vector2i(2, 0)))
	assert_eq(arena.get_cell_type(Vector2i(1, 0)), Arena.CellType.EMPTY)
	assert_eq(arena.get_cell_type(Vector2i(2, 0)), Arena.CellType.BOMB)


func test_kicked_bomb_slides_until_blocked() -> void:
	GameSettings.bomb_move_delay = 0.02
	_build(["#....#"])
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	arena.kick_bomb(Vector2i(1, 0), Vector2i.RIGHT)
	await wait_seconds(0.3)
	assert_eq(bomb.grid_pos, Vector2i(4, 0))
	assert_false(bomb.is_moving)
	assert_true(arena.has_bomb_at(Vector2i(4, 0)))


func test_kicked_bomb_falls_into_hole() -> void:
	_build(["#.o..#"])
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	arena.kick_bomb(Vector2i(1, 0), Vector2i.RIGHT)
	await wait_seconds(GameSettings.bomb_move_delay * 0.5 + 0.02)  # over the edge
	assert_true(not is_instance_valid(bomb) or bomb.is_queued_for_deletion())
	assert_true(arena.bombs.is_empty())


func test_thrown_bomb_flies_and_lands() -> void:
	GameSettings.bomb_fly_delay = 0.02
	GameSettings.bomb_throw_distance = 3
	_build(["#.s....#"])
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	arena.throw_bomb(Vector2i(1, 0), Vector2i.RIGHT)
	assert_true(bomb.is_flying)
	assert_true(arena.bombs.is_empty(), "airborne bombs are not on the grid")
	await wait_seconds(0.3)
	assert_false(bomb.is_flying)
	assert_eq(bomb.grid_pos, Vector2i(4, 0), "flew over the soft block")
	assert_true(arena.has_bomb_at(Vector2i(4, 0)))


func test_deflected_bomb_flies_full_distance_from_new_tile() -> void:
	GameSettings.bomb_fly_delay = 0.05
	GameSettings.bomb_throw_distance = 3
	_build(["#......", "#......", "#......", "#......"])
	var bomb := _throw_from(Vector2i(1, 0), Vector2i.RIGHT)
	assert_eq(bomb.grid_pos, Vector2i(1, 0), "over its own tile until halfway to the next")
	await wait_seconds(GameSettings.bomb_fly_delay * 0.5 + 0.01)
	assert_eq(bomb.grid_pos, Vector2i(2, 0))
	assert_false(arena.deflect_bomb(Vector2i(3, 0), Vector2i.DOWN), "no bomb over that tile")
	assert_true(arena.deflect_bomb(Vector2i(2, 0), Vector2i.DOWN))
	await wait_seconds(0.5)
	assert_false(bomb.is_flying)
	assert_eq(bomb.grid_pos, Vector2i(2, 3), "old flight's steps were dropped")
	assert_eq(arena.bombs.get(Vector2i(2, 3)), bomb)
	assert_eq(arena.bombs.size(), 1)


func test_grounded_bomb_cannot_be_deflected() -> void:
	_build(["...."])
	arena.place_bomb(Vector2i(1, 0), 1)
	assert_false(arena.deflect_bomb(Vector2i(1, 0), Vector2i.RIGHT))
	assert_true(arena.has_bomb_at(Vector2i(1, 0)))


func test_conveyor_pushes_bomb() -> void:
	_build([">.."])
	var bomb := arena.place_bomb(Vector2i(0, 0), 1)
	arena._process(GameSettings.conveyor_move_interval)
	await wait_seconds(GameSettings.conveyor_move_interval * 0.5 + 0.02)
	assert_eq(bomb.grid_pos, Vector2i(1, 0))
	assert_true(arena.has_bomb_at(Vector2i(1, 0)))
	assert_eq(arena.get_conveyor_direction(Vector2i(0, 0)), Vector2i.RIGHT, "conveyor remembered")


# --- Players are affected by their cell, not their hitbox ----------------------

func _player_at(cell: Vector2i) -> Player:
	var player: Player = preload("res://game/player/player.tscn").instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	arena.register_player(player)
	return player


func test_explosion_kills_player_in_burning_cell() -> void:
	_build([".....", "....."])
	var player := _player_at(Vector2i(2, 1))
	arena._create_explosion(Vector2i(2, 0), 1)
	arena._process(0.0)
	assert_false(player.is_alive)


func test_explosion_ignores_hitbox_overlap_from_neighbour_cell() -> void:
	_build([".....", "....."])
	var player := _player_at(Vector2i(4, 1))
	# Hitbox pokes deep into the burning cell (3, 1), but the center is in (4, 1).
	player.position = Grid.grid_to_world(Vector2i(4, 1)) + Vector2(-30, 0)
	arena._create_explosion(Vector2i(2, 1), 1)
	arena._process(0.0)
	assert_true(player.is_alive)


func test_walking_into_lingering_fire_kills() -> void:
	_build(["....."])
	var player := _player_at(Vector2i(0, 0))
	arena._create_explosion(Vector2i(3, 0), 0)
	assert_true(arena.is_burning(Vector2i(3, 0)))
	player.grid_pos = Vector2i(3, 0)
	arena._process(0.0)
	assert_false(player.is_alive)


func test_fire_goes_out() -> void:
	_build(["..."])
	arena._create_explosion(Vector2i(1, 0), 1)
	await wait_seconds(GameSettings.explosion_duration + 0.1)
	assert_false(arena.is_burning(Vector2i(1, 0)))
	assert_false(arena.is_burning(Vector2i(0, 0)))


func test_powerup_collected_by_cell() -> void:
	_build(["..."])
	var player := _player_at(Vector2i(0, 0))
	var powerup := arena.spawn_powerup(Vector2i(1, 0), Powerup.Type.KICK)
	player.position = Grid.grid_to_world(Vector2i(0, 0)) + Vector2(30, 0)
	arena._process(0.0)
	assert_false(player.has_kick, "hitbox overlap alone doesn't collect")
	player.grid_pos = Vector2i(1, 0)
	arena._process(0.0)
	assert_true(player.has_kick)
	assert_true(powerup.is_queued_for_deletion())


# --- Conveyors push bombs with consistent timing --------------------------------

func test_conveyor_pushes_one_tile_per_interval() -> void:
	_build([">>>>."])
	GameSettings.conveyor_move_interval = 0.4
	var bomb := arena.place_bomb(Vector2i(0, 0), 1)
	arena.set_process(false)  # pushes only when we say
	arena._process_conveyors()
	assert_false(bomb.is_settled(), "a resting bomb is pushed right away")
	await wait_seconds(0.25)
	assert_eq(bomb.grid_pos, Vector2i(1, 0), "on the next tile once halfway")
	arena._process_conveyors()
	await wait_seconds(0.1)
	assert_eq(bomb.grid_pos, Vector2i(1, 0), "waits until that move is finished")
	await wait_seconds(0.1)
	arena._process_conveyors()
	await wait_seconds(0.25)
	assert_eq(bomb.grid_pos, Vector2i(2, 0))


func test_kicked_bomb_continues_on_conveyor_without_pause() -> void:
	_build(["..v", "...", "..."])
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	arena.kick_bomb(Vector2i(1, 0), Vector2i.RIGHT)
	await wait_seconds(GameSettings.bomb_move_delay + GameSettings.conveyor_move_interval * 0.5 + 0.05)
	assert_eq(bomb.grid_pos, Vector2i(2, 1),
		"pushed down as soon as it arrived, not on a shared conveyor tick")


# --- Thrown bombs never share a tile (unless a hard block is behind) ------------

func _throw_from(cell: Vector2i, direction: Vector2i) -> Bomb:
	var bomb := arena.place_bomb(cell, 1)
	arena.throw_bomb(cell, direction)
	return bomb


func test_bombs_thrown_together_land_on_different_tiles() -> void:
	GameSettings.bomb_fly_delay = 0.02
	GameSettings.bomb_throw_distance = 3
	_build(["#.......#"])
	var first := _throw_from(Vector2i(1, 0), Vector2i.RIGHT)
	var second := _throw_from(Vector2i(1, 0), Vector2i.RIGHT)  # same frame
	await wait_seconds(0.3)
	assert_false(first.is_flying or second.is_flying)
	assert_ne(first.grid_pos, second.grid_pos)
	assert_eq(arena.bombs.size(), 2, "both bombs are tracked")
	assert_eq(arena.bombs.get(first.grid_pos), first)
	assert_eq(arena.bombs.get(second.grid_pos), second)


func test_landing_bomb_bounces_off_grounded_bomb() -> void:
	GameSettings.bomb_fly_delay = 0.02
	GameSettings.bomb_throw_distance = 2
	_build(["#......#"])
	var lying := arena.place_bomb(Vector2i(3, 0), 1)
	var thrown := _throw_from(Vector2i(1, 0), Vector2i.RIGHT)
	await wait_seconds(0.2)
	assert_eq(lying.grid_pos, Vector2i(3, 0))
	assert_eq(thrown.grid_pos, Vector2i(4, 0), "bounced one tile further")


func test_landing_bomb_stacks_when_hard_block_behind() -> void:
	GameSettings.bomb_fly_delay = 0.02
	GameSettings.bomb_throw_distance = 2
	_build(["#..#"])
	arena.place_bomb(Vector2i(2, 0), 1)
	var thrown := _throw_from(Vector2i(1, 0), Vector2i.RIGHT)
	await wait_seconds(0.2)
	assert_false(thrown.is_flying)
	assert_eq(thrown.grid_pos, Vector2i(2, 0), "nowhere to bounce: lands on top")


func test_airborne_bomb_exploding_keeps_grounded_bomb_tracked() -> void:
	_build(["....."])
	var grounded := arena.place_bomb(Vector2i(2, 0), 1)
	var flying := arena.place_bomb(Vector2i(0, 0), 1)
	arena.throw_bomb(Vector2i(0, 0), Vector2i.RIGHT)
	flying.grid_pos = Vector2i(2, 0)  # passing over the grounded bomb
	flying.trigger_explosion()
	assert_eq(arena.bombs.get(Vector2i(2, 0)), grounded)


# --- When soft blocks break ------------------------------------------------------

func test_block_breaks_when_fire_ends_by_default() -> void:
	GameSettings.powerup_drop_chance = 0.0
	_build(["#.s.#"])
	var block := _find_soft_block()
	arena.place_bomb(Vector2i(1, 0), 2).trigger_explosion()
	await wait_seconds(0.1)
	assert_true(is_instance_valid(block) and not block.is_queued_for_deletion(), "still standing while it burns")
	assert_false(arena.is_tile_walkable(Vector2i(2, 0)))
	await wait_seconds(GameSettings.explosion_duration)
	assert_false(is_instance_valid(block) and not block.is_queued_for_deletion(), "broken once the fire is out")
	assert_true(arena.is_tile_walkable(Vector2i(2, 0)))
	assert_false(arena.is_burning(Vector2i(2, 0)), "and the cell is safe")


func test_block_breaks_instantly_when_setting_off() -> void:
	GameSettings.powerup_drop_chance = 0.0
	GameSettings.blocks_break_when_fire_ends = false
	_build(["#.s.#"])
	var block := _find_soft_block()
	arena.place_bomb(Vector2i(1, 0), 2).trigger_explosion()
	await wait_seconds(0.1)
	assert_false(is_instance_valid(block) and not block.is_queued_for_deletion())
	assert_true(arena.is_burning(Vector2i(2, 0)), "walkable but still burning")


func test_player_pushing_against_exploding_block_survives() -> void:
	GameSettings.powerup_drop_chance = 0.0
	_build(["#..s..#"])
	var player := _player_at(Vector2i(4, 0))
	arena.place_bomb(Vector2i(1, 0), 2).trigger_explosion()
	# Keep walking left, frame by frame, until well after the fire is out.
	var end_time := Time.get_ticks_msec() + int((GameSettings.explosion_duration + 0.4) * 1000.0)
	while Time.get_ticks_msec() < end_time:
		await get_tree().process_frame
		player.walk(Vector2.LEFT, get_process_delta_time())
	assert_true(player.is_alive)
	assert_eq(player.grid_pos, Vector2i(3, 0), "walked into the block's cell after it broke")



func test_explosion_duration_setting() -> void:
	GameSettings.explosion_duration = 0.2
	_build(["..."])
	arena._create_explosion(Vector2i(1, 0), 0)
	await wait_seconds(0.1)
	assert_true(arena.is_burning(Vector2i(1, 0)))
	await wait_seconds(0.2)
	assert_false(arena.is_burning(Vector2i(1, 0)), "out after 0.2 s")


# --- Spawn points for up to 8 players ---------------------------------------------

func test_default_spawns_for_eight_players_are_distinct_and_open() -> void:
	# Pillars, every free tile a soft block but the default spawn cells.
	var level := LevelData.new(13, 11)
	var spawns := Arena.default_spawn_cells(13, 11, 8)
	for x in 13:
		for y in 11:
			var cell := Vector2i(x, y)
			var wall := x == 0 or y == 0 or x == 12 or y == 10 or (x % 2 == 0 and y % 2 == 0)
			if wall:
				level.set_tile(cell, LevelData.Tile.HARD_BLOCK)
			elif not cell in spawns:
				level.set_tile(cell, LevelData.Tile.SOFT_BLOCK)
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	var cells := arena.get_spawn_cells(8)
	assert_eq(cells.size(), 8)
	var unique := {}
	for cell in cells:
		unique[cell] = true
		assert_true(arena.is_tile_walkable(cell), "%s is open" % cell)
	assert_eq(unique.size(), 8)


func test_blocked_spawn_moves_to_nearest_free_cell() -> void:
	_build(["#####", "#s..#", "#####"])
	assert_eq(arena.get_spawn_cells(1), [Vector2i(2, 1)] as Array[Vector2i])


func test_level_spawn_tiles_are_used_first() -> void:
	_build([".....", ".2.1.", "....."])
	var cells := arena.get_spawn_cells(3)
	assert_eq(cells[0], Vector2i(3, 1))
	assert_eq(cells[1], Vector2i(1, 1))
	assert_ne(cells[2], cells[0])
	assert_ne(cells[2], cells[1])


func test_spawn_tiles_for_players_five_to_eight() -> void:
	_build(["1.5.6", ".....", "2.7.8"])
	var cells := arena.get_spawn_cells(8)
	assert_eq(cells[4], Vector2i(2, 0))
	assert_eq(cells[5], Vector2i(4, 0))
	assert_eq(cells[6], Vector2i(2, 2))
	assert_eq(cells[7], Vector2i(4, 2))


# --- Bomb visuals ---------------------------------------------------------------------

func test_bomb_fuse_progress() -> void:
	GameSettings.bomb_fuse_time = 1.0
	_build(["..."])
	var bomb := arena.place_bomb(Vector2i(0, 0), 1)
	assert_almost_eq(bomb.get_fuse_progress(), 0.0, 0.05)
	await wait_seconds(0.5)
	assert_almost_eq(bomb.get_fuse_progress(), 0.5, 0.1)


func test_thrown_bomb_rises_and_lands() -> void:
	GameSettings.bomb_fly_delay = 0.05
	GameSettings.bomb_throw_distance = 4
	_build(["#.......#"])
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	arena.throw_bomb(Vector2i(1, 0), Vector2i.RIGHT)
	await wait_seconds(0.1)  # halfway through the 0.2 s arc
	assert_true(bomb._height > Bomb.THROW_ARC_HEIGHT * 0.7, "high in the air: %s" % bomb._height)
	assert_true(bomb._visual.scale.x > 1.15, "drawn bigger while high")
	await wait_seconds(0.4)
	assert_false(bomb.is_flying)
	assert_almost_eq(bomb._height, 0.0, 0.01, "back on the ground")


# --- Regressions -----------------------------------------------------------------------

func test_chain_reaction_through_physics() -> void:
	# Fire reaching another bomb sets it off via the physics overlap callback.
	# Spawning its explosion right there used to make the engine report
	# "Can't change this state while flushing queries" (run_tests.sh fails on that).
	_build([".........."])
	arena.place_bomb(Vector2i(1, 0), 2)
	var second := arena.place_bomb(Vector2i(3, 0), 2)
	arena.bombs[Vector2i(1, 0)].trigger_explosion()
	await wait_seconds(0.15)
	assert_false(is_instance_valid(second), "set off by the first explosion")
	assert_true(arena.is_burning(Vector2i(5, 0)), "and its own fire spread")


func test_player_survives_passable_bomb_being_freed() -> void:
	_build(["....."])
	var player := _player_at(Vector2i(1, 0))
	var bomb := arena.place_bomb(Vector2i(1, 0), 1)
	player.walk(Vector2.ZERO, 0.016)  # standing on it: becomes passable
	assert_true(bomb in player._passable_bombs)
	arena.bombs.erase(Vector2i(1, 0))
	bomb.free()  # e.g. kicked away and exploded
	player.walk(Vector2.RIGHT, 0.016)  # used to be a script error
	assert_true(player._passable_bombs.is_empty())


# --- Killed by an explosion: death animation (animation only) -----------------------

func _death_effect() -> DeathEffect:
	for child in arena._effects.get_children():
		if child is DeathEffect:
			return child
	return null


func test_player_killed_by_fire_is_out_at_once_and_leaves_a_body() -> void:
	GameSettings.explosion_duration = 0.2
	_build([".....", "....."])
	var player := _player_at(Vector2i(2, 1))
	arena._create_explosion(Vector2i(2, 0), 1)
	arena._process(0.0)
	assert_false(player.is_alive, "dead immediately")
	assert_false(player.visible)
	var body := _death_effect()
	assert_not_null(body, "the body stays behind")
	assert_eq(body.position, player.position)
	assert_true(body.is_scorched(), "whole while the fire burns")
	assert_true(body.find_children("*", "CollisionObject2D").is_empty(), "nothing to collide with")


func test_body_animates_after_the_fire_and_disappears() -> void:
	GameSettings.explosion_duration = 0.2
	GameSettings.death_weight_gore = 0  # a gore body stays until hit again
	_build([".....", "....."])
	_player_at(Vector2i(2, 1))
	arena._create_explosion(Vector2i(2, 0), 1)
	arena._process(0.0)
	var body := _death_effect()
	await wait_seconds(0.1)
	assert_true(body.is_scorched(), "fire still burning")
	await wait_seconds(0.1 + DeathEffect.AFTER_FIRE_DELAY + 0.05)
	assert_false(arena.is_burning(Vector2i(2, 1)))
	assert_false(body.is_scorched(), "its animation starts once the fire is out")
	await wait_seconds(body._finale_duration() + 0.15)
	assert_false(is_instance_valid(body), "gone after its animation")


func test_body_does_not_block_anything() -> void:
	GameSettings.explosion_duration = 0.1
	_build(["....."])
	_player_at(Vector2i(2, 0))
	arena._create_explosion(Vector2i(1, 0), 1)
	arena._process(0.0)
	await wait_seconds(0.15)
	assert_not_null(_death_effect(), "the body is still there")
	assert_true(arena.can_bomb_move_to(Vector2i(2, 0)), "a bomb can slide through it")
	assert_true(arena.can_place_bomb(Vector2i(2, 0)), "and be placed on it")


func test_blast_pushes_away_from_the_bomb() -> void:
	_build([".....", "....."])
	_player_at(Vector2i(3, 0))
	arena._create_explosion(Vector2i(1, 0), 2)
	assert_eq(arena.get_blast_direction(Vector2i(3, 0)), Vector2.RIGHT)
	assert_eq(arena.get_blast_direction(Vector2i(1, 1)), Vector2.DOWN)
	assert_eq(arena.get_blast_direction(Vector2i(1, 0)), Vector2.ZERO, "the bomb's own cell")
	arena._process(0.0)
	assert_eq(_death_effect()._wind, Vector2.RIGHT)


# --- Falling into holes (animation only) -------------------------------------------

func test_player_falling_is_out_at_once_and_animates() -> void:
	_build(["..o"])
	var player := _player_at(Vector2i(1, 0))
	walk_tile(player, Vector2i.RIGHT)
	assert_false(player.is_alive, "out of the game immediately")
	assert_false(player.visible)
	assert_eq(arena.get_effect_count(), 1, "a look-alike falls in")
	var effect: FallEffect = arena._effects.get_child(0)
	assert_true(effect._visual is PlayerSprite and effect._visual.panic, "panicking")
	await wait_seconds(effect.duration() + 0.15)
	assert_eq(arena.get_effect_count(), 0, "and is gone afterwards")


func test_kicked_bomb_fall_is_animated() -> void:
	GameSettings.bomb_move_delay = 0.02
	_build([".o"])
	var bomb := arena.place_bomb(Vector2i(0, 0), 1)
	arena.kick_bomb(Vector2i(0, 0), Vector2i.RIGHT)
	await wait_seconds(0.03)  # over the edge
	assert_true(arena.bombs.is_empty(), "out of the game as it goes over the edge")
	assert_false(is_instance_valid(bomb) and not bomb.is_queued_for_deletion())
	assert_eq(arena.get_effect_count(), 1)


func test_later_falls_draw_on_top() -> void:
	_build(["oo"])
	var first := _player_at(Vector2i(0, 0))
	first._check_hole()
	var first_effect: FallEffect = arena._effects.get_child(0)
	var second := _player_at(Vector2i(1, 0))
	second._check_hole()  # falls while the first is still on its way down
	var second_effect: FallEffect = arena._effects.get_child(1)
	assert_true(second_effect.get_index() > first_effect.get_index(),
		"the newer fall is drawn last, on top of the one further down")


func test_holes_draw_under_everything_but_the_floor() -> void:
	_build(["#######", "#o.b..#", "#######"])
	arena.make_void(Vector2i(5, 1))  # mid-match: added after everything else
	var holes: Array[CanvasItem] = []
	var others: Array[CanvasItem] = []
	_sort_canvas_items(arena, holes, others)
	assert_eq(holes.size(), 3, "the level's hole, the new one and the bridge's pit")
	for hole in holes:
		assert_eq(_drawn_z(hole), Hole.Z_INDEX)
	for item in others:
		if item == arena._floor:
			assert_true(_drawn_z(item) < Hole.Z_INDEX, "the floor is under the void")
		else:
			assert_true(_drawn_z(item) > Hole.Z_INDEX, "%s draws over the void" % item.get_path())


## Every canvas item under `node` (drawn in the arena's canvas): holes into
## `holes`, the rest into `others`.
func _sort_canvas_items(node: Node, holes: Array[CanvasItem], others: Array[CanvasItem]) -> void:
	for child in node.get_children():
		if not child is CanvasItem:
			continue
		if child is Hole:
			holes.append(child)
		else:
			others.append(child)
		_sort_canvas_items(child, holes, others)


## The z `item` draws at: its z_index added up its parents' up to the arena.
func _drawn_z(item: CanvasItem) -> int:
	var z := 0
	var node: Node = item
	while node != arena:
		var canvas_item := node as CanvasItem
		z += canvas_item.z_index
		if not canvas_item.z_as_relative:
			break
		node = node.get_parent()
	return z


# --- Regressions -----------------------------------------------------------------------

## The fuse runs out in the same frame as the bomb's next sliding step: it
## goes off, then the step comes - it must not put itself back on the grid.
func test_a_bomb_going_off_mid_slide_leaves_the_grid() -> void:
	_build(["#######", "#.....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	bomb._explode()
	bomb._continue_moving()  # the step's timer, in the same frame
	await get_tree().process_frame
	for pos: Vector2i in arena.bombs:
		assert_true(is_instance_valid(arena.bombs[pos]), "a gone bomb left at %s" % pos)


# --- Bombs are where they're seen -------------------------------------------------------

func test_a_bomb_going_off_early_in_a_step_explodes_where_it_still_is() -> void:
	GameSettings.bomb_move_delay = 0.4
	_build(["#######", "#.....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	await wait_seconds(0.1)  # a quarter of the way to the next tile
	bomb.trigger_explosion()
	assert_true(arena.is_burning(Vector2i(1, 1)), "goes off on the tile it's seen on")
	assert_false(arena.is_burning(Vector2i(3, 1)), "not a tile ahead")


func test_a_bomb_turns_back_if_its_tile_is_taken_halfway() -> void:
	GameSettings.bomb_move_delay = 0.4
	_build(["#######", "#.....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	await wait_seconds(0.05)
	_player_at(Vector2i(2, 1))  # someone steps in ahead of it
	await wait_seconds(0.6)
	assert_eq(bomb.grid_pos, Vector2i(1, 1), "turned back")
	assert_eq(bomb.position, Grid.grid_to_world(Vector2i(1, 1)), "and is back on its tile")
	assert_false(bomb.is_moving)
	assert_eq(arena.bombs.get(Vector2i(1, 1)), bomb)
