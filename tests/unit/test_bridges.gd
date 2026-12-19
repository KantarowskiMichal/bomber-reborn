extends TestCase
## Brittle bridges (give way a moment after someone steps on them, maybe
## growing back) and timed bridges (come and go) - by the match's settings
## or a bridge's own.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.powerup_drop_chance = 0.0
	GameSettings.void_escape_time = 0.0
	GameSettings.brittle_bridge_delay = 0.3
	GameSettings.brittle_bridge_regrows = true
	GameSettings.brittle_bridge_regrow_time = 0.5
	GameSettings.timed_bridge_up_time = 0.4
	GameSettings.timed_bridge_down_time = 0.4


func _build(rows: Array[String], configs := {}) -> Arena:
	var level := level_from_rows(rows)
	for cell: Vector2i in configs:
		level.set_config(cell, LevelData.Layer.FLOOR, configs[cell])
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	return arena


func _player_at(cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	arena.register_player(player)
	return player


# --- The level file ----------------------------------------------------------------

func test_a_bridge_takes_the_whole_cell() -> void:
	var level := LevelData.new(3, 3)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.SOFT_BLOCK)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.GAS_MIST)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BRITTLE_BRIDGE)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.SOLID), LevelData.Tile.EMPTY)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.EFFECT), LevelData.Tile.EMPTY)
	assert_eq(level.get_tile(Vector2i(1, 1), LevelData.Layer.FLOOR), LevelData.Tile.BRITTLE_BRIDGE)


func test_a_bridges_own_timing_is_saved_and_kept_in_range() -> void:
	var level := LevelData.new(3, 3)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.TIMED_BRIDGE,
		{ "custom": true, "up_time": 2.5, "down_time": -4.0, "offset": 1.0, "id": 7 })
	var config := LevelData.from_json(level.to_json()).get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)
	assert_eq(config["custom"], true)
	assert_almost_eq(config["up_time"], 2.5)
	assert_almost_eq(config["down_time"], LevelData.MIN_BRIDGE_PHASE, 0.0001, "no shorter than the shortest")
	assert_almost_eq(config["offset"], 1.0)
	assert_false(config.has("id"), "only a bridge's own keys")


func test_a_new_bridge_goes_by_the_match() -> void:
	assert_eq(LevelData.default_config(LevelData.Tile.BRITTLE_BRIDGE)["custom"], false)
	assert_eq(LevelData.default_config(LevelData.Tile.TIMED_BRIDGE)["custom"], false)


# --- Brittle bridge ----------------------------------------------------------------

func test_a_brittle_bridge_gives_way_a_moment_after_someone_steps_on_it() -> void:
	GameSettings.brittle_bridge_regrows = false
	_build(["#####", "#.b.#", "#####"])
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	await wait_seconds(0.15)
	assert_false(arena.is_hole(Vector2i(2, 1)), "not yet")
	assert_true(player.is_alive)
	await wait_seconds(0.35)
	assert_true(arena.is_hole(Vector2i(2, 1)), "gone")
	assert_false(player.is_alive, "and they fell")


func test_it_keeps_falling_once_stepped_on() -> void:
	_build(["#####", "#.b.#", "#####"])
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	await wait_seconds(0.1)
	player.spawn_at(Vector2i(3, 1))  # off it again
	await wait_seconds(0.35)
	assert_true(arena.is_hole(Vector2i(2, 1)))
	assert_true(player.is_alive)


func test_nothing_gives_way_before_the_round_starts() -> void:
	_build(["#####", "#.b.#", "#####"])
	_player_at(Vector2i(2, 1))
	await wait_seconds(0.5)
	assert_false(arena.is_hole(Vector2i(2, 1)))


func test_a_ghost_doesnt_break_it() -> void:
	_build(["#####", "#.b.#", "#####"])
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	player.apply_blessing(Player.BlessingType.GHOST)
	await wait_seconds(0.5)
	assert_false(arena.is_hole(Vector2i(2, 1)))


func test_it_grows_back_when_set_to() -> void:
	_build(["#####", "#.b.#", "#####"])
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	await wait_seconds(0.1)
	player.spawn_at(Vector2i(3, 1))
	await wait_seconds(0.35)
	assert_true(arena.is_hole(Vector2i(2, 1)), "gone")
	await wait_seconds(0.6)
	assert_false(arena.is_hole(Vector2i(2, 1)), "back")
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.EMPTY, "floor again")
	assert_true(arena.bridges.is_up(Vector2i(2, 1)))


func test_its_own_timing_over_the_matchs() -> void:
	GameSettings.brittle_bridge_delay = 5.0
	_build(["#####", "#.b.#", "#####"],
		{ Vector2i(2, 1): { "custom": true, "delay": 0.1, "regrows": false, "regrow_time": 0.2 } })
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	await wait_seconds(0.25)
	assert_true(arena.is_hole(Vector2i(2, 1)), "its own short delay")
	player.spawn_at(Vector2i(1, 1))
	await wait_seconds(0.4)
	assert_true(arena.is_hole(Vector2i(2, 1)), "and it doesn't grow back")


