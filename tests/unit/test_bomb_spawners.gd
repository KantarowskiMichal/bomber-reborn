extends TestCase
## Bomb spawners: their sequence (BombSpawnerProgram - reading and writing
## it, random picks) and what they do in the arena.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.powerup_drop_chance = 0.0
	GameSettings.bomb_spawner_fuse = 10.0
	GameSettings.bomb_spawner_range = 1


func _build(rows: Array[String], sequence: String, config := {}) -> Arena:
	var level := level_from_rows(rows)
	for x in level.width:
		for y in level.height:
			if level.get_tile(Vector2i(x, y), LevelData.Layer.SOLID) == LevelData.Tile.BOMB_SPAWNER:
				level.set_config(Vector2i(x, y), LevelData.Layer.SOLID, { "sequence": sequence }.merged(config))
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	return arena


# --- Reading and writing the sequence ----------------------------------------------

func test_reads_the_example() -> void:
	var result := BombSpawnerProgram.parse("open L R 1s; arm kick 1s; fire 0.5s; close L R 1s & arm none 1s")
	assert_eq(result["error"], "")
	var steps: Array = result["steps"]
	assert_eq(steps.size(), 5)
	assert_eq(steps[0]["type"], "open")
	assert_eq(steps[0]["sides"], ["L", "R"])
	assert_almost_eq(steps[0]["time"], 1.0)
	assert_eq(steps[1]["action"], "kick")
	assert_eq(steps[3]["together"], false)
	assert_eq(steps[4]["together"], true, "& joins it to the close")
	assert_eq(BombSpawnerProgram.groups(steps).size(), 4)


func test_writes_back_what_it_read() -> void:
	for text: String in ["open L R 1s; arm kick 1s; fire 0.5s; close L R 1s & arm none 1s",
			"open random 2 0.5s; arm throw 5 0.5s; fire random 1 0.3s; wait 1-3s; close all 0.5s",
			"arm random 2 0.25s & open U 0.5s; fire 0.3s"]:
		var steps: Array = BombSpawnerProgram.parse(text)["steps"]
		assert_eq(BombSpawnerProgram.to_text(steps), text)


func test_reads_loosely_written_text() -> void:
	var steps: Array = BombSpawnerProgram.parse("OPEN lr 1S;;  wait 2 ; fire").get("steps")
	assert_eq(steps.size(), 3)
	assert_eq(steps[0]["sides"], ["L", "R"])
	assert_almost_eq(steps[1]["time"], 2.0, 0.0001, "a wait's s can be left out")
	assert_almost_eq(steps[2]["time"], BombSpawnerProgram.DEFAULT_TIMES["fire"], 0.0001, "no time: the default")


func test_says_what_is_wrong_and_where() -> void:
	var cases := {
		"open L 1s; jump 1s": 11,
		"open X 1s": 0,
		"arm kick 99 1s": 0,
		"wait": 0,
		"open L 1s & ; fire": 11,
		"": 0,
		"fire Q 1s": 0,
		"arm random kick:0 1s": 0,
		"open random of 1s": 0,
		"fire fuse 99 1s": 0,
		"arm none 3 1s": 0,
	}
	for text: String in cases:
		var result := BombSpawnerProgram.parse(text)
		assert_ne(result["error"], "", "\"%s\" is wrong" % text)
		assert_eq(result["at"], cases[text], "where, in \"%s\"" % text)


func test_reads_and_writes_back_the_finer_settings() -> void:
	for text: String in ["open random 2 of U L R 1s", "close random 1 of D 0.5s", "fire L R 0.3s",
			"fire random 1 of U D fuse 1.5 range 4 0.3s", "arm L R throw 0.5s", "arm random kick:3 throw 0.5s",
			"arm kick 2-5 each 0.5s", "arm U random throw none:2 3 each 1s"]:
		var result := BombSpawnerProgram.parse(text)
		assert_eq(result["error"], "", text)
		assert_eq(BombSpawnerProgram.to_text(result["steps"]), text)
	var arm: Dictionary = BombSpawnerProgram.parse("arm L random kick:3 throw 2-4 each 1s")["steps"][0]
	assert_eq(arm["sides"], ["L"])
	assert_eq(arm["choices"], { "kick": 3, "throw": 1 })
	assert_eq([arm["tiles"], arm["tiles_max"]], [2, 4])
	assert_true(arm["each"])


func test_random_picks_only_from_the_ones_given() -> void:
	var rng := RandomNumberGenerator.new()
	var arm: Dictionary = BombSpawnerProgram.parse("arm random kick throw 2-4 1s")["steps"][0]
	var open: Dictionary = BombSpawnerProgram.parse("open random 1 of L R 1s")["steps"][0]
	var fire: Dictionary = BombSpawnerProgram.parse("fire random 1 of U D 1s")["steps"][0]
	var picked := {}
	for i in 80:
		var armed := BombSpawnerProgram.resolve(arm, [], rng)
		picked[armed["action"]] = true
		assert_true(armed["tiles"] >= 2 and armed["tiles"] <= 4, "how far: in the range")
		assert_true(BombSpawnerProgram.resolve(open, ["L"], rng)["sides"] == ["R"], "of L R, only R is shut")
		var fired: Array = BombSpawnerProgram.resolve(fire, ["U", "D", "L"], rng)["sides"]
		assert_true(fired == ["U"] or fired == ["D"], "never L")
	assert_eq(picked.keys().size(), 2, "kick and throw - never nothing")
	assert_false(picked.has("none"))


