extends TestCase
## Online snapshots are packed tight (SnapshotCodec) so one fits in a single
## network packet: what a client unpacks must be what the host packed. And
## each machine gets only what it may not have (SnapshotWriter): what changed
## since the newest snapshot it said it got.

const PlayerScene := preload("res://game/player/player.tscn")
## About what one network packet holds.
const PACKET := 1300
## The host's time the tests pack at.
const NOW := 10.0
## The machine snapshots are for.
const PEER := 5


func _player() -> Player:
	var player: Player = add_temp(PlayerScene.instantiate())
	return player


## A player with something in every part of their state.
func _busy_player() -> Player:
	var player := _player()
	player.player_id = 2
	player.position = Vector2(123.5, 456.25)
	player.grid_pos = Vector2i(3, 7)
	player.facing_direction = Vector2i.LEFT
	player.max_bombs = 5
	player.bomb_range = 9
	player.lives = 3
	player.has_kick = true
	player.has_radar = true
	player.has_superbomb = true
	player.poison = 0.6
	player.speed_boost_time = 4.0
	player.invulnerable_time = 0.75
	player.daze_build = 0.5
	player.daze_time = 2.0
	player._bomb_reloads.assign([0.25, 1.5])
	player.curses = { Player.CurseType.INVERT: 6.5 }
	player.blessings = { Player.BlessingType.CHOMP: 3.25, Player.BlessingType.NONE + 2: INF }
	player.emote_serial = 4
	player.emote_index = 2
	player.items.held = Player.ItemType.LASER
	player.items.uses_left = 2
	player.items.waiting = [[Player.ItemType.MEGA_BOMB, 1]]
	player.items.aim = Vector2(200.125, 300.0)
	return player


## A busy player with no timer running - nothing about them changes as time
## goes by.
func _calm_player() -> Player:
	var player := _busy_player()
	player.invulnerable_time = 0.0
	player._bomb_reloads.clear()
	player.curses.clear()
	player.blessings = { Player.BlessingType.CHOMP: INF }
	return player


## A machine's first snapshot (it has everything) of `players` at NOW, read
## back.
func _full(players: Array, bombs := {}, decoys := {}, sudden := {}) -> Dictionary:
	return SnapshotCodec.unpack(_first(77, players, bombs, decoys, sudden))


## A machine's first snapshot, as it's sent.
func _first(round_seed: int, players: Array, bombs := {}, decoys := {}, sudden := {}) -> PackedByteArray:
	return _next(SnapshotWriter.new(), players, bombs, decoys, sudden, NOW, round_seed)


## `writer`'s next snapshot for PEER (empty: nothing to send).
func _next(writer: SnapshotWriter, players: Array, bombs := {}, decoys := {}, sudden := {}, now := NOW,
		round_seed := 1, peer := PEER) -> PackedByteArray:
	writer.take_stock(round_seed, now, players, bombs, decoys, sudden)
	return writer.snapshot_for(peer)


## `writer`'s next snapshot for PEER, read back - and PEER says it got it.
func _got(writer: SnapshotWriter, players: Array, bombs := {}, now := NOW) -> Dictionary:
	var snapshot := SnapshotCodec.unpack(_next(writer, players, bombs, {}, {}, now))
	if not snapshot.is_empty():
		writer.confirm(PEER, snapshot["number"])
	return snapshot


## The client's copy of `host_side`, after a full snapshot.
func _sent(host_side: Player, client_side: Player) -> void:
	SnapshotCodec.apply_record(client_side, _full([host_side])["players"][0], NOW)


func test_a_player_comes_out_as_they_went_in() -> void:
	var host_side := _busy_player()
	var client_side := _player()
	_sent(host_side, client_side)
	assert_eq(client_side.target_position, host_side.position)
	assert_eq(client_side.grid_pos, host_side.grid_pos)
	assert_eq(client_side.facing_direction, host_side.facing_direction)
	assert_eq(client_side.max_bombs, 5)
	assert_eq(client_side.bomb_range, 9)
	assert_eq(client_side.lives, 3)
	assert_true(client_side.has_kick)
	assert_false(client_side.has_throw)
	assert_true(client_side.has_radar)
	assert_true(client_side.has_superbomb)
	assert_false(client_side.has_pierce)
	assert_almost_eq(client_side.poison, 0.6, 0.002)
	assert_almost_eq(client_side.speed_boost_time, 4.0, 0.0001)
	assert_almost_eq(client_side.invulnerable_time, 0.75, 0.0001)
	assert_almost_eq(client_side.daze_build, 0.5, 0.0001)
	assert_almost_eq(client_side.daze_time, 2.0, 0.0001)
	assert_eq(client_side._bomb_reloads.size(), 2)
	assert_almost_eq(client_side._bomb_reloads[1], 1.5, 0.0001)
	assert_eq(client_side.curses.keys(), [Player.CurseType.INVERT])
	assert_almost_eq(client_side.curses[Player.CurseType.INVERT], 6.5, 0.0001)
	assert_eq(client_side.blessings.keys(), host_side.blessings.keys(), "in order: the last one shows")
	assert_eq(client_side.blessings[Player.BlessingType.NONE + 2], INF, "a blessing for good")
	assert_eq(client_side.emote_serial, 4)
	assert_eq(client_side.emote_index, 2)
	assert_eq(client_side.items.held, Player.ItemType.LASER)
	assert_eq(client_side.items.uses_left, 2)
	assert_eq(client_side.items.waiting.size(), 1)
	assert_eq(client_side.items.waiting[0][0], Player.ItemType.MEGA_BOMB)
	assert_eq(client_side.items.aim, Vector2(200.125, 300.0))
	assert_eq(client_side.items.laser_pos, Vector2.INF, "no laser")


