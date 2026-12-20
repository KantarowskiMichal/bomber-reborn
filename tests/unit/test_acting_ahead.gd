extends TestCase
## Online, on a client: what our own player does is shown at once, not when
## the host's answer comes back - a bomb placed, kicked or thrown, a pickup
## taken (see Player._act_ahead, Arena.predict_bomb, Bomb.lead_slide) - and
## put back as the host has it if it saw otherwise.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const TICK := 1.0 / 60.0

var arena: Arena
var player: Player
var _command := 0


func before_each() -> void:
	super.before_each()
	_command = 0
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#########", "#1......#", "#.......#", "#########"]))
	arena.authority = false  # an online client
	player = PlayerScene.instantiate()
	player.arena = arena
	player.peer = Net.local_peer_id()  # ours
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	player.controls_enabled = true
	player.predicted = true


## Our next command: `held`, the bomb button pressed or not.
func _command_ahead(held := Vector2.ZERO, bomb := false) -> void:
	_command += 1
	player.predict(_command, held, bomb)


func _walk_to_x(x: float) -> void:
	for i in 200:
		if player._sim.x >= x:
			return
		_command_ahead(Vector2.RIGHT)


## Walks right into `bomb` (till it's kicked, or they're stopped by it).
func _walk_up_to(bomb: Bomb) -> void:
	for i in 200:
		if bomb.is_led() or player._sim.x >= bomb.position.x - Grid.TILE_SIZE * 0.5:
			return
		_command_ahead(Vector2.RIGHT)


## The host put a bomb down on `cell` (its id `id`): the client's copy.
func _host_bomb(cell: Vector2i, id := 1, owner := 0) -> Bomb:
	arena.apply_event("bomb", { "id": id, "cell": cell, "range": 2, "color": Color.BLACK, "fuse": 30.0,
		"owner": owner })
	return arena._replica_bombs[id]


