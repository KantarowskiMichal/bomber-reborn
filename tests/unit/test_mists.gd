extends TestCase
## Tiles in layers (a crate on ice, mist over anything) and the mists:
## speed mist and poison mist.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const EditorScene := preload("res://ui/level_editor/level_editor.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.powerup_drop_chance = 0.0  # (a power-up would cover the floor)


func _build(rows: Array[String], over: Array[String] = []) -> Arena:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows, over))
	return arena


## A player standing still, whose mists are only worked out when the test
## says (see _breathe) - so the timing is exact.
func _player_at(cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	arena.register_player(player)
	return player


## `seconds` pass for the player, in tenths.
func _breathe(player: Player, seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		if player.is_alive:
			player._tick_mists(0.1)


# --- Layers in the arena ------------------------------------------------------------

func test_a_crate_on_ice_leaves_ice_when_it_breaks() -> void:
	_build(["#####", "#.s.#", "#####"], [".....", "..i..", "....."])
	var cell := Vector2i(2, 1)
	assert_eq(arena.get_cell_type(cell), Arena.CellType.SOFT_BLOCK)
	assert_false(arena.is_tile_walkable(cell), "the crate stands on the ice")
	arena.explode_at(Vector2i(1, 1), 1)
	await wait_seconds(GameSettings.explosion_duration + 0.2)
	assert_eq(arena.get_cell_type(cell), Arena.CellType.ICE, "ice under it")
	assert_true(arena.is_ice(cell))


func test_mist_can_hang_over_a_belt() -> void:
	_build(["#####", "#.>.#", "#####"], [".....", "..x..", "....."])
	assert_eq(arena.get_conveyor_direction(Vector2i(2, 1)), Vector2i.RIGHT)
	assert_eq(arena.get_mist(Vector2i(2, 1)), LevelData.Tile.POISON_MIST)


func test_mist_hangs_over_anything() -> void:
	_build(["######", "#.s#i#", "######"], ["......", ".+xx+.", "......"])
	assert_eq(arena.get_mist(Vector2i(1, 1)), LevelData.Tile.SPEED_MIST)
	assert_eq(arena.get_mist(Vector2i(2, 1)), LevelData.Tile.POISON_MIST, "over a crate")
	assert_eq(arena.get_mist(Vector2i(3, 1)), LevelData.Tile.POISON_MIST, "over a wall")
	assert_eq(arena.get_mist(Vector2i(4, 1)), LevelData.Tile.SPEED_MIST, "over ice")
	assert_true(arena.is_ice(Vector2i(4, 1)), "the ice is still there")
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.SOFT_BLOCK, "mist doesn't change what's there")
	assert_eq(arena.get_mist(Vector2i(0, 0)), LevelData.Tile.EMPTY)


func test_mist_goes_into_the_void() -> void:
	_build(["#####", "#...#", "#####"], [".....", "..x..", "....."])
	arena.make_void(Vector2i(2, 1))
	assert_eq(arena.get_mist(Vector2i(2, 1)), LevelData.Tile.EMPTY)


# --- Speed mist ---------------------------------------------------------------------

func test_speed_mist_speeds_players_up() -> void:
	_build(["#####", "#.+.#", "#####"])
	GameSettings.speed_mist_boost = 50.0
	var player := _player_at(Vector2i(1, 1))
	var normal := player.get_speed()
	player.spawn_at(Vector2i(2, 1))
	assert_almost_eq(player.get_speed(), normal * 1.5, 0.001, "50% faster in it")


func test_the_boost_lingers_after_leaving() -> void:
	_build(["#####", "#.+.#", "#####"])
	GameSettings.speed_mist_linger = 2.0
	var player := _player_at(Vector2i(2, 1))
	var normal := GameSettings.player_speed
	_breathe(player, 0.5)
	player.spawn_at(Vector2i(3, 1))
	_breathe(player, 1.9)
	assert_true(player.is_speed_boosted(), "still fast 1.9 s out")
	assert_true(player.get_speed() > normal)
	_breathe(player, 0.2)
	assert_false(player.is_speed_boosted(), "gone after 2 s")
	assert_almost_eq(player.get_speed(), normal, 0.001)


func test_the_boost_trails_the_way_the_player_really_moves() -> void:
	_build(["#####", "#.+.#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	var sprite: PlayerSprite = player._sprite
	player.position += Vector2(3.0, 4.0)  # moving down-right, not along an axis
	player._show_state()
	assert_true(sprite._boost_direction.is_equal_approx(Vector2(0.6, 0.8)), "any angle: %s" % sprite._boost_direction)
	player._show_state()
	assert_true(sprite._boost_direction.is_equal_approx(Vector2(0.6, 0.8)), "kept while standing still")
	player.position += Vector2(Grid.TILE_SIZE * 3, 0)  # a teleport
	player._show_state()
	assert_true(sprite._boost_direction.is_equal_approx(Vector2(0.6, 0.8)), "a jump isn't a direction")


func test_speed_mist_doesnt_speed_up_bombs() -> void:
	_build(["#######", "#.....#", "#######"], [".......", "..+++..", "......."])
	GameSettings.bomb_move_delay = 0.05
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	await wait_seconds(0.15)
	assert_true(arena.bombs.has(Vector2i(2, 1)) or arena.bombs.has(Vector2i(3, 1)) or arena.bombs.has(Vector2i(4, 1)),
		"still on its normal pace through the mist: %s" % [arena.bombs.keys()])


# --- Poison mist --------------------------------------------------------------------

func test_poison_mist_kills_after_its_time() -> void:
	_build(["#####", "#.x.#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	_breathe(player, 2.9)
	assert_true(player.is_alive, "alive at 2.9 s")
	assert_almost_eq(player.poison, 2.9 / 3.0, 0.001, "the dose builds up")
	_breathe(player, 0.1)
	assert_false(player.is_alive, "dead at 3 s")
	assert_eq(arena.get_effect_count(), 1)
	assert_true(arena._effects.get_child(0) is PoisonDeathEffect, "a poison death")


func test_leaving_in_time_and_coming_back_leaves_less_time() -> void:
	# 2 s in, 1 s out (a third better), back in: 2 s more kills.
	_build(["#####", "#.x.#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	_breathe(player, 2.0)
	player.spawn_at(Vector2i(3, 1))
	_breathe(player, 1.0)
	assert_almost_eq(player.poison, 1.0 / 3.0, 0.001, "a third of the way back")
	player.spawn_at(Vector2i(2, 1))
	_breathe(player, 1.9)
	assert_true(player.is_alive, "alive 1.9 s after coming back")
	_breathe(player, 0.1)
	assert_false(player.is_alive, "dead 2 s after coming back")


func test_players_get_over_it_completely() -> void:
	_build(["#####", "#.x.#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	_breathe(player, 2.5)
	player.spawn_at(Vector2i(3, 1))
	_breathe(player, 2.4)
	assert_true(player.poison > 0.0, "not over it yet")
	_breathe(player, 0.1)
	assert_eq(player.poison, 0.0, "over it within 3 s")


func test_poison_times_are_settings() -> void:
	_build(["#####", "#.x.#", "#####"])
	GameSettings.poison_mist_time = 1.0
	GameSettings.poison_recovery_time = 0.5
	var player := _player_at(Vector2i(2, 1))
	_breathe(player, 0.5)
	player.spawn_at(Vector2i(3, 1))
	_breathe(player, 0.5)
	assert_eq(player.poison, 0.0, "recovers twice as fast as it builds")
	player.spawn_at(Vector2i(2, 1))
	_breathe(player, 1.0)
	assert_false(player.is_alive)


func test_invincible_players_dont_die_of_poison() -> void:
	_build(["#####", "#.x.#", "#####"])
	GameSettings.debug_invincible = true
	var player := _player_at(Vector2i(2, 1))
	_breathe(player, 5.0)
	assert_true(player.is_alive)


func test_poison_only_works_once_the_round_is_on() -> void:
	_build(["#####", "#.x.#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	player.controls_enabled = false
	player.process_mode = Node.PROCESS_MODE_INHERIT
	await wait_seconds(0.2)
	assert_eq(player.poison, 0.0, "no dose during the countdown")
	player.controls_enabled = true
	await wait_seconds(0.2)
	assert_true(player.poison > 0.0)


# --- Editor ---------------------------------------------------------------------------

func test_the_editor_paints_into_layers_and_erases_one() -> void:
	var editor: Control = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	var cell := Vector2i(2, 2)
	for tile in [LevelData.Tile.ICE, LevelData.Tile.SOFT_BLOCK, LevelData.Tile.POISON_MIST]:
		editor._select_tile(tile)
		editor._on_cell_painted(cell, false, false)
	var level: LevelData = editor._level
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.ICE)
	assert_eq(level.get_tile(cell, LevelData.Layer.SOLID), LevelData.Tile.SOFT_BLOCK)
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.POISON_MIST)
	editor._select_tile(LevelData.Tile.HARD_BLOCK)
	editor._on_cell_painted(cell, true, false)
	assert_eq(level.get_tile(cell, LevelData.Layer.SOLID), LevelData.Tile.EMPTY, "erases what stands there")
	assert_eq(level.get_tile(cell, LevelData.Layer.FLOOR), LevelData.Tile.ICE, "not the floor")
	assert_eq(level.get_tile(cell, LevelData.Layer.EFFECT), LevelData.Tile.POISON_MIST, "nor the mist")
	editor._select_tile(LevelData.Tile.EMPTY)
	editor._on_cell_painted(cell, true, false)
	assert_eq(level.get_tile(cell), LevelData.Tile.EMPTY, "Empty erases the lot")
