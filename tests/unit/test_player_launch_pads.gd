extends TestCase
## Player launch pads (LevelData.Tile.PLAYER_LAUNCHER): a player who steps on
## one is flung high up onto a tile of its landing zone (none: anywhere) -
## somewhere safe with GameSettings.player_launch_safe_landing.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.bomb_fuse_time = 10.0


func _build(rows: Array[String], level_setup := Callable()) -> void:
	arena = add_temp(ArenaScene.instantiate())
	var level := level_from_rows(rows)
	if level_setup.is_valid():
		level_setup.call(level)
	arena.build(level)


func _player(at: Vector2i, id := 1) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.player_id = id
	player.arena = arena
	add_temp(player)
	player.spawn_at(at)
	arena.register_player(player)
	player.apply_starting_stats()
	return player


func test_stepping_on_a_pad_flings_the_player() -> void:
	_build(["#######", "#J....#", "#.....#", "#######"])
	var player := _player(Vector2i(1, 1))
	await _frames(2)
	assert_true(player.is_airborne, "up in the air")
	assert_false(player.is_alive, "out of reach of everything")
	assert_true(player.is_in_round(), "still in the round")
	await wait_seconds(2.0)
	assert_false(player.is_airborne, "down")
	assert_true(player.is_alive)
	assert_ne(player.grid_pos, Vector2i(1, 1), "somewhere else")
	assert_false(arena.is_player_launcher(player.grid_pos))


func test_fire_cant_touch_them_up_there() -> void:
	_build(["#######", "#J....#", "#.....#", "#######"])
	var player := _player(Vector2i(1, 1))
	await _frames(2)
	arena.place_bomb(Vector2i(1, 2), 2).trigger_explosion()
	await _frames(2)
	assert_true(player.is_airborne, "still flying, unhurt")


func test_they_land_in_its_zone() -> void:
	_build(["#########", "#J......#", "#.......#", "#########"], func(level: LevelData) -> void:
		level.set_tile(Vector2i(1, 1), LevelData.Tile.PLAYER_LAUNCHER, { "id": 3 })
		level.set_launch_zone(Vector2i(6, 2), 3))
	var player := _player(Vector2i(1, 1))
	await _frames(2)
	assert_eq(arena._player_landings.find_key(player), Vector2i(6, 2))


func test_safe_landing_keeps_away_from_bombs() -> void:
	GameSettings.player_launch_safe_landing = true
	_build(["#########", "#J......#", "#.......#", "#.......#", "#########"])
	arena.place_bomb(Vector2i(5, 2), 3)
	var player := _player(Vector2i(1, 1))
	for i in 20:
		var target := arena.player_launch_target(player, Vector2i(1, 1))
		assert_false(arena.is_in_bomb_reach(target), "out of the bomb's reach: %s" % target)
		assert_true(arena.has_escape_route(target), "room to bomb and get away: %s" % target)


func test_without_safe_landing_anywhere_goes() -> void:
	GameSettings.player_launch_safe_landing = false
	_build(["#####", "#J..#", "#####"])
	arena.place_bomb(Vector2i(3, 1), 3)
	var player := _player(Vector2i(1, 1))
	assert_eq(arena.player_launch_target(player, Vector2i(1, 1)), Vector2i(2, 1), "the only free tile, in reach or not")


func test_with_nowhere_to_go_they_stay() -> void:
	_build(["####", "#J.#", "####"])
	arena.place_bomb(Vector2i(2, 1), 3)
	var player := _player(Vector2i(1, 1))
	await _frames(2)
	assert_false(player.is_airborne)
	assert_true(player.is_alive)


func test_bombs_lie_on_a_pad_like_on_floor() -> void:
	_build(["#####", "#J..#", "#####"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	await _frames(2)
	assert_true(arena.has_bomb_at(Vector2i(1, 1)))
	assert_false(bomb.is_lobbed)


func test_the_editor_knows_the_pad() -> void:
	assert_true(LevelData.is_configurable(LevelData.Tile.PLAYER_LAUNCHER))
	assert_eq(LevelData.default_config(LevelData.Tile.PLAYER_LAUNCHER), { "id": 1, "channel": 0, "invert": false })
	assert_eq(LevelData.layer_of(LevelData.Tile.PLAYER_LAUNCHER), LevelData.Layer.FLOOR)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
