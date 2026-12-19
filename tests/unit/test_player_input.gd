extends TestCase
## PlayerInput: one player's controls - from this machine's devices or sent
## by another machine - and how a player uses them.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")


func test_it_goes_over_the_wire_and_back() -> void:
	var sent := PlayerInput.new(Vector2(0.6, -0.8), true, false, Emotes.Emote.GG)
	var got := PlayerInput.from_wire(sent.to_wire())
	assert_eq(got.held, Vector2(0.6, -0.8))
	assert_true(got.bomb)
	assert_false(got.interact)
	assert_eq(got.emote, Emotes.Emote.GG)


func test_what_isnt_controls_is_turned_away() -> void:
	for data: Variant in [null, 5, [], [Vector2.ZERO, true], ["up", true, false, -1],
			[Vector2.ZERO, 1, false, -1], [Vector2(INF, 0), false, false, -1]]:
		assert_null(PlayerInput.from_wire(data), str(data))


func test_no_more_than_full_speed_and_no_such_emote() -> void:
	var got := PlayerInput.from_wire([Vector2(30, 40), false, false, 999])
	assert_almost_eq(got.held.length(), 1.0)
	assert_eq(got.emote, -1)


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


func test_a_press_is_worth_sending_reliably() -> void:
	assert_false(PlayerInput.new(Vector2.LEFT).has_press())
	assert_true(PlayerInput.new(Vector2.ZERO, false, true).has_press())
	assert_true(PlayerInput.new(Vector2.ZERO, false, false, 0).has_press())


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
	var start := player.position.x
	player._process(1.0 / 60.0)
	assert_eq(placed, [Vector2i(1, 1)], "the bomb, where they stood")
	assert_true(player.position.x > start, "and off to the right")
	player._process(1.0 / 60.0)
	assert_eq(placed.size(), 1, "one press, one bomb")
	assert_true(player.position.x > start + 1.0, "still held")
