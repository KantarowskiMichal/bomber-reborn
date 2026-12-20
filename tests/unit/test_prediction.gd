extends TestCase
## Online, a client moves its own players as their controls say, at once
## (Player.predict) - a command a tick, each of which the host uses once, a
## tick each (InputQueue) - and checks what the host says against what it
## showed (Player.reconcile): right, nothing changes; wrong, it goes again
## from where the host has them, and what's shown moves over smoothly.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const TICK := 1.0 / 60.0
const LEVEL: Array[String] = ["#########", "#1......#", "#.#.#.#.#", "#.......#", "#########"]

## The host's arena and player (played from another machine), and the
## client's (ours, predicted).
var host_player: Player
var mine: Player
var client_arena: Arena
var _number := 0


func before_each() -> void:
	super.before_each()
	_number = 0
	var host_arena: Arena = add_temp(ArenaScene.instantiate())
	host_arena.build(level_from_rows(LEVEL))
	host_player = _player_in(host_arena, 7)  # (another machine's)
	client_arena = add_temp(ArenaScene.instantiate())
	client_arena.build(level_from_rows(LEVEL))
	client_arena.authority = false  # an online client
	mine = _player_in(client_arena, Net.local_peer_id())
	mine.replicated = true
	mine.predicted = true


func _player_in(arena: Arena, peer: int) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	player.peer = peer
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	return player


## A tick holding `held`: predicted here, sent there and used.
func _tick(held: Vector2, on_host := true) -> int:
	_number += 1
	mine.predict(_number, held)
	if on_host:
		host_player.receive_commands([[_number, PlayerInput.new(held)]])
		host_player._process(TICK)
	return _number


## The host's answer as a snapshot brings it: where it has the player, and
## the newest command it used.
func _host_says(used: int) -> void:
	mine.target_position = host_player.position
	mine._host_cell = host_player.grid_pos
	mine.reconcile(used, Vector2.INF)


func test_a_predicted_player_moves_at_once_as_the_host_will() -> void:
	var start := mine.position
	for held: Vector2 in [Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT]:
		_tick(held)
	mine._process(TICK)
	assert_true(mine.position.x > start.x, "moved without waiting for the host")
	for i in 40:  # round a corner and down a corridor
		_tick(Vector2.RIGHT if i < 20 else Vector2.DOWN)
	assert_almost_eq(mine._sim.distance_to(host_player.position), 0.0, 0.001, "just where the host has them")


func test_what_the_host_agrees_with_stays() -> void:
	for i in 10:
		_tick(Vector2.RIGHT)
	var shown := mine._sim
	_host_says(_number)
	assert_eq(mine._sim, shown)
	assert_eq(mine._offset, Vector2.ZERO, "nothing to fix")
	assert_true(mine._history.is_empty(), "nothing left to check")


func test_the_host_disagreeing_goes_again_from_where_it_has_them() -> void:
	for i in 5:
		_tick(Vector2.RIGHT)
	var used := _number
	host_player.position.y += 6.0  # (something pushed them, there)
	for i in 5:
		_tick(Vector2.RIGHT, false)  # (on the way: the host hasn't used these yet)
	var shown_before := mine._shown_position()
	_host_says(used)
	assert_almost_eq(mine._sim.y, host_player.position.y, 0.01, "where the host has them")
	assert_true(mine._sim.x > host_player.position.x + 1.0, "with the commands since gone again")
	assert_almost_eq(mine._shown_position().distance_to(shown_before), 0.0, 0.01, "no jump on screen")
	for i in 30:
		mine._process(TICK)
	assert_almost_eq(mine.position.distance_to(mine._sim), 0.0, 0.1, "it moves over in a few frames")


func test_far_off_it_jumps() -> void:
	for i in 3:
		_tick(Vector2.RIGHT)
	host_player.position = Grid.grid_to_world(Vector2i(7, 3))  # (a teleport, say)
	host_player.grid_pos = Vector2i(7, 3)
	_host_says(_number)
	mine._process(TICK)
	assert_eq(mine.position, mine._sim, "no gliding across the arena")


func test_heard_twice_is_heard_once() -> void:
	for i in 3:
		_tick(Vector2.RIGHT)
	_host_says(_number)
	var sim := mine._sim
	mine.target_position += Vector2(0, 5)  # (an older snapshot's word, say)
	mine.reconcile(_number - 1, Vector2.INF)
	assert_eq(mine._sim, sim)


func test_during_the_countdown_they_stand_still() -> void:
	mine.controls_enabled = false
	var start := mine._sim
	for i in 10:
		_tick(Vector2.RIGHT, false)
	assert_eq(mine._sim, start)


func test_a_bomb_they_kick_is_shown_kicked_at_once() -> void:
	mine.has_kick = true
	client_arena.apply_event("bomb", { "id": 1, "cell": Vector2i(3, 1), "range": 2, "color": Color.BLACK,
		"fuse": 30.0, "quiet": true })
	var bomb: Bomb = client_arena._replica_bombs[1]
	for i in 60:
		_tick(Vector2.RIGHT, false)
	assert_true(bomb.is_led(), "kicked here, ahead of the host (see Bomb.lead_slide)")
	assert_true(bomb.is_moving)


func test_a_bomb_stops_them_without_kick() -> void:
	client_arena.apply_event("bomb", { "id": 1, "cell": Vector2i(3, 1), "range": 2, "color": Color.BLACK,
		"fuse": 30.0, "quiet": true })
	var bomb: Bomb = client_arena._replica_bombs[1]
	for i in 60:
		_tick(Vector2.RIGHT, false)
	assert_true(mine._sim.x < bomb.position.x - 30.0, "stopped against it")
	assert_false(bomb.is_led())
	assert_false(bomb.is_moving)


func test_a_hole_is_the_hosts_to_say() -> void:
	client_arena.set_hole(Vector2i(2, 1), true)
	for i in 30:
		_tick(Vector2.RIGHT, false)
	assert_true(mine._sim.x > Grid.grid_to_world(Vector2i(2, 1)).x, "walked over it")
	assert_true(mine.is_alive, "the host says if they fell")
