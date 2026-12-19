extends TestCase
## Buttons and what they're wired to - gates, belts, pads, launchers, timed
## bridges, bomb spawners, gas vents - and gas vents themselves.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.powerup_drop_chance = 0.0
	GameSettings.void_escape_time = 0.0
	GameSettings.gas_mist_regrow = 0.0
	GameSettings.conveyor_move_interval = 0.1


func _build(rows: Array[String], configs := {}, zones := {}) -> Arena:
	var level := level_from_rows(rows)
	for cell: Vector2i in configs:
		_set_config(level, cell, configs[cell])
	for cell: Vector2i in zones:
		level.set_launch_zones(cell, zones[cell])
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	return arena


static func _set_config(level: LevelData, cell: Vector2i, changes: Dictionary) -> void:
	for layer in LevelData.Layer.size():
		if LevelData.is_configurable(level.get_tile(cell, layer)):
			level.set_config(cell, layer, changes)


func _player_at(cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	arena.register_player(player)
	return player


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


## Watches channel 1 for `seconds`: true if it was on at any point.
func _watch_channel(seconds: float) -> bool:
	var seen_on := false
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		seen_on = seen_on or arena.wiring.is_channel_on(1)
	return seen_on


func _gas_cells() -> Array:
	var cells: Array = []
	for x in arena.width:
		for y in arena.height:
			if arena.get_mist(Vector2i(x, y)) == LevelData.Tile.GAS_MIST:
				cells.append(Vector2i(x, y))
	return cells


# --- In the level -------------------------------------------------------------------

func test_their_settings_are_saved_and_kept_in_range() -> void:
	var level := level_from_rows(["#######", "#PG>VA#", "#######"])
	level.set_config(Vector2i(1, 1), LevelData.Layer.FLOOR, { "channel": 500, "mode": "bogus", "time": 0.0 })
	level.set_config(Vector2i(4, 1), LevelData.Layer.FLOOR, { "amount": 0, "radius": 99.0, "interval": 0.0, "zone": -3 })
	level.set_config(Vector2i(3, 1), LevelData.Layer.FLOOR, { "channel": 4, "invert": true })
	var loaded := LevelData.from_json(level.to_json())
	var button := loaded.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)
	assert_eq(button["channel"], LevelData.MAX_CHANNEL)
	assert_eq(button["mode"], "hold")
	assert_almost_eq(button["time"], 0.1, 0.001)
	var vent := loaded.get_config(Vector2i(4, 1), LevelData.Layer.FLOOR)
	assert_eq(vent["amount"], 1)
	assert_almost_eq(vent["radius"], LevelData.MAX_VENT_RADIUS, 0.001)
	assert_almost_eq(vent["interval"], LevelData.MIN_VENT_INTERVAL, 0.001)
	assert_eq(vent["zone"], 0)
	assert_eq(loaded.get_config(Vector2i(3, 1), LevelData.Layer.FLOOR), { "channel": 4, "invert": true }, "a belt can be wired")
	assert_eq(loaded.get_config(Vector2i(2, 1), LevelData.Layer.SOLID)["channel"], 1, "a gate starts on channel 1, as a button does")
	assert_eq(loaded.get_config(Vector2i(5, 1), LevelData.Layer.FLOOR)["channel"], 0, "a pad isn't wired till it's told")
	assert_eq(LevelData.layer_of(LevelData.Tile.GAS_VENT), LevelData.Layer.FLOOR, "a vent is a floor tile")


func test_gates_and_buttons_keep_their_look() -> void:
	var level := level_from_rows(["#####", "#PG.#", "#####"])
	level.set_config(Vector2i(1, 1), LevelData.Layer.FLOOR, { "style": "rune" })
	level.set_config(Vector2i(2, 1), LevelData.Layer.SOLID, { "style": "bogus" })
	var loaded := LevelData.from_json(level.to_json())
	assert_eq(loaded.get_config(Vector2i(1, 1), LevelData.Layer.FLOOR)["style"], "rune")
	assert_eq(loaded.get_config(Vector2i(2, 1), LevelData.Layer.SOLID)["style"], LevelData.GATE_STYLES[0],
		"an unknown look falls back to the first")
	_build(["#####", "#PG.#", "#####"], { Vector2i(1, 1): { "style": "mushroom" }, Vector2i(2, 1): { "style": "shutter" } })
	var gate: GateTile = arena.wiring.gate_at(Vector2i(2, 1))
	assert_eq(gate.style, "shutter")
	assert_eq(arena.wiring.button_at(Vector2i(1, 1)).style, "mushroom")
	assert_not_null(gate.housing(), "a shutter has its housing overhead")