func test_its_own_timing_unticked_goes_by_the_match() -> void:
	_build(["#####", "#.b.#", "#####"],
		{ Vector2i(2, 1): { "custom": false, "delay": 5.0 } })
	arena.bridges.start()
	_player_at(Vector2i(2, 1))
	await wait_seconds(0.45)
	assert_true(arena.is_hole(Vector2i(2, 1)), "the match's delay")


func test_a_bomb_on_it_drops_in() -> void:
	_build(["#####", "#.b.#", "#####"])
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	arena.place_bomb(Vector2i(2, 1), 1)
	await wait_seconds(0.1)
	player.spawn_at(Vector2i(1, 1))
	await wait_seconds(0.35)
	assert_false(arena.has_bomb_at(Vector2i(2, 1)))
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.HOLE)


# --- Timed bridge ------------------------------------------------------------------

func test_a_timed_bridge_comes_and_goes() -> void:
	_build(["#####", "#.t.#", "#####"])
	arena.bridges.start()
	assert_false(arena.is_hole(Vector2i(2, 1)), "up first")
	await wait_seconds(0.55)
	assert_true(arena.is_hole(Vector2i(2, 1)), "then gone")
	await wait_seconds(0.4)
	assert_false(arena.is_hole(Vector2i(2, 1)), "then back")


func test_it_stands_still_before_the_round_starts() -> void:
	_build(["#####", "#.t.#", "#####"])
	await wait_seconds(0.6)
	assert_false(arena.is_hole(Vector2i(2, 1)))


func test_its_offset_starts_it_into_its_cycle() -> void:
	_build(["#####", "#.t.#", "#####"],
		{ Vector2i(2, 1): { "offset": 0.5 } })  # (0.4 up, 0.4 down: 0.1 into gone)
	assert_true(arena.is_hole(Vector2i(2, 1)), "gone from the start")
	arena.bridges.start()
	await wait_seconds(0.45)
	assert_false(arena.is_hole(Vector2i(2, 1)), "back")


func test_someone_on_it_when_it_goes_falls() -> void:
	_build(["#####", "#.t.#", "#####"])
	arena.bridges.start()
	var player := _player_at(Vector2i(2, 1))
	await wait_seconds(0.55)
	assert_false(player.is_alive)


func test_its_own_up_and_down_times() -> void:
	_build(["#####", "#.t.#", "#####"],
		{ Vector2i(2, 1): { "custom": true, "up_time": 2.0, "down_time": 2.0 } })
	arena.bridges.start()
	await wait_seconds(0.6)
	assert_false(arena.is_hole(Vector2i(2, 1)), "still up - its own 2 s")


# --- With other things -------------------------------------------------------------

func test_superbomb_fire_leaves_a_bridge_be() -> void:
	_build(["#####", "#.t.#", "#####"])
	arena._create_explosion(Vector2i(1, 1), 2, false, false, true)
	await wait_seconds(0.1)
	assert_true(arena.bridges.has(Vector2i(2, 1)))


func test_falling_away_into_the_void_takes_a_bridge_for_good() -> void:
	_build(["#######", "#.t.b.#", "#######"], { Vector2i(2, 1): { "offset": 0.5 } })
	arena.make_void(Vector2i(2, 1))  # (gone just now)
	arena.make_void(Vector2i(4, 1))  # (up)
	arena.bridges.start()
	await wait_seconds(1.0)
	for cell: Vector2i in [Vector2i(2, 1), Vector2i(4, 1)]:
		assert_false(arena.bridges.has(cell), "no bridge at %s" % cell)
		assert_true(arena.is_hole(cell), "void at %s" % cell)


# --- Looks: styles, and joining up -------------------------------------------------

func _node(cell: Vector2i) -> BridgeTile:
	return arena.bridges.tile_at(cell)


func test_a_bridges_style_is_saved_and_one_it_cant_have_isnt() -> void:
	var level := LevelData.new(3, 3)
	level.set_tile(Vector2i(0, 0), LevelData.Tile.BRITTLE_BRIDGE, { "style": "glass" })
	level.set_tile(Vector2i(1, 0), LevelData.Tile.BRITTLE_BRIDGE, { "style": "shutter" })
	level.set_tile(Vector2i(2, 0), LevelData.Tile.TIMED_BRIDGE, { "style": "light" })
	var loaded := LevelData.from_json(level.to_json())
	assert_eq(loaded.get_config(Vector2i(0, 0), LevelData.Layer.FLOOR)["style"], "glass")
	assert_eq(loaded.get_config(Vector2i(1, 0), LevelData.Layer.FLOOR)["style"], "hover", "a timed bridge's style: the default")
	assert_eq(loaded.get_config(Vector2i(2, 0), LevelData.Layer.FLOOR)["style"], "light")
	assert_eq(LevelData.default_config(LevelData.Tile.TIMED_BRIDGE)["style"], "shutter")


