extends TestCase
## Online snapshots are packed tight (SnapshotCodec) so one fits in a single
## network packet: what a client unpacks must be what the host packed.

const PlayerScene := preload("res://game/player/player.tscn")
## About what one network packet holds.
const PACKET := 1300


func _player() -> Player:
	var player: Player = add_temp(PlayerScene.instantiate())
	return player


## A player with something in every part of their state.
func _busy_player() -> Player:
	var player := _player()
	player.position = Vector2(123.5, 456.25)
	player.grid_pos = Vector2i(3, 7)
	player.facing_direction = Vector2i.LEFT
	player.max_bombs = 5
	player.bomb_range = 9
	player.lives = 3
	player.has_kick = true
	player.has_radar = true
	player.has_superbomb = true
	player.poison = 1.5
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
	return player


## The client's copy of `host_side`, after a snapshot.
func _sent(host_side: Player, client_side: Player) -> void:
	host_side.player_id = 2
	SnapshotCodec.apply_players(SnapshotCodec.pack_players([host_side]), func(id: int) -> Player:
		return client_side if id == 2 else null)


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
	assert_almost_eq(client_side.poison, 1.5, 0.0001)
	assert_almost_eq(client_side.speed_boost_time, 4.0, 0.0001)
	assert_almost_eq(client_side.invulnerable_time, 0.75, 0.0001)
	assert_almost_eq(client_side.daze_build, 0.5, 0.0001)
	assert_almost_eq(client_side.daze_time, 2.0, 0.0001)
	assert_eq(client_side._bomb_reloads.size(), 2)
	assert_almost_eq(client_side._bomb_reloads[1], 1.5, 0.0001)
	assert_eq(client_side.curses, { Player.CurseType.INVERT: 6.5 })
	assert_eq(client_side.blessings.size(), 2)
	assert_eq(client_side.blessings[Player.BlessingType.NONE + 2], INF, "a blessing for good")
	assert_eq(client_side.emote_serial, 4)
	assert_eq(client_side.emote_index, 2)
	assert_eq(client_side.items.held, Player.ItemType.LASER)
	assert_eq(client_side.items.uses_left, 2)
	assert_eq(client_side.items.waiting.size(), 1)
	assert_eq(client_side.items.waiting[0][0], Player.ItemType.MEGA_BOMB)
	assert_eq(client_side.items.aim, Vector2.INF, "not aiming")


func test_players_we_dont_have_are_skipped() -> void:
	var first := _busy_player()
	first.player_id = 1
	var second := _busy_player()
	second.player_id = 2
	second.max_bombs = 7
	var client_side := _player()
	SnapshotCodec.apply_players(SnapshotCodec.pack_players([first, second]), func(id: int) -> Player:
		return client_side if id == 2 else null)
	assert_eq(client_side.max_bombs, 7, "read past the one before")


func test_a_player_out_of_the_round_only_gets_their_lives() -> void:
	var host_side := _busy_player()
	var client_side := _player()
	client_side.is_alive = false
	client_side.is_respawning = true
	_sent(host_side, client_side)
	assert_eq(client_side.lives, 3)
	assert_eq(client_side.max_bombs, 1, "nothing else")


func test_bombs_come_out_as_they_went_in() -> void:
	var bombs := { 7: [Vector2(32.5, 64.0), 12.0, true], 300000: [Vector2(1, 2), 0.0, false] }
	assert_eq(SnapshotCodec.unpack_bombs(SnapshotCodec.pack_bombs(bombs)), bombs)


func test_eight_busy_players_and_forty_bombs_fit_in_one_packet() -> void:
	var players: Array[Player] = []
	for id in range(1, 9):
		players.append(_busy_player())
		players[-1].player_id = id
	var bombs := {}
	for id in range(1, 41):
		bombs[id] = [Vector2(id * 10, id * 20), 0.0, false]
	var sudden := { "snail": Vector2.INF, "lasers": [], "tag": [] }
	var size := SnapshotCodec.pack_snapshot(123456789, players, bombs, {}, sudden).size()
	assert_true(size < PACKET, "%d bytes" % size)


func test_a_whole_snapshot_comes_out_as_it_went_in() -> void:
	var player := _busy_player()
	player.player_id = 3
	var bombs := { 7: [Vector2(32.5, 64.0), 12.0, true] }
	var decoys := { 2: [Vector2(10, 20), Vector2i.LEFT] }
	var sudden := { "snail": Vector2(5, 6), "lasers": [Vector2(1, 2), Vector2(3, 4)], "tag": [3, 4.5, 1.25] }
	var snapshot := SnapshotCodec.unpack_snapshot(SnapshotCodec.pack_snapshot(0x1_2345_6789, [player], bombs, decoys,
		sudden))
	assert_eq(snapshot["round"], 0x2345_6789, "the seed's low 32 bits")
	assert_eq(snapshot["players"], SnapshotCodec.pack_players([player]))
	assert_eq(snapshot["bombs"], bombs)
	assert_eq(snapshot["decoys"], decoys)
	assert_eq(snapshot["sudden_death"], sudden)


func test_no_sudden_death_stays_none() -> void:
	var snapshot := SnapshotCodec.unpack_snapshot(SnapshotCodec.pack_snapshot(1, [], {}, {}, {}))
	assert_eq(snapshot["sudden_death"], {})
	var quiet := { "snail": Vector2.INF, "lasers": [], "tag": [] }
	snapshot = SnapshotCodec.unpack_snapshot(SnapshotCodec.pack_snapshot(1, [], {}, {}, quiet))
	assert_eq(snapshot["sudden_death"], quiet, "on, with nothing moving yet")


func test_a_snapshot_cut_short_is_ignored() -> void:
	var player := _busy_player()
	player.player_id = 3
	var data := SnapshotCodec.pack_snapshot(9, [player], { 1: [Vector2.ZERO, 0.0, false] }, {}, {})
	assert_eq(SnapshotCodec.unpack_snapshot(data.slice(0, data.size() - 3)), {})
	assert_eq(SnapshotCodec.unpack_snapshot(PackedByteArray([1, 2])), {})
