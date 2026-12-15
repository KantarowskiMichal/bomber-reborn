extends TestCase
## Kick arrows, sticky goo, warp fields and teleporter pads.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.bomb_move_delay = 0.03
	GameSettings.bomb_fuse_time = 10.0


func _build(rows: Array[String]) -> Arena:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	return arena


func _player_at(cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	arena.register_player(player)
	return player


func _until(condition: Callable, seconds := 2.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


# --- Kick arrows --------------------------------------------------------------------

func test_a_bomb_placed_on_an_arrow_is_kicked_its_way() -> void:
	_build(["#######", "#.→...#", "#######"])
	arena.place_bomb(Vector2i(2, 1), 1)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(5, 1))), "slid off to the right, to the wall")


func test_an_arrow_turns_a_sliding_bomb() -> void:
	_build(["#####", "#...#", "#..↓#", "#...#", "#...#", "#####"])
	arena.place_bomb(Vector2i(1, 2), 1)
	arena.kick_bomb(Vector2i(1, 2), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(3, 4))), "turned down at the arrow")


# --- Sticky goo ---------------------------------------------------------------------

func test_goo_slows_players_down() -> void:
	_build(["#####", "#.g.#", "#####"])
	GameSettings.sticky_slowdown = 50.0
	var player := _player_at(Vector2i(1, 1))
	var normal := player.get_speed()
	player.try_move(Vector2i.RIGHT)
	assert_almost_eq(player.get_speed(), normal * 0.5, 0.001, "half speed in the goo")
	player.try_move(Vector2i.RIGHT)
	assert_almost_eq(player.get_speed(), normal, 0.001, "full speed out of it")


# --- Warp fields --------------------------------------------------------------------

func test_walking_into_a_warp_field_comes_out_the_other_side() -> void:
	_build(["########", "#..www.#", "########"])
	var player := _player_at(Vector2i(2, 1))
	player.try_move(Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(6, 1), "straight through the field")
	assert_eq(player.position, Grid.grid_to_world(Vector2i(6, 1)))


func test_the_way_out_is_where_the_line_leaves_the_field() -> void:
	# An L-shaped field: going down the long arm comes out at its end.
	_build(["#####", "#.w.#", "#.ww#", "#.w.#", "#...#", "#####"])
	assert_eq(arena.passage_exit(Vector2i(2, 1), Vector2i(2, 0), Vector2i.DOWN, false), Vector2i(2, 4))
	assert_eq(arena.passage_exit(Vector2i(2, 2), Vector2i(1, 2), Vector2i.RIGHT, false), Arena.NO_EXIT,
		"a wall where it would come out: no way through")


func test_a_blocked_warp_lets_you_stand_on_it() -> void:
	_build(["#######", "#..ww.#", "#######"])
	arena.place_bomb(Vector2i(5, 1), 1)
	var player := _player_at(Vector2i(2, 1))
	player.try_move(Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(3, 1), "the exit is blocked by a bomb")


func test_free_movement_warps_too() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build(["########", "#..www.#", "########"])
	var player := _player_at(Vector2i(2, 1))
	for i in 20:
		player.free_move(Vector2.RIGHT, 1.0 / 60.0)
	assert_eq(player.grid_pos, Vector2i(6, 1))


func test_a_kicked_bomb_warps_through() -> void:
	_build(["#########", "#..ww...#", "#########"])
	arena.place_bomb(Vector2i(2, 1), 1)
	arena.kick_bomb(Vector2i(2, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(7, 1))), "out the far side and on to the wall")



func test_a_kicked_bomb_bounces_off_a_warp_with_a_wall_behind_it() -> void:
	_build(["#########", "#.....ww#", "#########"])
	arena.place_bomb(Vector2i(4, 1), 1)
	arena.kick_bomb(Vector2i(4, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(1, 1))),
		"back out the way it went in, sliding on to the far wall: %s" % [arena.bombs.keys()])
	assert_false(arena.bombs.has(Vector2i(6, 1)), "not left lying in the field")


func test_a_kicked_bomb_bounces_off_a_warp_with_a_crate_behind_it() -> void:
	_build(["##########", "#....wws.#", "##########"])
	arena.place_bomb(Vector2i(3, 1), 1)
	arena.kick_bomb(Vector2i(3, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(1, 1))), "%s" % [arena.bombs.keys()])
	assert_true(arena.get_children().any(func(child: Node) -> bool: return child is WarpTrail), "a bolt in and back")