func test_timers_count_from_when_the_snapshot_was_made() -> void:
	var host_side := _busy_player()
	var client_side := _player()
	var record: Array = _full([host_side])["players"][0]
	SnapshotCodec.apply_record(client_side, record, NOW + 0.5)  # (read at a later time of the host's)
	assert_almost_eq(client_side.invulnerable_time, 0.25, 0.0001)
	assert_almost_eq(client_side._bomb_reloads[0], 0.0, 0.0001, "over: none left, not less")
	assert_almost_eq(client_side.curses[Player.CurseType.INVERT], 6.0, 0.0001)


func test_a_client_counts_timers_down_itself_meanwhile() -> void:
	var player := _busy_player()
	player._count_down_replica(0.5)
	assert_almost_eq(player.invulnerable_time, 0.25, 0.0001)
	assert_eq(player._bomb_reloads, [0.0, 1.0] as Array[float], "down to none, still waiting for the host")
	assert_almost_eq(player.curses[Player.CurseType.INVERT], 6.0, 0.0001)
	assert_eq(player.blessings[Player.BlessingType.NONE + 2], INF)


func test_every_way_to_face_comes_through() -> void:
	for x in range(-1, 2):
		for y in range(-1, 2):
			var host_side := _busy_player()
			host_side.facing_direction = Vector2i(x, y)
			var client_side := _player()
			_sent(host_side, client_side)
			assert_eq(client_side.facing_direction, Vector2i(x, y))


func test_points_go_to_an_eighth_of_a_pixel_and_a_tile_middle_stays_exact() -> void:
	assert_eq(ByteWriter.round_point(Vector2(100.06, 7.99)), Vector2(100.0, 8.0))
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(98, 98), Vector2i(-1, 3)]:
		assert_eq(ByteWriter.round_point(Grid.grid_to_world(cell)), Grid.grid_to_world(cell))
	var far_corner := Grid.grid_to_world_corner(Vector2i(99, 99))  # (the level editor's MAX_SIZE)
	assert_eq(ByteWriter.round_point(far_corner), far_corner, "the biggest level fits")


func test_their_tile_goes_only_when_it_isnt_the_one_they_are_on() -> void:
	var player := _busy_player()
	player.items.aim = Vector2.INF
	player.poison = 0.0
	player.speed_boost_time = 0.0
	player.daze_build = 0.0
	player.daze_time = 0.0
	player.grid_pos = Grid.world_to_grid(player.position)
	assert_eq(SnapshotCodec.pack_fast(player).size(), 5, "where, and which way")
	player.grid_pos += Vector2i.RIGHT  # (moving onto the next)
	assert_eq(SnapshotCodec.pack_fast(player).size(), 9)
	var client_side := _player()
	_sent(player, client_side)
	assert_eq(client_side.grid_pos, player.grid_pos)


func test_a_player_out_of_the_round_only_gets_their_lives() -> void:
	var host_side := _busy_player()
	var client_side := _player()
	client_side.is_alive = false
	client_side.is_respawning = true
	_sent(host_side, client_side)
	assert_eq(client_side.lives, 3)
	assert_eq(client_side.max_bombs, 1, "nothing else")
	assert_eq(client_side.target_position, Vector2.ZERO)


func test_bombs_come_out_as_they_went_in() -> void:
	var bombs := { 7: [Vector2(32.5, 64.0), 12.0, true, false], 65535: [Vector2(1, 2), 0.0, false, true] }
	assert_eq(_full([], bombs)["bombs"], bombs)