## Frames go by (`seconds`): what's shown moves on.
func _frames(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		for bomb: Variant in arena._replica_bombs.values():
			if is_instance_valid(bomb):
				(bomb as Bomb)._process(TICK)
		arena._process(TICK)


# --- Bombs placed ---------------------------------------------------------------

func test_a_bomb_is_shown_on_the_press() -> void:
	_command_ahead(Vector2.ZERO, true)
	assert_eq(arena._replica_bombs.size(), 1)
	var bomb: Bomb = arena._replica_bombs.values()[0]
	assert_eq(bomb.grid_pos, Vector2i(1, 1), "where they stand")
	assert_eq(bomb.owner_id, player.get_player_id())
	assert_eq(bomb.net_id, 0, "the host's not said yet")


func test_the_hosts_bomb_is_the_one_shown() -> void:
	_command_ahead(Vector2.ZERO, true)
	var shown: Bomb = arena._replica_bombs.values()[0]
	var heard := []
	arena.sound_heard.connect(func(sound: StringName) -> void: heard.append(sound))
	var hosts := _host_bomb(Vector2i(1, 1), 7, player.get_player_id())
	assert_true(hosts == shown, "the same one")
	assert_eq(arena._replica_bombs.keys(), [7])
	assert_eq(shown.net_id, 7)
	assert_eq(heard, [], "heard once, when it was placed")


func test_one_the_host_didnt_place_goes() -> void:
	_command_ahead(Vector2.ZERO, true)
	var shown: Bomb = arena._replica_bombs.values()[0]
	_frames(Arena.AHEAD_TIME + 0.1)
	assert_true(arena._replica_bombs.is_empty())
	assert_true(shown.is_queued_for_deletion())


func test_no_more_than_they_have_out_at_once() -> void:
	player.max_bombs = 1
	_command_ahead(Vector2.ZERO, true)
	_walk_to_x(Grid.grid_to_world(Vector2i(3, 1)).x)
	_command_ahead(Vector2.ZERO, true)
	assert_eq(arena._replica_bombs.size(), 1, "one out: the host hasn't counted it yet, we have")
	player.note_host_used(1)  # (and the host's numbers count it now)
	player._bomb_reloads = [GameSettings.bomb_fuse_time] as Array[float]
	_command_ahead(Vector2.ZERO, true)
	assert_eq(arena._replica_bombs.size(), 1)


func test_not_on_a_bomb() -> void:
	_host_bomb(Vector2i(1, 1))
	_command_ahead(Vector2.ZERO, true)
	assert_eq(arena._replica_bombs.size(), 1, "just the host's")


# --- Kicks ------------------------------------------------------------------------

func test_a_kick_slides_the_bomb_at_once() -> void:
	player.has_kick = true
	var bomb := _host_bomb(Vector2i(4, 1))
	_walk_up_to(bomb)
	assert_true(bomb.is_led(), "kicked here, now")
	assert_true(bomb.is_moving)
	var from := bomb.position.x
	_frames(0.2)
	assert_true(bomb.position.x > from, "sliding")


func test_a_kick_the_host_makes_too_ends_where_the_hosts_does() -> void:
	player.has_kick = true
	var bomb := _host_bomb(Vector2i(4, 1))
	_walk_up_to(bomb)
	assert_true(bomb.is_led())
	# The host kicks it too: it slides to the wall.
	for x in range(4, 8):
		_frames(0.05)
		arena.apply_bomb_snapshot({ 1: [Grid.grid_to_world(Vector2i(x, 1)), 0.0, false, x < 7] })
	_frames(1.0)
	assert_false(bomb.is_led(), "the host's: shown as it has it")
	assert_eq(bomb.position, Grid.grid_to_world(Vector2i(7, 1)))
	assert_false(bomb.is_moving)


func test_a_kick_the_host_didnt_make_goes_back() -> void:
	player.has_kick = true
	var bomb := _host_bomb(Vector2i(4, 1))
	_walk_up_to(bomb)
	assert_true(bomb.is_led())
	_frames(Bomb.LEAD_CONFIRM_TIME + Bomb.SETTLE_TIME + 0.1)
	assert_false(bomb.is_led())
	assert_eq(bomb.position, Grid.grid_to_world(Vector2i(4, 1)), "where the host has it")
	assert_false(bomb.is_moving)


func test_a_kick_stops_short_of_what_the_host_might_do_otherwise() -> void:
	arena.build(level_from_rows(["#########", "#1....o.#", "#.......#", "#########"]))
	player.spawn_at(Vector2i(1, 1))
	player.predicted = false
	player.predicted = true
	player.has_kick = true
	var bomb := _host_bomb(Vector2i(3, 1))
	_walk_up_to(bomb)
	assert_true(bomb.is_led())
	assert_eq(bomb._lead_points[-1], Grid.grid_to_world(Vector2i(5, 1)), "up to the hole, not into it")


# --- Throws -----------------------------------------------------------------------

func test_a_throw_takes_off_at_once() -> void:
	player.has_throw = true
	var bomb := _host_bomb(Vector2i(1, 1))
	player.facing_direction = Vector2i.RIGHT
	_command_ahead(Vector2.ZERO, true)
	assert_true(bomb.is_led())
	assert_true(bomb.is_flying)
	_frames(GameSettings.bomb_throw_distance * GameSettings.bomb_fly_delay * 0.5)
	assert_true(bomb.get_height() > 0.0, "up in the air")
	assert_true(bomb.position.x > Grid.grid_to_world(Vector2i(1, 1)).x)


func test_a_throw_that_might_go_otherwise_is_left_to_the_host() -> void:
	player.has_throw = true
	var bomb := _host_bomb(Vector2i(1, 1))
	_host_bomb(Vector2i(2, 1), 2)  # (it'd hop over this one)
	player.facing_direction = Vector2i.RIGHT
	_command_ahead(Vector2.ZERO, true)
	assert_false(bomb.is_led())
	assert_false(bomb.is_flying)


# --- Pickups ------------------------------------------------------------------------

func test_a_pickup_is_taken_at_once() -> void:
	arena.apply_event("powerup", { "cell": Vector2i(2, 1), "type": Powerup.Type.SPEED })
	var pickup := arena.powerup_at(Vector2i(2, 1))
	var speed := player.get_speed()
	_walk_to_x(Grid.grid_to_world(Vector2i(2, 1)).x - Grid.TILE_SIZE * 0.5)
	assert_false(pickup.visible, "gone from here")
	_command_ahead(Vector2.RIGHT)
	assert_true(player.get_speed() > speed, "and faster at once")


func test_once_the_host_has_it_its_numbers_count() -> void:
	arena.apply_event("powerup", { "cell": Vector2i(2, 1), "type": Powerup.Type.SPEED })
	var speed := player.get_speed()
	_walk_to_x(Grid.grid_to_world(Vector2i(2, 1)).x)
	var faster := player.get_speed()
	assert_true(faster > speed)
	player.speed_bonus += GameSettings.speed_powerup_bonus  # (the host's numbers say so)
	assert_almost_eq(player.get_speed(), faster, 0.001, "not counted twice")


func test_a_pickup_the_host_didnt_give_comes_back() -> void:
	arena.apply_event("powerup", { "cell": Vector2i(2, 1), "type": Powerup.Type.SPEED })
	var pickup := arena.powerup_at(Vector2i(2, 1))
	var speed := player.get_speed()
	_walk_to_x(Grid.grid_to_world(Vector2i(2, 1)).x)
	player.note_host_used(_command + Player.AHEAD_PICKUP_COMMANDS)
	assert_almost_eq(player.get_speed(), speed, 0.001, "the host's numbers")
	_frames(Arena.AHEAD_TIME + 0.1)
	assert_true(pickup.visible, "back")


# --- Sounds -------------------------------------------------------------------------

func test_a_sound_played_ahead_isnt_played_again_when_the_host_sends_it() -> void:
	var heard := []
	arena.sound_heard.connect(func(sound: StringName) -> void: heard.append(sound))
	arena.play_ahead(&"bomb_kick")
	arena.play_from_host(&"bomb_kick")
	arena.play_from_host(&"bomb_kick")  # (another's)
	assert_eq(heard, [&"bomb_kick", &"bomb_kick"])


# --- Warp fields and teleporters ---------------------------------------------------------

## Our player in a new arena (`rows`: "1" where they start).
func _arena_of(rows: Array[String]) -> void:
	arena.build(level_from_rows(rows))
	player.spawn_at(Vector2i(1, 1))
	player.predicted = false
	player.predicted = true


func test_through_a_warp_field_at_once() -> void:
	_arena_of(["#########", "#1.www..#", "#.......#", "#########"] as Array[String])
	var heard := []
	arena.sound_heard.connect(func(sound: StringName) -> void: heard.append(sound))
	_walk_to_x(Grid.grid_to_world(Vector2i(3, 1)).x - Grid.TILE_SIZE * 0.5)
	assert_true(player.grid_pos.x >= 6, "out the far side: %s" % player.grid_pos)
	assert_eq(heard, [&"teleport"])
	arena.apply_event("teleport", { "from": Vector2.ZERO, "to": Vector2.ZERO, "player": player.get_player_id(),
		"bomb": 0 })
	assert_eq(heard, [&"teleport"], "the host's showing of it isn't shown again")


func test_off_a_pad_with_one_way_out_at_once() -> void:
	_arena_of(["#########", "#1.A..A.#", "#.......#", "#########"] as Array[String])
	_walk_to_x(Grid.grid_to_world(Vector2i(3, 1)).x)
	assert_true(player.grid_pos.x >= 6, "came out on the other pad: %s" % player.grid_pos)


func test_a_pick_of_pads_is_the_hosts() -> void:
	_arena_of(["#########", "#1.A..A.#", "#.....A.#", "#########"] as Array[String])
	_walk_to_x(Grid.grid_to_world(Vector2i(3, 1)).x)
	assert_eq(player.grid_pos, Vector2i(3, 1), "on the pad, till the host says where")


func test_going_over_our_commands_again_shows_it_once() -> void:
	_arena_of(["#########", "#1.www..#", "#.......#", "#########"] as Array[String])
	var heard := []
	arena.sound_heard.connect(func(sound: StringName) -> void: heard.append(sound))
	_walk_to_x(Grid.grid_to_world(Vector2i(3, 1)).x - Grid.TILE_SIZE * 0.5)
	var shown := player._sim
	player.target_position = Grid.grid_to_world(Vector2i(1, 1))  # (the host's a little behind: not there yet)
	player._host_cell = Vector2i(1, 1)
	player.reconcile(0, Vector2.INF)  # (none of these used yet)
	assert_almost_eq(player._sim.distance_to(shown), 0.0, 4.0, "through it again: %s vs %s" % [player._sim, shown])
	assert_eq(heard, [&"teleport"], "once")


# --- The crosshair -------------------------------------------------------------------------

func test_the_crosshair_moves_at_once() -> void:
	var start := Grid.grid_to_world(Vector2i(4, 1))
	player.take_host_aim(start, Vector2.INF)
	for i in 6:
		_command_ahead(Vector2.RIGHT)
	var step := player.items.aim_speed() * Grid.TILE_SIZE * TICK
	assert_almost_eq(player.items.aim.x, start.x + 6 * step, 0.01)
	assert_eq(player._sim, Grid.grid_to_world(Vector2i(1, 1)), "they stand still")


func test_the_crosshair_goes_on_from_where_the_host_has_it() -> void:
	var start := Grid.grid_to_world(Vector2i(4, 1))
	player.take_host_aim(start, Vector2.INF)
	for i in 6:
		_command_ahead(Vector2.RIGHT)
	var step := player.items.aim_speed() * Grid.TILE_SIZE * TICK
	# The host's used 2 of them - and has it a little lower (it's moved it
	# itself, say): ours is that, moved on by the 4 since.
	player.take_host_aim(start + Vector2(2 * step, 10.0), Vector2.INF)
	player.replay_aim(2)
	assert_almost_eq(player.items.aim.x, start.x + 6 * step, 0.01)
	assert_almost_eq(player.items.aim.y, start.y + 10.0, 0.01)


func test_when_the_host_stops_the_aiming_so_do_we() -> void:
	player.take_host_aim(Grid.grid_to_world(Vector2i(4, 1)), Vector2.INF)
	_command_ahead(Vector2.RIGHT)
	player.take_host_aim(Vector2.INF, Vector2.INF)
	assert_false(player.items.is_aiming())