# --- Teleporters --------------------------------------------------------------------

func test_a_teleporter_takes_you_to_its_twin() -> void:
	_build(["#########", "#.A...A.#", "#########"])
	var player := _player_at(Vector2i(1, 1))
	player.try_move(Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(6, 1), "on the other pad")
	player.try_move(Vector2i.RIGHT)
	player.try_move(Vector2i.LEFT)
	assert_eq(player.grid_pos, Vector2i(2, 1), "stepping back on takes you back")


func test_arriving_on_a_pad_doesnt_send_you_back() -> void:
	_build(["#########", "#.A...A.#", "#########"])
	var player := _player_at(Vector2i(1, 1))
	player.try_move(Vector2i.RIGHT)
	player.try_move(Vector2i.UP)  # bumps the wall, stays on the pad
	assert_eq(player.grid_pos, Vector2i(6, 1))


func test_standing_on_a_pad_sends_you_again() -> void:
	GameSettings.teleporter_resend_time = 2.0
	# The right pad is walled in: you'd be stuck there.
	_build(["#########", "#.A...#A#", "#########"])
	var player := _player_at(Vector2i(1, 1))
	player.try_move(Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(7, 1), "on the walled-in pad")
	player._tick_teleporter_wait(1.5)
	assert_eq(player.grid_pos, Vector2i(7, 1), "not long enough yet")
	player._tick_teleporter_wait(0.6)
	assert_eq(player.grid_pos, Vector2i(2, 1), "sent back out")
	assert_eq(player.position, Grid.grid_to_world(Vector2i(2, 1)))
	player._tick_teleporter_wait(1.5)
	player.try_move(Vector2i.RIGHT)
	player._tick_teleporter_wait(1.0)
	player.try_move(Vector2i.LEFT)  # back on: over to the walled-in pad
	assert_eq(player.grid_pos, Vector2i(7, 1))
	player._tick_teleporter_wait(1.5)
	assert_eq(player.grid_pos, Vector2i(7, 1), "stepping off started the wait over")
	GameSettings.teleporter_resend_time = 0.0
	player._tick_teleporter_wait(100.0)
	assert_eq(player.grid_pos, Vector2i(7, 1), "0 = never")


func test_pads_lead_to_pads_with_the_same_id() -> void:
	_build(["#########", "#AB...BA#", "#########"])
	assert_eq(arena.teleporter_exits(Vector2i(1, 1)), [Vector2i(7, 1)] as Array[Vector2i])
	assert_eq(arena.teleporter_exits(Vector2i(2, 1)), [Vector2i(6, 1)] as Array[Vector2i])
	assert_eq(arena.get_teleporter_id(Vector2i(2, 1)), 2)


func test_with_more_than_two_pads_you_go_to_a_random_other_one() -> void:
	var level := level_from_rows(["#########", "#.......#", "#########"])
	for x in [2, 4, 6]:
		level.set_tile(Vector2i(x, 1), LevelData.Tile.TELEPORTER, { "id": 7, "color": "ff00ff" })
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	arena.rng.seed = 1
	var seen := {}
	for i in 40:
		var exit := arena.passage_exit(Vector2i(2, 1), Vector2i(1, 1), Vector2i.RIGHT, false)
		assert_ne(exit, Vector2i(2, 1), "never the pad you stepped on")
		seen[exit] = true
	assert_eq(seen.keys().size(), 2, "both other pads come up: %s" % [seen.keys()])


func test_a_pad_with_no_room_isnt_picked() -> void:
	var level := level_from_rows(["#########", "#.......#", "#########"])
	for x in [2, 4, 6]:
		level.set_tile(Vector2i(x, 1), LevelData.Tile.TELEPORTER, { "id": 3 })
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	arena.place_bomb(Vector2i(4, 1), 1)
	for i in 20:
		assert_eq(arena.passage_exit(Vector2i(2, 1), Vector2i(1, 1), Vector2i.RIGHT, false), Vector2i(6, 1))


func test_pads_show_their_own_color() -> void:
	var level := level_from_rows(["#####", "#...#", "#####"])
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TELEPORTER, { "id": 1, "color": Color.RED })
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	var pad: Teleporter = arena._teleporters[Vector2i(1, 1)]
	assert_eq(pad.color.to_html(false), Color.RED.to_html(false))