func test_eight_busy_players_and_forty_bombs_fit_in_one_packet() -> void:
	var players: Array[Player] = []
	for id in range(1, 9):
		players.append(_busy_player())
		players[-1].player_id = id
	var bombs := {}
	for id in range(1, 41):
		bombs[id] = [Vector2(id * 10, id * 20), 0.0, false]
	var sudden := { "snail": Vector2.INF, "lasers": [], "tag": [] }
	var size := _first(123456789, players, bombs, {}, sudden).size()
	assert_true(size < PACKET, "%d bytes" % size)


func test_a_whole_snapshot_comes_out_as_it_went_in() -> void:
	var player := _busy_player()
	player.player_id = 3
	var bombs := { 7: [Vector2(32.5, 64.0), 12.0, true, false] }
	var decoys := { 2: [Vector2(10, 20), Vector2i.LEFT] }
	var sudden := { "snail": Vector2(5, 6), "lasers": [Vector2(1, 2), Vector2(3, 4)], "tag": [3, 4.5, 1.25] }
	var snapshot := SnapshotCodec.unpack(_first(0x1_2345_6789, [player], bombs, decoys, sudden))
	assert_eq(snapshot["round"], 0x2345_6789, "the seed's low 32 bits")
	assert_eq(snapshot["number"], 1, "the machine's first")
	assert_eq(snapshot["players"].size(), 1)
	assert_eq(snapshot["players"][0][0], 3, "whose")
	assert_eq(snapshot["bombs"], bombs)
	assert_eq(snapshot["decoys"], decoys)
	assert_eq(snapshot["sudden_death"], sudden)


func test_no_sudden_death_stays_none() -> void:
	assert_eq(_full([])["sudden_death"], {})
	var quiet := { "snail": Vector2.INF, "lasers": [], "tag": [] }
	assert_eq(_full([], {}, {}, quiet)["sudden_death"], quiet, "on, with nothing moving yet")


func test_a_snapshot_cut_short_is_ignored() -> void:
	var data := _first(9, [_busy_player()], { 1: [Vector2.ZERO, 0.0, false] })
	for cut in [1, 3, 9]:
		assert_eq(SnapshotCodec.unpack(data.slice(0, data.size() - cut)), {}, "%d bytes short" % cut)
	assert_eq(SnapshotCodec.unpack(PackedByteArray([1, 2])), {})


# =============================================================================
# ONLY WHAT THEY MAY NOT HAVE
# =============================================================================

func test_what_a_machine_said_it_got_doesnt_go_again() -> void:
	var writer := SnapshotWriter.new()
	var players := [_calm_player()]
	var bombs := { 1: [Vector2(32, 32), 0.0, false] }
	var first := SnapshotCodec.unpack(_next(writer, players, bombs))
	assert_eq(first["players"].size(), 1, "new: it goes")
	assert_eq(first["bombs"].size(), 1)
	var again := SnapshotCodec.unpack(_next(writer, players, bombs))
	assert_eq(again["players"].size(), 1, "again, till they say they got one (one may be lost)")
	assert_eq(again["number"], first["number"] + 1)
	writer.confirm(PEER, first["number"])
	assert_true(_next(writer, players, bombs).is_empty(), "they have it all: nothing to send")


func test_a_change_goes_till_one_with_it_is_confirmed() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	var before: int = _got(writer, [player])["number"]
	player.position.x += 3.0
	var moved := SnapshotCodec.unpack(_next(writer, [player]))
	assert_eq(moved["players"].size(), 1, "the change")
	writer.confirm(PEER, before)
	assert_eq(SnapshotCodec.unpack(_next(writer, [player]))["players"].size(), 1, "one from before it doesn't count")
	writer.confirm(PEER, moved["number"])
	assert_true(_next(writer, [player]).is_empty(), "now they have it")


func test_a_change_and_back_goes_again() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	_got(writer, [player])
	player.position.x += 3.0
	var away: int = SnapshotCodec.unpack(_next(writer, [player]))["number"]
	player.position.x -= 3.0
	_next(writer, [player])  # (back where they were: lost, say)
	writer.confirm(PEER, away)
	var record: Array = SnapshotCodec.unpack(_next(writer, [player]))["players"][0]
	assert_almost_eq(record[1]["at"].x, player.position.x, 0.2, "they had them away, so back goes")


func test_each_machine_gets_what_it_may_not_have() -> void:
	var writer := SnapshotWriter.new()
	var players := [_calm_player()]
	_got(writer, players)
	writer.take_stock(1, NOW, players, {}, {}, {})
	assert_true(writer.snapshot_for(PEER).is_empty())
	assert_eq(SnapshotCodec.unpack(writer.snapshot_for(PEER + 1))["players"].size(), 1, "new: everything")