func test_weights_make_a_pick_likelier() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var counts := { "kick": 0, "throw": 0 }
	for i in 400:
		counts[BombSpawnerProgram.pick_arm({ "action": "random", "choices": { "kick": 3, "throw": 1 } }, rng)["action"]] += 1
	assert_true(counts["kick"] > counts["throw"] * 2, "about 3 to 1: %s" % counts)


func test_random_picks_only_from_what_it_can() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var open_two: Dictionary = BombSpawnerProgram.parse("open random 2 1s")["steps"][0]
	var fire_one: Dictionary = BombSpawnerProgram.parse("fire random 1 1s")["steps"][0]
	var wait: Dictionary = BombSpawnerProgram.parse("wait 1-3s")["steps"][0]
	var arm: Dictionary = BombSpawnerProgram.parse("arm random 1s")["steps"][0]
	var actions := {}
	for i in 50:
		var opened := BombSpawnerProgram.resolve(open_two, ["U"], rng)
		assert_eq(opened["sides"].size(), 2)
		assert_false("U" in opened["sides"], "only closed ones open")
		var fired := BombSpawnerProgram.resolve(fire_one, ["D", "L"], rng)
		assert_eq(fired["sides"].size(), 1)
		assert_true(fired["sides"][0] in ["D", "L"], "out of an open one")
		var waited := BombSpawnerProgram.resolve(wait, [], rng)
		assert_true(waited["time"] >= 1.0 and waited["time"] <= 3.0)
		actions[BombSpawnerProgram.resolve(arm, [], rng)["action"]] = true
	assert_eq(actions.keys().size(), 3, "kick, throw and none all come up")


func test_a_new_spawner_has_a_sequence_that_reads() -> void:
	assert_eq(BombSpawnerProgram.parse(LevelData.default_config(LevelData.Tile.BOMB_SPAWNER)["sequence"])["error"], "")


func test_its_sequence_is_saved_with_the_level() -> void:
	var level := LevelData.new(3, 3)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BOMB_SPAWNER, { "sequence": "fire 1s", "custom": true, "range": 99 })
	var config := LevelData.from_json(level.to_json()).get_config(Vector2i(1, 1), LevelData.Layer.SOLID)
	assert_eq(config["sequence"], "fire 1s")
	assert_eq(config["range"], LevelData.MAX_SPAWNER_RANGE, "kept in range")


# --- In the arena ------------------------------------------------------------------

func test_its_a_wall() -> void:
	_build(["#####", "#.X.#", "#####"], "wait 1s")
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.HARD_BLOCK)
	assert_false(arena.is_tile_walkable(Vector2i(2, 1)))


func test_nothing_happens_before_the_round_starts() -> void:
	_build(["#####", "#.X.#", "#####"], "open L R 0.05s; fire 0.05s")
	await wait_seconds(0.3)
	assert_false(arena.has_bomb_at(Vector2i(1, 1)))


func test_it_puts_bombs_out_of_its_open_sides() -> void:
	_build(["#####", "#...#", "#.X.#", "#...#", "#####"], "open L R 0.05s; fire 1s")
	arena.start_spawners()
	await wait_seconds(0.2)
	assert_true(arena.has_bomb_at(Vector2i(1, 2)), "left")
	assert_true(arena.has_bomb_at(Vector2i(3, 2)), "right")
	assert_false(arena.has_bomb_at(Vector2i(2, 1)), "not out of a closed one")
	assert_eq(arena.spawner_open_sides(Vector2i(2, 2)), ["L", "R"])


func test_armed_with_kick_its_bombs_slide_away() -> void:
	_build(["#########", "#...X...#", "#########"], "open L R 0.05s; arm kick 0.05s; fire 5s")
	arena.start_spawners()
	await wait_seconds(1.5)
	assert_true(arena.has_bomb_at(Vector2i(1, 1)), "slid to the wall on the left")
	assert_true(arena.has_bomb_at(Vector2i(7, 1)), "and on the right")


func test_a_kick_can_say_how_far() -> void:
	_build(["#########", "#...X...#", "#########"], "open R 0.05s; arm kick 1 0.05s; fire 5s")
	arena.start_spawners()
	await wait_seconds(1.0)
	assert_true(arena.has_bomb_at(Vector2i(6, 1)), "one tile on from where it came out")