func test_a_bomb_on_a_pad_goes_to_its_twin() -> void:
	_build(["#########", "#.A...A.#", "#########"])
	arena.place_bomb(Vector2i(2, 1), 1)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(6, 1))), "teleported")
	await wait_seconds(0.2)
	assert_true(arena.bombs.has(Vector2i(6, 1)), "and stays there (no ping-pong)")


func test_a_sliding_bomb_carries_on_from_the_twin() -> void:
	_build(["##########", "#..A..A..#", "##########"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(8, 1))), "slid on from the other pad")


func test_no_teleport_onto_a_bomb() -> void:
	_build(["#########", "#.A...A.#", "#########"])
	arena.place_bomb(Vector2i(2, 1), 1)  # it teleports over, and stays on the twin
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(6, 1))))
	var player := _player_at(Vector2i(1, 1))
	player.try_move(Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(2, 1), "the twin is taken: stays on the pad")


func test_a_bomb_goes_through_a_pad_onto_another_bomb() -> void:
	_build(["#########", "#.A...A.#", "#########"])
	var first := arena.place_bomb(Vector2i(2, 1), 1)
	assert_true(await _until(func() -> bool: return arena.bombs.get(Vector2i(6, 1)) == first))
	var second := arena.place_bomb(Vector2i(2, 1), 1)
	assert_true(await _until(func() -> bool: return arena.bombs_at(Vector2i(6, 1)).size() == 2), "through anyway")
	assert_false(arena.has_bomb_at(Vector2i(2, 1)), "the first pad is free again")
	assert_eq(arena.bombs[Vector2i(6, 1)], first, "the newcomer lies under the one that was there")
	assert_true(second in arena.ground_bombs(), "players still bump into it")
	arena.throw_bomb(Vector2i(6, 1), Vector2i.LEFT)
	assert_eq(arena.bombs.get(Vector2i(6, 1)), second, "the one underneath takes the cell")


func test_a_bomb_goes_through_a_pad_onto_a_player() -> void:
	_build(["#########", "#.A...A.#", "#########"])
	_player_at(Vector2i(6, 1))
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	assert_true(await _until(func() -> bool: return bomb.grid_pos == Vector2i(6, 1)), "on the player's pad")


# --- Launchers ----------------------------------------------------------------------

## Shoots a bomb lying at `from` up and onto `target` (as a launcher does).
func _lob(from: Vector2i, target: Vector2i) -> Bomb:
	var bomb := arena.place_bomb(from, 0)
	arena._take_bomb(from, bomb)
	arena._track_bomb_movement(bomb)
	bomb.lob_to(target, arena)
	return bomb


## [true] once the bomb has gone off (a list, so a lambda can set it).
func _went_off(bomb: Bomb) -> Array[bool]:
	var flag: Array[bool] = [false]
	bomb.exploded.connect(func(_cell: Vector2i, _range: int) -> void: flag[0] = true)
	return flag


func test_a_lobbed_bomb_cant_be_set_off_in_the_air() -> void:
	GameSettings.explosion_duration = 3.0
	_build(["#######", "#.....#", "#######"])
	var bomb := _lob(Vector2i(1, 1), Vector2i(5, 1))
	var went_off := _went_off(bomb)
	bomb.trigger_explosion()
	assert_false(bomb.has_exploded(), "not up there")
	arena._create_explosion(Vector2i(5, 1), 0)  # fire waiting where it lands
	await wait_seconds(0.3)
	assert_false(bomb.has_exploded(), "still in the air")
	assert_true(await _until(func() -> bool: return went_off[0]), "goes off as it lands in the fire")


func test_a_lobbed_bomb_landing_on_a_bomb_lies_under_it() -> void:
	_build(["#######", "#.....#", "#######"])
	var bomb := _lob(Vector2i(1, 1), Vector2i(5, 1))
	var there := arena.place_bomb(Vector2i(5, 1), 1)  # got there meanwhile
	var went_off := _went_off(bomb)
	assert_true(await _until(func() -> bool: return bomb in arena.bombs_at(Vector2i(5, 1))), "landed")
	await get_tree().physics_frame
	assert_false(went_off[0], "doesn't go off")
	assert_false(there.has_exploded(), "neither does the other one")
	assert_eq(arena.bombs_at(Vector2i(5, 1)), [there, bomb] as Array[Bomb], "both lie there, ticking")