func test_a_shutters_housing_is_over_walkers_and_under_whats_in_the_air() -> void:
	_build(["##########", "#..G.....#", "##########"], { Vector2i(3, 1): { "style": "shutter" } })
	GameSettings.bomb_throw_distance = 3
	var housing: Node2D = arena.wiring.gate_at(Vector2i(3, 1)).housing()
	var player := _player_at(Vector2i(1, 1))
	var bomb := arena.place_bomb(Vector2i(4, 1), 1)
	assert_true(housing.z_index > player.z_index, "a player walks under it")
	assert_true(housing.z_index > bomb.z_index, "a bomb slides under it")
	assert_false(housing.z_as_relative)
	arena.throw_bomb(Vector2i(4, 1), Vector2i.RIGHT)
	assert_true(housing.z_index < bomb.z_index, "a thrown bomb goes over it")
	assert_true(housing.z_index < Bomb.LOB_Z, "so does a lobbed one")
	assert_true(housing.z_index < Player.LAUNCH_Z, "and a flung player")


# --- Buttons and gates ------------------------------------------------------------

func test_a_gate_is_a_wall_till_its_button_is_held() -> void:
	_build(["#######", "#P.G..#", "#######"])
	assert_eq(arena.get_cell_type(Vector2i(3, 1)), Arena.CellType.HARD_BLOCK)
	var player := _player_at(Vector2i(1, 1))
	await _frames()
	assert_true(arena.wiring.is_channel_on(1))
	assert_true(arena.wiring.is_gate_open(Vector2i(3, 1)))
	assert_true(arena.is_tile_walkable(Vector2i(3, 1)))
	player.spawn_at(Vector2i(5, 1))
	await _frames()
	assert_false(arena.wiring.is_gate_open(Vector2i(3, 1)), "let go: it shuts")
	assert_eq(arena.get_cell_type(Vector2i(3, 1)), Arena.CellType.HARD_BLOCK)


func test_a_gate_doesnt_shut_on_whoever_is_in_it() -> void:
	_build(["#######", "#P.G..#", "#######"])
	var presser := _player_at(Vector2i(1, 1))
	await _frames()
	var inside := _player_at(Vector2i(3, 1))
	presser.spawn_at(Vector2i(2, 1))
	await _frames()
	assert_true(arena.wiring.is_gate_open(Vector2i(3, 1)), "someone's in it")
	inside.spawn_at(Vector2i(5, 1))
	await _frames()
	assert_false(arena.wiring.is_gate_open(Vector2i(3, 1)), "now it shuts")


func test_a_bomb_lying_on_a_button_holds_it_down() -> void:
	_build(["#######", "#.P.G.#", "#######"])
	arena.place_bomb(Vector2i(2, 1), 1)
	await _frames()
	assert_true(arena.wiring.is_gate_open(Vector2i(4, 1)))


