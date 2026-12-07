extends TestCase
## A kicked bomb sliding towards a player (moving freely) stops in the
## middle of a tile - the one before the player's tile (their grid_pos). It
## can end up overlapping part of them: then moving towards it kicks it (or,
## without kick, gets them no further in), moving away or along it is free,
## and once they're clear of it it's solid again. They can't walk through it
## or throw it.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

const STEP := 1.0 / 60.0

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	GameSettings.bomb_move_delay = 0.05
	GameSettings.bomb_fuse_time = 10.0


func _build() -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#########", "#.......#", "#.......#", "#.......#", "#########"]))
	player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(6, 2))
	arena.register_player(player)


## The player's middle on (4, 2), 10 px in: their body reaches 16 px into
## (3, 2) - a bomb in the middle of (3, 2) overlaps them by 8 px.
func _stand_next_to_the_bombs_stop() -> void:
	player.position = Grid.grid_to_world(Vector2i(4, 2)) + Vector2(-22, 0)
	player.grid_pos = Vector2i(4, 2)


## Kicks a bomb lying on (1, 2) to the right and waits for it to stop.
func _kick() -> Bomb:
	var bomb := arena.place_bomb(Vector2i(1, 2), 1)
	player.free_move(Vector2.ZERO, STEP)  # sees it lying there (it didn't appear on them)
	arena.kick_bomb(Vector2i(1, 2), Vector2i.RIGHT)
	for i in 300:
		await get_tree().process_frame
		if bomb.is_settled():
			break
	player.free_move(Vector2.ZERO, STEP)
	return bomb


func _move(direction: Vector2, frames := 20) -> void:
	for i in frames:
		player.free_move(direction, STEP)


func test_it_stops_in_the_middle_of_the_tile_before_the_player() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	var bomb := await _kick()
	assert_eq(bomb.grid_pos, Vector2i(3, 2), "the tile before the player's")
	assert_eq(bomb.position, Grid.grid_to_world(Vector2i(3, 2)), "in its middle")
	assert_true(player.overlaps_rect(bomb.get_hitbox_rect()), "overlapping part of them")
	assert_true(bomb in player._overlapping_bombs, "tracked")
	assert_false(bomb in player._passable_bombs, "not passable")


func test_a_player_on_the_next_tile_stops_it_there() -> void:
	_build()
	player.spawn_at(Vector2i(3, 2))
	var bomb := await _kick()
	assert_eq(bomb.grid_pos, Vector2i(2, 2))
	assert_eq(bomb.position, Grid.grid_to_world(Vector2i(2, 2)))


func test_moving_away_is_free_and_then_its_solid() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	var bomb := await _kick()
	var start := player.position
	player.free_move(Vector2.RIGHT, STEP)
	assert_true(player.position.x > start.x, "walks away, not pushed or held")
	_move(Vector2.RIGHT)
	assert_false(player.overlaps_rect(bomb.get_hitbox_rect()))
	assert_true(player._overlapping_bombs.is_empty(), "no longer tracked")
	_move(Vector2.LEFT, 40)
	assert_false(player.overlaps_rect(bomb.get_hitbox_rect()), "solid again")
	assert_eq(bomb.grid_pos, Vector2i(3, 2), "and not kicked (no kick)")


func test_moving_along_it_is_free() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	var bomb := await _kick()
	var start := player.position
	_move(Vector2.DOWN, 5)
	assert_true(player.position.y > start.y, "moves down")
	assert_almost_eq(player.position.x, start.x, 0.01, "not pushed sideways")
	assert_eq(bomb.grid_pos, Vector2i(3, 2), "not kicked")


func test_moving_towards_it_kicks_it() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	player.has_kick = true
	var bomb := await _kick()
	_move(Vector2.LEFT, 2)
	assert_true(bomb.is_moving, "kicked")
	for i in 120:
		await get_tree().process_frame
		if bomb.is_settled():
			break
	assert_eq(bomb.grid_pos, Vector2i(1, 2), "away to the far wall")


func test_moving_towards_it_without_kick_gets_no_further_in() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	var bomb := await _kick()
	var start := player.position
	_move(Vector2.LEFT)
	assert_true(player.position.x >= start.x - 0.01, "no further in")
	assert_eq(player.grid_pos, Vector2i(4, 2), "can't walk through it")
	assert_eq(bomb.grid_pos, Vector2i(3, 2))


func test_moving_diagonally_towards_it_kicks_it() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	player.has_kick = true
	var bomb := await _kick()
	_move(Vector2(-1, 1).normalized(), 2)
	assert_true(bomb.is_moving, "any part of the movement towards it kicks it")


func test_it_cant_be_thrown_from_next_to_it() -> void:
	_build()
	_stand_next_to_the_bombs_stop()
	player.has_throw = true
	var bomb := await _kick()
	player.use_bomb_action()
	assert_eq(arena.bombs.get(Vector2i(3, 2)), bomb, "not on the player's tile: stays")