func test_a_lobbed_bomb_goes_through_a_burning_pad() -> void:
	GameSettings.explosion_duration = 3.0
	_build(["#######", "#..A.A#", "#######"])
	var bomb := _lob(Vector2i(1, 1), Vector2i(3, 1))
	arena._create_explosion(Vector2i(3, 1), 0)
	assert_true(await _until(func() -> bool: return arena.bombs.get(Vector2i(5, 1)) == bomb), "sent on")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_false(bomb.has_exploded(), "the pad came first, and there's no fire over there")


func test_a_lobbed_bomb_can_go_off_after_teleporting() -> void:
	GameSettings.explosion_duration = 3.0
	_build(["#######", "#..A.A#", "#######"])
	var went_off := _went_off(_lob(Vector2i(1, 1), Vector2i(3, 1)))
	arena._create_explosion(Vector2i(5, 1), 0)  # fire on the far pad
	assert_true(await _until(func() -> bool: return went_off[0]))


func test_nothing_is_aimed_at_warp_fields() -> void:
	_build(["#####", "#.w.#", "#####"])
	assert_true(LevelData.has_flag(LevelData.Tile.WARP, LevelData.TileFlag.NO_DROP_TARGET))
	assert_false(LevelData.has_flag(LevelData.Tile.ICE, LevelData.TileFlag.NO_DROP_TARGET))
	assert_false(arena.is_sky_target(Vector2i(2, 1)), "no bombs or missiles from the sky")
	assert_true(arena.is_sky_target(Vector2i(3, 1)))
	assert_eq(arena.launch_targets(Vector2i(1, 1)), [Vector2i(3, 1)] as Array[Vector2i], "no launched bombs")


# --- In levels ----------------------------------------------------------------------

func test_special_tiles_fall_into_the_void() -> void:
	_build(["######", "#→gwA#", "######"])
	for x in range(1, 5):
		arena.make_void(Vector2i(x, 1))
	assert_eq(arena.get_arrow_direction(Vector2i(1, 1)), Vector2i.ZERO)
	assert_false(arena.is_sticky(Vector2i(2, 1)))
	assert_false(arena.is_warp(Vector2i(3, 1)))
	assert_eq(arena.get_teleporter_id(Vector2i(4, 1)), -1)


func test_free_movement_warps_at_an_angle() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build(["##########", "#........#", "#..www...#", "#..www...#", "#..www...#", "#........#", "##########"])
	var player := _player_at(Vector2i(2, 1))
	player.position = Grid.grid_to_world(Vector2i(2, 1)) + Vector2(10, 10)
	var heading := Vector2(1, 1).normalized()
	var start := player.position
	for i in 60:
		player.free_move(heading, 1.0 / 60.0)
		if player.grid_pos.x >= 6:
			break
	assert_eq(player.grid_pos, Vector2i(6, 5), "came out diagonally, at the far corner")
	var travelled := (player.position - start).normalized()
	assert_almost_eq(travelled.angle(), heading.angle(), 0.12, "still on the same diagonal line")


func test_the_angle_decides_where_you_come_out() -> void:
	_build(["##########", "#........#", "#..www...#", "#..www...#", "#..www...#", "#........#", "##########"])
	var into := Grid.grid_to_world(Vector2i(3, 2)) + Vector2(-30, 0)  # just inside the left edge
	var straight := arena.warp_exit_point(into, Vector2.RIGHT, 10.0)
	var slanted := arena.warp_exit_point(into, Vector2(1, 0.6), 10.0)
	assert_eq(Grid.world_to_grid(straight), Vector2i(6, 2), "straight across")
	assert_eq(Grid.world_to_grid(slanted), Vector2i(6, 4), "lower down when heading down at an angle")
	arena.place_bomb(Vector2i(6, 2), 1)
	assert_eq(Grid.world_to_grid(arena.warp_exit_point(into, Vector2.RIGHT, 10.0)), Vector2i(2, 2),
		"a bomb where it comes out: bounces back out the way it came")


func test_a_blocked_edge_reflects_the_way_through() -> void:
	_build(["##########", "#........#", "#..www.#.#", "#..www#..#", "#..www...#", "#........#", "##########"])
	# Heading right and down from the top-left: the wall at (6,3) is in the way.
	var into := Grid.grid_to_world(Vector2i(3, 2)) + Vector2(-30, 0)
	var path := arena.warp_path(into, Vector2(1, 0.5), 10.0)
	assert_eq(path.size(), 3, "one bounce")
	var bounce := path[1]
	assert_eq(Grid.world_to_grid(bounce).x, 5, "bounced off the field's right edge")
	var out_dir := (path[2] - bounce).normalized()
	assert_true(out_dir.x < 0.0 and out_dir.y > 0.0, "reflected: back left, still heading down")