func test_a_kicked_bomb_presses_it_while_sliding_over() -> void:
	_build(["##########", "#...P....#", "#.......G#", "##########"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	var seen_on := await _watch_channel(2.0)
	assert_true(seen_on, "on while it went over")
	assert_true(arena.has_bomb_at(Vector2i(8, 1)), "slid on to the wall")
	assert_false(arena.wiring.is_channel_on(1), "off again once it's gone past")


func test_a_flying_bomb_doesnt_press_it() -> void:
	_build(["#########", "#..P....#", "#######G#", "#########"])
	GameSettings.bomb_throw_distance = 4
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.throw_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	var seen_on := await _watch_channel(2.0)
	assert_false(seen_on, "it went over in the air")
	assert_true(arena.has_bomb_at(Vector2i(5, 1)))


func test_a_toggle_button_switches_each_press() -> void:
	_build(["#######", "#P.G..#", "#######"], { Vector2i(1, 1): { "mode": "toggle" } })
	var player := _player_at(Vector2i(1, 1))
	await _frames()
	player.spawn_at(Vector2i(2, 1))
	await _frames()
	assert_true(arena.wiring.is_gate_open(Vector2i(3, 1)), "on, and stays on")
	player.spawn_at(Vector2i(1, 1))
	await _frames()
	player.spawn_at(Vector2i(2, 1))
	await _frames()
	assert_false(arena.wiring.is_gate_open(Vector2i(3, 1)), "pressed again: off")


func test_a_once_button_stays_on_for_good() -> void:
	_build(["#######", "#P.G..#", "#######"], { Vector2i(1, 1): { "mode": "once" } })
	var player := _player_at(Vector2i(1, 1))
	await _frames()
	player.spawn_at(Vector2i(2, 1))
	await _frames()
	player.spawn_at(Vector2i(1, 1))
	await _frames()
	player.spawn_at(Vector2i(2, 1))
	await _frames()
	assert_true(arena.wiring.is_gate_open(Vector2i(3, 1)))


func test_a_timer_button_stays_on_a_while_after_its_let_go() -> void:
	_build(["#######", "#P.G..#", "#######"], { Vector2i(1, 1): { "mode": "timer", "time": 0.3 } })
	var player := _player_at(Vector2i(1, 1))
	await _frames()
	player.spawn_at(Vector2i(5, 1))
	await wait_seconds(0.15)
	assert_true(arena.wiring.is_gate_open(Vector2i(3, 1)), "still counting down")
	await wait_seconds(0.3)
	assert_false(arena.wiring.is_gate_open(Vector2i(3, 1)), "time's up")


func test_any_button_on_a_channel_keeps_it_on() -> void:
	_build(["#######", "#P.P.G#", "#######"])
	var first := _player_at(Vector2i(1, 1))
	await _frames()
	var second := _player_at(Vector2i(3, 1))
	first.spawn_at(Vector2i(2, 1))
	await _frames()
	assert_true(arena.wiring.is_gate_open(Vector2i(5, 1)), "the other one's still held")
	second.spawn_at(Vector2i(4, 1))
	await _frames()
	assert_false(arena.wiring.is_channel_on(1))


func test_buttons_only_work_their_own_channel() -> void:
	_build(["#######", "#P.G..#", "#######"], { Vector2i(3, 1): { "channel": 2 } })
	_player_at(Vector2i(1, 1))
	await _frames()
	assert_false(arena.wiring.is_gate_open(Vector2i(3, 1)))


func test_an_inverted_gate_shuts_while_its_channel_is_on() -> void:
	_build(["#######", "#P.G..#", "#######"], { Vector2i(3, 1): { "invert": true } })
	assert_true(arena.wiring.is_gate_open(Vector2i(3, 1)), "open from the start")
	_player_at(Vector2i(1, 1))
	await _frames()
	assert_false(arena.wiring.is_gate_open(Vector2i(3, 1)))


# --- What else can be wired -------------------------------------------------------

func test_a_wired_belt_runs_only_while_its_channel_is_on() -> void:
	_build(["########", "#P.>...#", "########"], { Vector2i(3, 1): { "channel": 1 } })
	arena.place_bomb(Vector2i(3, 1), 1)
	await wait_seconds(0.3)
	assert_true(arena.has_bomb_at(Vector2i(3, 1)), "standing still")
	assert_true(arena.wiring.is_switched_off(Vector2i(3, 1)))
	_player_at(Vector2i(1, 1))
	await wait_seconds(0.4)
	assert_false(arena.has_bomb_at(Vector2i(3, 1)), "carried on")


func test_a_switched_off_pad_sends_nothing_anywhere() -> void:
	_build(["########", "#P.A.A.#", "########"], { Vector2i(3, 1): { "channel": 1 } })
	arena.place_bomb(Vector2i(3, 1), 1)
	await wait_seconds(0.3)
	assert_true(arena.has_bomb_at(Vector2i(3, 1)), "stays on the pad")
	assert_eq(arena.teleporter_exits(Vector2i(5, 1)), [] as Array[Vector2i], "nor can anything come out on it")


func test_a_wired_timed_bridge_is_up_while_its_channel_is_on() -> void:
	_build(["#######", "#P.t..#", "#######"], { Vector2i(3, 1): { "channel": 1, "wire_mode": "up" } })
	arena.bridges.start()
	assert_false(arena.bridges.is_up(Vector2i(3, 1)), "down till it's switched on")
	var player := _player_at(Vector2i(1, 1))
	await _frames()
	assert_true(arena.bridges.is_up(Vector2i(3, 1)))
	await wait_seconds(1.5)
	assert_true(arena.bridges.is_up(Vector2i(3, 1)), "its timer doesn't take it away")
	player.spawn_at(Vector2i(2, 1))
	await _frames()
	assert_false(arena.bridges.is_up(Vector2i(3, 1)))


func test_a_wired_spawner_goes_once_round_its_sequence_per_press() -> void:
	_build(["#######", "#P.X..#", "#######"], { Vector2i(3, 1): { "channel": 1, "wire_mode": "round",
		"sequence": "open R 0.05s; fire 0.05s; close R 0.05s" } })
	arena.spawners.start()
	await wait_seconds(0.3)
	assert_false(arena.has_bomb_at(Vector2i(4, 1)), "nothing till it's pressed")
	_player_at(Vector2i(1, 1))
	await wait_seconds(0.3)
	assert_true(arena.has_bomb_at(Vector2i(4, 1)), "a round")
	assert_eq(arena.spawners.open_sides(Vector2i(3, 1)), [], "and done: shut")
	arena.defuse_bomb(arena.bombs[Vector2i(4, 1)])
	await wait_seconds(0.4)
	assert_false(arena.has_bomb_at(Vector2i(4, 1)), "held down: still only the one round")


func test_tiles_wired_alike_and_in_step_still_join() -> void:
	_build(["######", "#tt.P#", "######"], { Vector2i(1, 1): { "channel": 1 }, Vector2i(2, 1): { "channel": 2 } })
	assert_false(arena.bridges.joins(Vector2i(1, 1), Vector2i(2, 1)), "on other channels: apart")


# --- Gas vents ----------------------------------------------------------------------

func test_a_vent_puffs_gas_out_nearest_first_up_to_its_radius() -> void:
	_build(["#######", "#.....#", "#..V..#", "#.....#", "#######"],
		{ Vector2i(3, 2): { "radius": 1.0, "interval": 0.1, "amount": 1 } })
	arena.vents.start()
	await wait_seconds(0.15)
	assert_eq(_gas_cells(), [Vector2i(3, 2)], "its own tile first")
	await wait_seconds(1.0)
	var cells := _gas_cells()
	assert_eq(cells.size(), 5, "it and the four round it: %s" % [cells])
	for cell: Vector2i in cells:
		assert_true(Vector2(cell - Vector2i(3, 2)).length() <= 1.0)


func test_a_vent_puffs_several_tiles_at_once() -> void:
	_build(["#######", "#.....#", "#..V..#", "#.....#", "#######"],
		{ Vector2i(3, 2): { "radius": 1.0, "interval": 0.3, "amount": 3 } })
	arena.vents.start()
	await wait_seconds(0.35)
	assert_eq(_gas_cells().size(), 3)


func test_gas_doesnt_go_through_walls() -> void:
	_build(["#####", "#V#.#", "#####"], { Vector2i(1, 1): { "radius": 3.0, "interval": 0.05, "amount": 5 } })
	arena.vents.start()
	await wait_seconds(0.3)
	assert_eq(_gas_cells(), [Vector2i(1, 1)])


func test_a_vent_with_a_zone_fills_that() -> void:
	_build(["#######", "#V....#", "#######"], { Vector2i(1, 1): { "zone": 3, "interval": 0.05, "amount": 5 } },
		{ Vector2i(4, 1): [3], Vector2i(5, 1): [3] })
	arena.vents.start()
	await wait_seconds(0.3)
	var cells := _gas_cells()
	cells.sort()
	assert_eq(cells, [Vector2i(1, 1), Vector2i(4, 1), Vector2i(5, 1)], "its zone (and its own tile)")


func test_a_wired_vent_puffs_only_while_its_channel_is_on() -> void:
	_build(["#######", "#P..V.#", "#######"], { Vector2i(4, 1): { "channel": 1, "interval": 0.05 } })
	arena.vents.start()
	await wait_seconds(0.3)
	assert_eq(_gas_cells(), [])
	_player_at(Vector2i(1, 1))
	await wait_seconds(0.3)
	assert_false(_gas_cells().is_empty())


func test_vent_gas_goes_up_like_any_gas_and_comes_again() -> void:
	_build(["#######", "#.....#", "#..V..#", "#.....#", "#######"],
		{ Vector2i(3, 2): { "radius": 1.0, "interval": 0.05, "amount": 5 } })
	arena.vents.start()
	await wait_seconds(0.2)
	assert_eq(_gas_cells().size(), 5)
	var ignited := []
	arena.happened.connect(func(kind: String, _data: Dictionary) -> void:
		if kind == "gas":
			ignited.append(true))
	arena.explode_at(Vector2i(2, 1), 1)
	await _frames()
	assert_false(ignited.is_empty(), "the fire set it off")
	await wait_seconds(1.2)
	assert_eq(_gas_cells().size(), 5, "puffed out again")
