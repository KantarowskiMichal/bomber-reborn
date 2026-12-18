extends TestCase
## Daze mist (controls turned around), gas mist (fire sets the whole cloud
## alight) and storm mist (lightning strikes in it).

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.powerup_drop_chance = 0.0


func _build(rows: Array[String], over: Array[String] = []) -> Arena:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows, over))
	return arena


func _player_at(cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	arena.register_player(player)
	return player


# --- Daze mist ---------------------------------------------------------------------

func test_daze_mist_turns_controls_around_after_a_while_and_lingers() -> void:
	GameSettings.daze_mist_delay = 1.0
	GameSettings.daze_mist_linger = 0.5
	_build(["######", "#.z..#", "######"])
	var player := _player_at(Vector2i(2, 1))
	player._tick_mists(0.6)
	assert_eq(player.apply_curse_to_direction(Vector2.RIGHT), Vector2.RIGHT, "not yet")
	player._tick_mists(0.5)
	assert_eq(player.apply_curse_to_direction(Vector2.RIGHT), Vector2.LEFT, "turned around inside")
	player.spawn_at(Vector2i(3, 1))
	player._tick_mists(0.3)
	assert_eq(player.apply_curse_to_direction(Vector2.RIGHT), Vector2.LEFT, "still, just out of it")
	player._tick_mists(0.3)
	assert_eq(player.apply_curse_to_direction(Vector2.RIGHT), Vector2.RIGHT, "back to normal")


func test_the_daze_shows_building_then_dazed_then_wearing_off() -> void:
	GameSettings.daze_mist_delay = 1.0
	GameSettings.daze_mist_linger = 1.0
	_build(["######", "#.z..#", "######"])
	var player := _player_at(Vector2i(2, 1))
	assert_eq(player.daze_look(), [0.0, 0.0] as Array[float], "nothing yet")
	player._tick_mists(0.5)
	assert_almost_eq(player.daze_look()[0], 0.5, 0.001, "building up")
	assert_eq(player.daze_look()[1], 0.0, "not dazed yet")
	player._tick_mists(0.6)
	assert_eq(player.daze_look()[1], 1.0, "dazed")
	player.spawn_at(Vector2i(3, 1))
	player.daze_build = 1.0  # (spawning resets it - as if they'd stepped out)
	player.daze_time = 1.0
	player._tick_mists(0.25)
	assert_almost_eq(player.daze_look()[1], 0.75, 0.001, "wearing off out of it")
	player._show_state()
	assert_almost_eq(player._sprite._dazed, 0.75, 0.001, "the sprite shows it")
	player._tick_mists(0.8)
	assert_eq(player.daze_look()[1], 0.0, "over it")


func test_a_quick_dash_through_daze_mist_doesnt_daze() -> void:
	GameSettings.daze_mist_delay = 1.0
	_build(["######", "#.z.z#", "######"])
	var player := _player_at(Vector2i(2, 1))
	player._tick_mists(0.7)
	player.spawn_at(Vector2i(3, 1))
	player.daze_build = 0.7  # (spawning resets it - as if they'd stepped out)
	player._tick_mists(0.5)
	player.spawn_at(Vector2i(4, 1))
	player.daze_build = 0.2
	player._tick_mists(0.6)
	assert_eq(player.apply_curse_to_direction(Vector2.RIGHT), Vector2.RIGHT, "out of it, it wears off as fast")


func test_daze_and_the_invert_curse_dont_cancel_out() -> void:
	_build(["#####", "#.z.#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	player.apply_curse(Player.CurseType.INVERT)
	player._tick_mists(1.5)
	assert_eq(player.apply_curse_to_direction(Vector2.UP), Vector2.DOWN)


# --- Gas mist ----------------------------------------------------------------------

func test_fire_sets_the_whole_gas_cloud_alight() -> void:
	_build(["#########", "#.......#", "#########"], [".........", "...%%%%..", "........."])
	var far := _player_at(Vector2i(6, 1))
	arena.explode_at(Vector2i(1, 1), 2)  # (reaches the cloud's first tile only)
	await wait_seconds(0.3)
	for x in range(3, 7):
		assert_eq(arena.get_mist(Vector2i(x, 1)), LevelData.Tile.EMPTY, "the gas is gone at %d" % x)
	assert_false(far.is_alive, "the far end of the cloud burnt too")


func test_gas_without_fire_does_nothing() -> void:
	_build(["######", "#....#", "######"], ["......", "..%%..", "......"])
	var player := _player_at(Vector2i(2, 1))
	await wait_seconds(0.3)
	assert_true(player.is_alive)
	assert_eq(arena.get_mist(Vector2i(2, 1)), LevelData.Tile.GAS_MIST)


func test_only_the_cloud_the_fire_reaches_goes_up() -> void:
	_build(["##########", "#........#", "##########"], ["..........", "..%%.#.%%.", ".........."])
	arena.explode_at(Vector2i(1, 1), 1)
	await wait_seconds(0.3)
	assert_eq(arena.get_mist(Vector2i(2, 1)), LevelData.Tile.EMPTY)
	assert_eq(arena.get_mist(Vector2i(7, 1)), LevelData.Tile.GAS_MIST, "the other cloud is still there")


func test_burning_gas_breaks_crates_but_not_walls() -> void:
	_build(["#######", "#.s#..#", "#######"], [".......", "..%%%..", "......."])
	arena.explode_at(Vector2i(1, 1), 1)
	await wait_seconds(0.2)
	assert_false(arena.is_burning(Vector2i(3, 1)), "no fire in the wall")
	assert_true(arena.is_burning(Vector2i(4, 1)), "the gas past the wall burns")
	await wait_seconds(GameSettings.explosion_duration + 0.2)
	assert_ne(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.SOFT_BLOCK, "the crate broke")


func test_a_burnt_out_cloud_comes_back_when_set_to() -> void:
	GameSettings.gas_mist_regrow = 0.5
	_build(["######", "#....#", "######"], ["......", "..%%..", "......"])
	arena.explode_at(Vector2i(1, 1), 1)
	await wait_seconds(0.2)
	assert_eq(arena.get_mist(Vector2i(3, 1)), LevelData.Tile.EMPTY, "burnt out")
	await wait_seconds(0.6)
	assert_eq(arena.get_mist(Vector2i(2, 1)), LevelData.Tile.GAS_MIST, "back")
	assert_eq(arena.get_mist(Vector2i(3, 1)), LevelData.Tile.GAS_MIST, "back")


func test_superbomb_fire_sets_gas_off_too() -> void:
	_build(["######", "#....#", "######"], ["......", "..%%..", "......"])
	arena._create_explosion(Vector2i(1, 1), 1, false, false, true)
	await wait_seconds(0.2)
	assert_true(arena.is_burning(Vector2i(3, 1)), "the whole cloud went up")


# --- Storm mist --------------------------------------------------------------------

func test_no_lightning_before_the_round_starts() -> void:
	GameSettings.storm_mist_interval = 0.5
	_build(["#####", "#.!.#", "#####"])
	await wait_seconds(0.8)
	assert_eq(_strikes().size(), 0)


func test_lightning_strikes_in_the_cloud_and_kills() -> void:
	GameSettings.storm_mist_interval = 0.5
	GameSettings.storm_mist_warning = 0.3
	_build(["#######", "#.!...#", "#######"])
	var struck := _player_at(Vector2i(2, 1))
	var safe := _player_at(Vector2i(4, 1))
	arena.start_storms()
	await wait_seconds(1.2)
	assert_false(struck.is_alive, "the one in the storm was struck")
	assert_true(safe.is_alive, "lightning stays in the cloud")


func test_a_cloud_gets_a_strike_per_so_many_tiles() -> void:
	GameSettings.storm_mist_interval = 0.5
	GameSettings.storm_mist_warning = 2.0
	GameSettings.storm_mist_tiles_per_strike = 2
	_build(["#######", "#.....#", "#######"], [".......", ".!!!!..", "......."])
	arena.start_storms()
	await wait_seconds(0.7)
	assert_eq(_strikes().size(), 2, "4 tiles, one strike per 2")
	var cells := _strikes().map(func(strike: StormStrike) -> Vector2i: return strike.cell)
	assert_ne(cells[0], cells[1], "on different tiles")


func _strikes() -> Array:
	return arena.get_children().filter(func(child: Node) -> bool: return child is StormStrike)