func test_a_closed_in_field_gives_up() -> void:
	_build(["#####", "#www#", "#www#", "#####"])
	var into := Grid.grid_to_world(Vector2i(1, 1))
	assert_true(arena.warp_path(into, Vector2(1, 0.3), 10.0).is_empty(), "no way out at all")
	assert_eq(arena.warp_exit_point(into, Vector2(1, 0.3), 10.0), Vector2.INF)


func test_after_the_clean_bounces_the_angle_gets_shaken_up() -> void:
	# A corridor of warp, closed off right and left except one gap above: a
	# straight-across ray would bounce between the ends forever.
	_build(["#########", "####.####", "#wwwwwww#", "#########"])
	var into := Grid.grid_to_world(Vector2i(1, 2))
	var path := arena.warp_path(into, Vector2.RIGHT, 10.0)
	assert_false(path.is_empty(), "found the gap")
	assert_true(path.size() - 2 > Arena.WARP_CLEAN_BOUNCES, "only after the clean bounces")
	assert_eq(Grid.world_to_grid(path[path.size() - 1]), Vector2i(4, 1), "out through the gap")


# --- Goo and bombs, thrown bombs and warps ---------------------------------------------

func test_goo_slows_a_kicked_bomb() -> void:
	GameSettings.bomb_move_delay = 0.05
	GameSettings.sticky_bomb_slowdown = 75.0
	_build(["#########", "#...ggg.#", "#########"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	var start := Time.get_ticks_msec()
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(7, 1)), 3.0))
	var took := (Time.get_ticks_msec() - start) / 1000.0
	assert_true(took > 0.6, "slower through the goo: %.2f s" % took)