func test_a_machine_forgotten_gets_everything_again() -> void:
	var writer := SnapshotWriter.new()
	var players := [_calm_player()]
	_got(writer, players)
	writer.keep_only([] as Array[int])  # (gone; back after a dropped connection, it's new)
	assert_eq(SnapshotCodec.unpack(_next(writer, players))["players"].size(), 1)


func test_numbers_go_round_past_0xffff_skipping_0() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	_got(writer, [player])
	writer._machines[PEER].next = 0xFFFF
	writer._machines[PEER].confirmed = 0xFFFE
	writer._machines[PEER].sent = 0xFFFE
	player.position.x += 3.0
	var last := SnapshotCodec.unpack(_next(writer, [player]))
	var then := SnapshotCodec.unpack(_next(writer, [player]))
	assert_eq([last["number"], then["number"]], [0xFFFF, 1])
	writer.confirm(PEER, 1)
	assert_true(_next(writer, [player]).is_empty(), "1 came after 0xFFFF")


func test_a_number_that_wasnt_sent_is_ignored() -> void:
	var writer := SnapshotWriter.new()
	var players := [_calm_player()]
	var first: int = SnapshotCodec.unpack(_next(writer, players))["number"]
	writer.confirm(PEER, first + 50)
	writer.confirm(PEER, 0)
	writer.confirm(PEER + 1, first)
	assert_false(_next(writer, players).is_empty(), "not got yet")


func test_walking_sends_only_the_fast_half() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	_got(writer, [player])
	player.position.x += 3.2
	var record: Array = _got(writer, [player], {}, NOW + 1.0)["players"][0]
	assert_false(record[1].is_empty(), "where they are")
	assert_true(record[2].is_empty(), "not what they have")


func test_timers_counting_down_dont_count_as_changes() -> void:
	var writer := SnapshotWriter.new()
	var player := _busy_player()
	player.invulnerable_time = 5.0
	player._bomb_reloads.assign([2.0, 3.0])
	_got(writer, [player])
	var now := NOW
	var step := 1.0 / 60.0
	var sent := 0
	for i in 60:  # a second, the host's player's timers ticking down as the clock goes
		now += step
		player._count_down_replica(step)
		sent += 0 if _next(writer, [player], {}, {}, {}, now).is_empty() else 1
	assert_eq(sent, 0, "just counting down isn't a change")
	player._bomb_reloads.pop_front()  # (as the host does once one's over)
	var record: Array = _got(writer, [player], {}, now)["players"][0]
	assert_false(record[2].is_empty(), "one ending is")
	assert_true(record[1].is_empty())


func test_something_gone_and_back_goes_again() -> void:
	var writer := SnapshotWriter.new()
	var bombs := { 5: [Vector2(32, 32), 0.0, false] }
	_got(writer, [], bombs)
	_got(writer, [], {})
	var back := _got(writer, [], bombs)
	assert_eq(back["bombs"].size(), 1, "new again")


# =============================================================================
# COMMANDS USED
# =============================================================================

func test_the_commands_used_come_out_as_they_went_in() -> void:
	var inputs := { 2: [65535, Vector2.INF, false], 5: [7, Vector2(120.5, -64.0), true] }
	var writer := SnapshotWriter.new()
	writer.take_stock(1, NOW, [], {}, {}, {})
	var snapshot := SnapshotCodec.unpack(writer.snapshot_for(PEER, inputs))
	assert_eq(snapshot["inputs"], inputs, "a velocity only on ice, and whether the host guesses")


func test_the_commands_used_go_with_any_snapshot_but_alone_only_now_and_then() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	_got(writer, [player])
	writer.take_stock(1, NOW, [player], {}, {}, {})
	assert_false(writer.snapshot_for(PEER, { 2: [10, Vector2.INF] }).is_empty(), "the first word of them goes")
	writer.take_stock(1, NOW + 0.05, [player], {}, {}, {})
	assert_true(writer.snapshot_for(PEER, { 2: [13, Vector2.INF] }).is_empty(), "on their own: not so soon")
	player.position.x += 2.0
	writer.take_stock(1, NOW + 0.1, [player], {}, {}, {})
	var moved := SnapshotCodec.unpack(writer.snapshot_for(PEER, { 2: [16, Vector2.INF] }))
	assert_eq(moved["inputs"][2][0], 16, "with where they are: which command left them there")
	writer.confirm(PEER, moved["number"])
	writer.take_stock(1, NOW + 0.4, [player], {}, {}, {})
	assert_false(writer.snapshot_for(PEER, { 2: [30, Vector2.INF] }).is_empty(), "a while on: they go")
	writer.take_stock(1, NOW + 0.8, [player], {}, {}, {})
	assert_true(writer.snapshot_for(PEER, { 2: [30, Vector2.INF] }).is_empty(), "the same again: no")