func test_armed_with_throw_its_bombs_fly_over_crates() -> void:
	_build(["#########", "#...X.s.#", "#########"], "open R 0.05s; arm throw 2 0.05s; fire 5s")
	arena.start_spawners()
	await wait_seconds(1.5)
	assert_true(arena.has_bomb_at(Vector2i(7, 1)), "over the crate, 2 tiles on")


func test_no_bomb_where_one_cant_go_but_under_a_player_it_does() -> void:
	_build(["#######", "#.sXo.#", "#.....#", "#######"], "open all 0.05s; fire 5s")
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(3, 2))
	player.process_mode = Node.PROCESS_MODE_DISABLED
	arena.register_player(player)
	arena.start_spawners()
	await wait_seconds(0.2)
	assert_false(arena.has_bomb_at(Vector2i(2, 1)), "not on the crate")
	assert_false(arena.has_bomb_at(Vector2i(4, 1)), "not into the hole")
	assert_true(arena.has_bomb_at(Vector2i(3, 2)), "under the player")


func test_its_sequence_goes_round_and_round() -> void:
	_build(["#####", "#.X.#", "#####"], "open L 0.05s; close L 0.05s")
	arena.start_spawners()
	var seen := {}
	for i in 12:
		await wait_seconds(0.03)
		seen[arena.spawner_open_sides(Vector2i(2, 1)).size()] = true
	assert_eq(seen.size(), 2, "open and shut, again and again")


func test_its_own_bombs_or_the_matchs() -> void:
	GameSettings.bomb_spawner_range = 3
	_build(["#######", "#..X..#", "#######"], "open L 0.05s; fire 5s", { "custom": true, "range": 1, "fuse": 7.0 })
	arena.start_spawners()
	await wait_seconds(0.2)
	var bomb: Bomb = arena.bombs[Vector2i(2, 1)]
	assert_eq(bomb.explosion_range, 1)
	assert_almost_eq(bomb.fuse_time, 7.0, 0.01)


func test_each_hatch_can_be_armed_its_own_way() -> void:
	_build(["#########", "#.s.X.s.#", "#########"], "open L R 0.05s; arm L kick 1 0.05s & arm R throw 2 0.05s; fire 5s")
	arena.start_spawners()
	await wait_seconds(1.5)
	assert_true(arena.has_bomb_at(Vector2i(3, 1)), "kicked left - stopped by the crate")
	assert_true(arena.has_bomb_at(Vector2i(7, 1)), "thrown right - over the crate")


func test_it_fires_only_out_of_the_sides_given() -> void:
	_build(["#######", "#..X..#", "#######"], "open L R 0.05s; fire R 5s")
	arena.start_spawners()
	await wait_seconds(0.2)
	assert_true(arena.has_bomb_at(Vector2i(4, 1)))
	assert_false(arena.has_bomb_at(Vector2i(2, 1)), "L is open, but not fired out of")


func test_a_fire_step_can_give_its_bombs_their_own_fuse_and_range() -> void:
	GameSettings.bomb_spawner_range = 3
	_build(["#######", "#..X..#", "#######"], "open L 0.05s; fire fuse 6 range 5 5s")
	arena.start_spawners()
	await wait_seconds(0.2)
	var bomb: Bomb = arena.bombs[Vector2i(2, 1)]
	assert_eq(bomb.explosion_range, 5)
	assert_almost_eq(bomb.fuse_time, 6.0, 0.01)


func test_picking_for_every_bomb_keeps_the_pick_open() -> void:
	_build(["#######", "#..X..#", "#######"], "arm random kick throw each 0.05s; wait 5s")
	arena.start_spawners()
	await wait_seconds(0.2)
	var arm: Dictionary = arena._spawners[Vector2i(3, 1)]["arms"]["L"]
	assert_eq(arm["action"], "random", "picked when it fires")
	assert_eq(arm["choices"], { "kick": 1, "throw": 1 })


func test_the_ready_made_sequences_read() -> void:
	for preset: Array in SpawnerSequenceEditor.PRESETS:
		assert_eq(BombSpawnerProgram.parse(preset[1])["error"], "", preset[0])


func test_a_sequence_that_cant_be_read_does_nothing() -> void:
	_build(["#####", "#.X.#", "#####"], "make bombs please")
	arena.start_spawners()
	await wait_seconds(0.2)
	assert_false(arena.has_bomb_at(Vector2i(1, 1)))
	assert_true(arena.is_bomb_spawner(Vector2i(2, 1)))


func test_only_superbomb_fire_breaks_it() -> void:
	_build(["#######", "#..X..#", "#######"], "wait 5s")
	arena.explode_at(Vector2i(1, 1), 3)
	await wait_seconds(0.1)
	assert_true(arena.is_bomb_spawner(Vector2i(3, 1)), "ordinary fire stops at it")
	arena._create_explosion(Vector2i(1, 1), 3, false, false, true)
	await wait_seconds(0.1)
	assert_false(arena.is_bomb_spawner(Vector2i(3, 1)), "superbomb fire breaks it")
	assert_ne(arena.get_cell_type(Vector2i(3, 1)), Arena.CellType.HARD_BLOCK)