func test_brittle_bridges_of_a_style_join_up_and_break_off_where_one_falls() -> void:
	var slab := { "style": "slab" }
	_build(["#####", "#bbb#", "#####"], { Vector2i(1, 1): slab, Vector2i(2, 1): slab, Vector2i(3, 1): { "style": "glass" } })
	var middle := _node(Vector2i(2, 1))
	assert_eq(middle._kin & TileConnections.W, TileConnections.W, "joins the slab next to it")
	assert_eq(middle._kin & TileConnections.E, 0, "not the glass")
	assert_eq(middle._links, middle._kin)
	arena.bridges.drop(Vector2i(1, 1), -1.0)
	assert_eq(middle._kin & TileConnections.W, TileConnections.W, "still joined to where it was...")
	assert_eq(middle._links & TileConnections.W, 0, "...but it's gone: broken off there")
	arena.bridges.raise(Vector2i(1, 1), -1.0)
	assert_eq(middle._links & TileConnections.W, TileConnections.W, "back")


func test_a_brittle_bridge_gone_for_good_still_leaves_a_broken_edge() -> void:
	var glass := { "style": "glass" }
	_build(["#####", "#bb.#", "#####"], { Vector2i(1, 1): glass, Vector2i(2, 1): glass })
	arena.bridges.drop(Vector2i(1, 1), -1.0)
	arena.make_void(Vector2i(1, 1))
	assert_false(arena.bridges.has(Vector2i(1, 1)))
	var left := _node(Vector2i(2, 1))
	assert_eq(left._kin & TileConnections.W, TileConnections.W)
	assert_eq(left._links & TileConnections.W, 0)


func test_hover_pads_stand_alone() -> void:
	_build(["#####", "#bb.#", "#####"])
	assert_eq(_node(Vector2i(1, 1))._kin, 0)


func test_timed_bridges_join_up_only_going_in_step() -> void:
	_build(["######", "#tttt#", "######"], {
		Vector2i(1, 1): { "offset": 0.0 },
		Vector2i(2, 1): { "custom": true, "up_time": 0.4, "down_time": 0.4, "offset": 0.8 },  # = the match's, a cycle on
		Vector2i(3, 1): { "offset": 0.2 },
		Vector2i(4, 1): { "offset": 0.2, "style": "light" },
	})
	assert_eq(_node(Vector2i(1, 1))._kin & TileConnections.E, TileConnections.E, "the same timing, in step")
	assert_eq(_node(Vector2i(2, 1))._kin & TileConnections.E, 0, "out of step")
	assert_eq(_node(Vector2i(3, 1))._kin & TileConnections.E, 0, "another style")


func _group(cell: Vector2i) -> Rect2i:
	return _node(cell)._group


func test_timed_bridges_go_over_the_way_they_are_set_to() -> void:
	_build(["#####", "#tt.#", "#####"], { Vector2i(2, 1): { "vertical": true } })
	assert_true(_node(Vector2i(1, 1)).crosses_sideways)
	assert_false(_node(Vector2i(2, 1)).crosses_sideways)
	assert_eq(_node(Vector2i(1, 1))._kin & TileConnections.E, 0, "only ones going the same way join up")


func test_timed_bridges_join_in_rectangles() -> void:
	# ----
	#   --    the two left columns: a bridge in the top row and one in the
	# ----    bottom; the two right ones: one bridge, all three rows.
	_build(["######", "#tttt#", "#..tt#", "#tttt#", "######"])
	assert_eq(_group(Vector2i(1, 1)), Rect2i(1, 1, 2, 1))
	assert_eq(_group(Vector2i(2, 3)), Rect2i(1, 3, 2, 1))
	assert_eq(_group(Vector2i(4, 2)), Rect2i(3, 1, 2, 3))
	assert_eq(_node(Vector2i(2, 1))._kin & TileConnections.E, 0, "not joined to the wider one")
	assert_eq(_node(Vector2i(3, 1))._kin & TileConnections.S, TileConnections.S)


func test_up_down_timed_bridges_join_in_rectangles_the_other_way() -> void:
	var up_down := { "vertical": true }
	var configs := {}
	var rows: Array[String] = ["#####", "#t.t#", "#t.t#", "#ttt#", "#ttt#", "#####"]
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "t":
				configs[Vector2i(x, y)] = up_down
	_build(rows, configs)
	assert_eq(_group(Vector2i(1, 1)), Rect2i(1, 1, 1, 2))
	assert_eq(_group(Vector2i(3, 2)), Rect2i(3, 1, 1, 2))
	assert_eq(_group(Vector2i(2, 4)), Rect2i(1, 3, 3, 2))
