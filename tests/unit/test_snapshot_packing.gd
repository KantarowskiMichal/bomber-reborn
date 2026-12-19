extends TestCase
## Online snapshots are packed tight (SnapshotCodec) so one fits in a single
## network packet: what a client unpacks must be what the host packed. And
## only what changed lately goes (SnapshotWriter), but all of it in a full one.

const PlayerScene := preload("res://game/player/player.tscn")
## About what one network packet holds.
const PACKET := 1300
## The host's time the tests pack at.
const NOW := 10.0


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


## A full snapshot of `players` at NOW, read back.
func _full(players: Array, bombs := {}, decoys := {}, sudden := {}) -> Dictionary:
	return SnapshotCodec.unpack(SnapshotWriter.new().pack(77, NOW, players, bombs, decoys, sudden, true))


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
	var bombs := { 7: [Vector2(32.5, 64.0), 12.0, true], 65535: [Vector2(1, 2), 0.0, false] }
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
	var size := SnapshotWriter.new().pack(123456789, NOW, players, bombs, {}, sudden, true).size()
	assert_true(size < PACKET, "%d bytes" % size)


func test_a_whole_snapshot_comes_out_as_it_went_in() -> void:
	var player := _busy_player()
	player.player_id = 3
	var bombs := { 7: [Vector2(32.5, 64.0), 12.0, true] }
	var decoys := { 2: [Vector2(10, 20), Vector2i.LEFT] }
	var sudden := { "snail": Vector2(5, 6), "lasers": [Vector2(1, 2), Vector2(3, 4)], "tag": [3, 4.5, 1.25] }
	var data := SnapshotWriter.new().pack(0x1_2345_6789, NOW, [player], bombs, decoys, sudden, true)
	var snapshot := SnapshotCodec.unpack(data)
	assert_eq(snapshot["round"], 0x2345_6789, "the seed's low 32 bits")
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
	var data := SnapshotWriter.new().pack(9, NOW, [_busy_player()], { 1: [Vector2.ZERO, 0.0, false] }, {}, {}, true)
	for cut in [1, 3, 9]:
		assert_eq(SnapshotCodec.unpack(data.slice(0, data.size() - cut)), {}, "%d bytes short" % cut)
	assert_eq(SnapshotCodec.unpack(PackedByteArray([1, 2])), {})


# =============================================================================
# ONLY WHAT CHANGED
# =============================================================================

func test_what_hasnt_changed_goes_a_few_times_then_not_again() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	var bombs := { 1: [Vector2(32, 32), 0.0, false] }
	var first := SnapshotCodec.unpack(writer.pack(1, NOW, [player], bombs, {}, {}))
	assert_eq(first["players"].size(), 1, "new: it goes")
	assert_eq(first["bombs"].size(), 1)
	var soon := SnapshotCodec.unpack(writer.pack(1, NOW + SnapshotWriter.FRESH_TIME / 2, [player], bombs, {}, {}))
	assert_eq(soon["players"].size(), 1, "again, in case one is lost")
	var later := SnapshotCodec.unpack(writer.pack(1, NOW + 1.0, [player], bombs, {}, {}))
	assert_eq(later["players"].size(), 0, "then not again")
	assert_eq(later["bombs"].size(), 0)
	var full := SnapshotCodec.unpack(writer.pack(1, NOW + 1.0, [player], bombs, {}, {}, true))
	assert_eq(full["players"].size(), 1, "but in a full one")
	assert_eq(full["bombs"].size(), 1)


func test_nothing_changing_makes_the_same_snapshot() -> void:
	var writer := SnapshotWriter.new()
	var players := [_calm_player()]
	writer.pack(1, NOW, players, {}, {}, {})
	var a := writer.pack(1, NOW + 1.0, players, {}, {}, {})
	var b := writer.pack(1, NOW + 2.0, players, {}, {}, {})
	assert_eq(a, b, "so it isn't sent again and again (see SendPacer)")


func test_walking_sends_only_the_fast_half() -> void:
	var writer := SnapshotWriter.new()
	var player := _calm_player()
	writer.pack(1, NOW, [player], {}, {}, {})
	player.position.x += 3.2
	var record: Array = SnapshotCodec.unpack(writer.pack(1, NOW + 1.0, [player], {}, {}, {}))["players"][0]
	assert_false(record[1].is_empty(), "where they are")
	assert_true(record[2].is_empty(), "not what they have")


func test_timers_counting_down_dont_count_as_changes() -> void:
	var writer := SnapshotWriter.new()
	var player := _busy_player()
	player.invulnerable_time = 5.0
	player._bomb_reloads.assign([2.0, 3.0])
	var now := NOW
	var step := 1.0 / 60.0
	var sent := 0
	for i in 60:  # a second, the host's player's timers ticking down as the clock goes
		sent = SnapshotCodec.unpack(writer.pack(1, now, [player], {}, {}, {}))["players"].size()
		now += step
		player._count_down_replica(step)
	assert_eq(sent, 0, "just counting down isn't a change")
	player._bomb_reloads.pop_front()  # (as the host does once one's over)
	var record: Array = SnapshotCodec.unpack(writer.pack(1, now, [player], {}, {}, {}))["players"][0]
	assert_false(record[2].is_empty(), "one ending is")
	assert_true(record[1].is_empty())


func test_something_gone_and_back_goes_again() -> void:
	var writer := SnapshotWriter.new()
	var bombs := { 5: [Vector2(32, 32), 0.0, false] }
	writer.pack(1, NOW, [], bombs, {}, {})
	writer.pack(1, NOW + 1.0, [], {}, {}, {})
	var back := SnapshotCodec.unpack(writer.pack(1, NOW + 2.0, [], bombs, {}, {}))
	assert_eq(back["bombs"].size(), 1, "new again")
