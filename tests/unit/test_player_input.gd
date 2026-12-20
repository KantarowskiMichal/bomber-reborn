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
	var guessed_from := player.position.x
	player._process(1.0 / 60.0)
	assert_true(player.position.x > guessed_from, "no command this tick (late): carried on by a guess")
	assert_eq(placed.size(), 1, "but no press made up")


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


# --- Late commands: guessed (see Player._guess_step) -------------------------------

const TICK := 1.0 / 60.0


## Another machine's player in a long corridor (`rows`: "1" where they start).
func _remote_player(rows: Array[String] = ["##########", "#1.......#", "#........#", "##########"]) -> Player:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	player.peer = 7  # not this machine
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	return player


## `player` walks `held` for `ticks` ticks, a command each, as they come.
func _walk(player: Player, held: Vector2, ticks: int) -> void:
	for i in ticks:
		player.receive_input(PlayerInput.new(held))
		player._process(TICK)


func test_a_late_command_carries_them_on_their_way() -> void:
	var player := _remote_player()
	_walk(player, Vector2.RIGHT, 3)
	var x := player.position.x
	player._process(TICK)
	assert_true(player.position.x > x, "on the way they were going")
	assert_eq(player.remote_input.guessed, 1)


func test_the_real_commands_go_in_the_guess_s_place() -> void:
	var player := _remote_player()
	var shown := _remote_player()  # where its machine showed them: every command on time
	_walk(player, Vector2.RIGHT, 3)
	_walk(shown, Vector2.RIGHT, 3)
	for i in 2:
		player._process(TICK)  # late: guessed (right)
	assert_eq(player.remote_input.guessed, 2)
	# They'd turned down meanwhile: the guess was wrong.
	for i in 3:
		player.receive_input(PlayerInput.new(Vector2.DOWN))
	player._process(TICK)
	_walk(shown, Vector2.DOWN, 3)
	assert_eq(player.remote_input.guessed, 0)
	assert_eq(player.remote_input.waiting(), 0, "the guessed ticks' commands and this one's")
	assert_almost_eq(player.position.distance_to(shown.position), 0.0, 0.01,
		"where their machine showed them: %s vs %s" % [player.position, shown.position])


func test_a_right_guess_changes_nothing() -> void:
	var player := _remote_player()
	var shown := _remote_player()
	_walk(player, Vector2.RIGHT, 3)
	_walk(shown, Vector2.RIGHT, 6)
	for i in 2:
		player._process(TICK)
	var guessed_to := player.position
	for i in 3:
		player.receive_input(PlayerInput.new(Vector2.RIGHT))
	player._process(TICK)
	assert_almost_eq(player.position.distance_to(shown.position), 0.0, 0.01)
	assert_true(player.position.x > guessed_to.x, "on from the guess, no jump back")


func test_guessing_stops_after_a_while() -> void:
	var player := _remote_player()
	_walk(player, Vector2.RIGHT, 2)
	for i in InputQueue.GUESS_TICKS:
		player._process(TICK)
	var x := player.position.x
	player._process(TICK)
	assert_eq(player.position.x, x, "then they wait")
	assert_eq(player.remote_input.stalled_ticks, 1)
	assert_eq(player.remote_input.guessed_ticks, InputQueue.GUESS_TICKS)


func test_someone_standing_still_isnt_guessed() -> void:
	var player := _remote_player()
	_walk(player, Vector2.ZERO, 2)
	player._process(TICK)
	assert_eq(player.remote_input.guessed, 0)


func test_a_guess_doesnt_step_onto_a_pickup() -> void:
	var player := _remote_player(["#######", "#1....#", "#######"] as Array[String])
	var pickup := player.arena._add_powerup(Vector2i(3, 1), Powerup.Type.SPEED)
	while player.position.x < 3 * Grid.TILE_SIZE - 6.0:  # (just short of its tile)
		_walk(player, Vector2.RIGHT, 1)
	assert_eq(player.grid_pos, Vector2i(2, 1))
	for i in InputQueue.GUESS_TICKS:
		player._process(TICK)
	assert_eq(player.grid_pos, Vector2i(2, 1), "not onto it by a guess")
	assert_false(player.remote_input.may_guess(), "nor guessed any more")
	player.arena._process(TICK)
	assert_true(is_instance_valid(pickup) and not pickup.is_queued_for_deletion(), "nobody took it")
	for i in 3:
		player.receive_input(PlayerInput.new(Vector2.RIGHT))
	player._process(TICK)
	assert_eq(player.grid_pos, Vector2i(3, 1), "the real commands take them there")


func test_a_guess_doesnt_kick() -> void:
	var player := _remote_player(["########", "#1.....#", "########"] as Array[String])
	player.has_kick = true
	var bomb := player.arena.place_bomb(Vector2i(4, 1), 1)
	while bomb.get_hitbox_rect().position.x - player.position.x > player._hitbox_radius() + 6.0:
		_walk(player, Vector2.RIGHT, 1)
	assert_false(bomb.is_moving)
	for i in InputQueue.GUESS_TICKS:
		player._process(TICK)
	assert_false(bomb.is_moving, "a guess walks up to it, but doesn't kick it")
	for i in InputQueue.GUESS_TICKS + 1:
		player.receive_input(PlayerInput.new(Vector2.RIGHT))
	player._process(TICK)
	assert_true(bomb.is_moving, "the real commands do")