func test_fully_sticky_goo_stops_a_kicked_bomb() -> void:
	GameSettings.sticky_bomb_slowdown = 100.0
	_build(["#########", "#...ggg.#", "#########"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	await wait_seconds(0.8)
	assert_true(arena.bombs.has(Vector2i(4, 1)), "stuck in the first goo tile")
	var bomb: Bomb = arena.bombs[Vector2i(4, 1)]
	assert_false(bomb.is_moving, "really stopped - not just crawling")
	arena.kick_bomb(Vector2i(4, 1), Vector2i.RIGHT)
	await wait_seconds(0.3)
	assert_true(arena.bombs.has(Vector2i(4, 1)), "and it can't be kicked out again")


func test_a_bomb_slows_only_from_the_goo_edge() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.SMOOTH
	GameSettings.bomb_move_delay = 0.4
	GameSettings.sticky_bomb_slowdown = 100.0
	_build(["#######", "#..g..#", "#######"])
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	arena.kick_bomb(Vector2i(2, 1), Vector2i.RIGHT)
	await wait_seconds(0.2)  # half a step at full speed
	var edge := Grid.grid_to_world(Vector2i(2, 1)).x + Grid.TILE_SIZE * 0.5
	assert_almost_eq(bomb.position.x, edge, 6.0, "at the goo's edge on time - not slowed on the floor")
	await wait_seconds(0.8)
	assert_almost_eq(bomb.position.x, Grid.grid_to_world(Vector2i(3, 1)).x, 1.0, "then squelched to a stop on the goo")


func test_wading_through_goo_ripples() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build(["#######", "#.ggg.#", "#######"])
	var player := _player_at(Vector2i(1, 1))
	for i in 30:
		player.free_move(Vector2.RIGHT, 1.0 / 60.0)
		player._ripple_goo()
	var ripples := arena.get_children().filter(func(child: Node) -> bool: return child is GooRipple)
	assert_true(ripples.size() >= 2, "rings in the goo: %d" % ripples.size())


func test_a_thrown_bomb_flies_through_a_warp_field() -> void:
	GameSettings.bomb_throw_distance = 4
	GameSettings.bomb_fly_delay = 0.03
	# Thrown from 1: one tile to 2, through the field (3-5), three more: 6, 7, 8.
	_build(["###########", "#...www...#", "###########"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.throw_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(8, 1))), "landed 3 tiles past the field")



func test_a_thrown_bomb_bounces_off_a_warp_with_a_wall_behind_it() -> void:
	GameSettings.bomb_throw_distance = 4
	GameSettings.bomb_fly_delay = 0.03
	# Thrown from 1: 2, 3, 4, then the field (5-7) has a wall behind it - back
	# out it comes, and its last tile takes it back to 3.
	_build(["#########", "#....www#", "#########"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.throw_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return arena.bombs.has(Vector2i(3, 1))), "%s" % [arena.bombs.keys()])
	assert_false(arena.bombs.has(Vector2i(5, 1)), "not on the field")

func test_going_through_a_warp_shows_the_way_through() -> void:
	_build(["########", "#..www.#", "########"])
	var player := _player_at(Vector2i(2, 1))
	player.try_move(Vector2i.RIGHT)
	assert_true(arena.get_children().any(func(child: Node) -> bool: return child is WarpTrail), "a bolt across the field")
	assert_true(player.get_children().any(func(child: Node) -> bool: return child is TeleportFlash), "a flash on the player")


# --- Bomb launchers -----------------------------------------------------------------------

func _lob_time() -> float:
	return Bomb.LOB_WIND_UP + Bomb.LOB_TIME + 0.5


func test_a_launcher_lands_bombs_only_where_players_can_put_one() -> void:
	_build(["#########", "#L.si→A#", "#owgv.A.#", "#########"])
	arena.spawn_powerup(Vector2i(7, 2), Powerup.Type.KICK)
	var targets := arena.launch_targets(Vector2i(1, 1))
	for allowed in [Vector2i(2, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(3, 2), Vector2i(4, 2),
			Vector2i(5, 2), Vector2i(6, 2), Vector2i(7, 2)]:  # (7, 2): on the pickup
		assert_has(targets, allowed, "%s is fine" % allowed)
	for not_allowed in [Vector2i(1, 1), Vector2i(3, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(0, 0)]:
		assert_does_not_have(targets, not_allowed, "never %s" % not_allowed)


func test_a_bomb_placed_in_a_launcher_is_shot_out() -> void:
	_build(["#######", "#L....#", "#.....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	await get_tree().process_frame
	assert_true(bomb.is_lobbed, "up it goes")
	assert_false(arena.bombs.has(Vector2i(1, 1)), "off the grid while it flies")
	assert_null(arena.get_flying_bomb_at(bomb.grid_pos), "nobody can bat it away")
	await wait_seconds(_lob_time())
	assert_false(bomb.is_flying)
	assert_ne(bomb.grid_pos, Vector2i(1, 1), "landed somewhere else")
	assert_eq(arena.bombs.get(bomb.grid_pos), bomb, "and lies there")


func test_a_kicked_bomb_falls_into_a_launcher() -> void:
	_build(["#######", "#..L..#", "#.....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	assert_true(await _until(func() -> bool: return bomb.is_lobbed))


func test_a_fuse_that_runs_out_in_the_air_goes_off_on_landing() -> void:
	GameSettings.bomb_fuse_time = 0.3
	_build(["#######", "#L....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	bomb.lob_to(Vector2i(5, 1), arena)
	await wait_seconds(0.4)
	assert_true(is_instance_valid(bomb) and bomb.is_flying, "still up there with its fuse out")
	await wait_seconds(_lob_time())
	assert_true(arena.is_burning(Vector2i(5, 1)) or not is_instance_valid(bomb), "went off where it landed")


func test_a_spent_bomb_landing_on_a_teleporter_goes_through_first() -> void:
	GameSettings.bomb_fuse_time = 0.3
	GameSettings.explosion_duration = 1.0
	_build(["#########", "#L.A..A.#", "#########"])
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	bomb.lob_to(Vector2i(3, 1), arena)
	await wait_seconds(_lob_time())
	assert_true(arena.is_burning(Vector2i(6, 1)), "went off at the twin")
	assert_false(arena.is_burning(Vector2i(3, 1)), "not where it came down")


func test_landing_in_another_launcher_goes_up_again() -> void:
	_build(["#######", "#L...L#", "#######"])
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	bomb.lob_to(Vector2i(5, 1), arena)
	await wait_seconds(_lob_time())
	assert_true(bomb.is_lobbed or bomb.grid_pos != Vector2i(5, 1), "straight back up")
