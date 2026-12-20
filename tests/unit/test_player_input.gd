extends TestCase
## PlayerInput: one player's controls - from this machine's devices or sent
## by another machine - and how a player uses them.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")


func test_presses_wait_until_theyre_used() -> void:
	var waiting := PlayerInput.new()
	waiting.add(PlayerInput.new(Vector2.RIGHT, true))
	waiting.add(PlayerInput.new(Vector2.UP))
	assert_eq(waiting.held, Vector2.UP, "the newest direction")
	var taken := waiting.take()
	assert_true(taken.bomb, "not lost by the frame after it")
	assert_eq(taken.held, Vector2.UP)
	assert_false(waiting.take().bomb, "used up")
	assert_eq(waiting.held, Vector2.UP, "the direction stays held")


func test_another_machines_player_walks_and_drops_bombs_with_what_it_sent() -> void:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#1....#", "#######"]))
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	player.peer = 7  # not this machine
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void: placed.append(cell))
	player.receive_input(PlayerInput.new(Vector2.RIGHT, true))
	player.receive_input(PlayerInput.new(Vector2.RIGHT))
	var start := player.position.x
	player._process(1.0 / 60.0)
	assert_eq(placed, [Vector2i(1, 1)], "the bomb, where they stood")
	assert_true(player.position.x > start, "and off to the right")
	player._process(1.0 / 60.0)
	assert_eq(placed.size(), 1, "one press, one bomb")
	assert_true(player.position.x > start + 1.0, "still held")
	var stopped := player.position.x
	player._process(1.0 / 60.0)
	assert_eq(player.position.x, stopped, "no command this tick (late): it waits, not made up")


func test_presses_sent_while_a_player_cant_act_are_dropped() -> void:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#1....#", "#######"]))
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	player.peer = 7  # not this machine
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void: placed.append(cell))
	player.controls_enabled = false  # (the countdown)
	player.receive_input(PlayerInput.new(Vector2.RIGHT, true, true))
	player._process(1.0 / 60.0)
	player.controls_enabled = true  # GO!
	player.receive_input(PlayerInput.new(Vector2.RIGHT))  # (the next tick's: still holding right)
	var start := player.position.x
	player._process(1.0 / 60.0)
	assert_eq(placed, [], "no bomb from a press before GO")
	assert_true(player.position.x > start, "but the direction they hold, they walk")
