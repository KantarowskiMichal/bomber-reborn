extends TestCase
## The GameServer: an online party's server, which plays nobody itself and
## shows nothing - two test sessions play the owner_machine's machine and a
## friend's, over a real (local) connection.

const PORT := 25681
const TIMEOUT := 4.0
const LEVEL := "res://levels/classic.json"
const TMP_LEVEL := "user://test_tmp_sent_level.json"

var server: GameServer
var owner_machine: NetSession
var friend: NetSession
var _rounds: Dictionary = {}  # session -> its last round's data


func before_each() -> void:
	_rounds = {}
	GameSettings.round_countdown = false
	server = add_temp(GameServer.new())
	owner_machine = _session("Owner", "kb_arrows", 0)
	friend = _session("Friend", "kb_wasd", 1)


func after_each() -> void:
	get_tree().paused = false
	for session in [owner_machine, friend]:
		session.leave_now()
	server.stop(true)
	for path in [TMP_LEVEL]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if DirAccess.dir_exists_absolute(GameServer.SENT_LEVELS_DIR):
		for file in DirAccess.get_files_at(GameServer.SENT_LEVELS_DIR):
			DirAccess.remove_absolute(GameServer.SENT_LEVELS_DIR.path_join(file))
	super.after_each()


func _session(session_name: String, device: String, model: int) -> NetSession:
	var session := NetSession.new()
	session.name = session_name
	add_temp(session)
	session.set_local_slots([{ "device": device, "model": model, "name": session_name }] as Array[Dictionary])
	session.round_received.connect(func(data: Dictionary) -> void: _rounds[session] = data)
	return session


func _until(condition: Callable, seconds := TIMEOUT) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


## The server opens (owned by `owner_token`), the owner_machine joins, then the friend.
func _open(owner_token: String) -> bool:
	assert_eq(server.start(PORT, owner_token), OK)
	assert_eq(owner_machine.join("127.0.0.1:%d" % PORT), OK)
	if not await _until(func() -> bool: return owner_machine.state == NetSession.State.JOINED):
		return false
	assert_eq(friend.join("127.0.0.1:%d" % PORT), OK)
	return await _until(func() -> bool: return friend.state == NetSession.State.JOINED and owner_machine.party.size() == 2)


func _start_match(by: NetSession, request := {}) -> void:
	var data := { "levels": [LEVEL], "wins": 2, "shuffle": false, "level_rules": true, "settings": {}, "custom": {} }
	data.merge(request, true)
	by.send_request("start_match", data)


func test_the_owner_starts_the_match_and_every_machine_gets_the_round() -> void:
	assert_true(await _open(owner_machine.token))
	assert_true(await _until(func() -> bool: return owner_machine.is_owner()), "the owner knows")
	assert_false(friend.is_owner())
	_start_match(owner_machine)
	assert_true(await _until(func() -> bool: return _rounds.has(owner_machine) and _rounds.has(friend)), "both got it")
	assert_true(server.game != null and server.game.is_server, "a Game nobody watches")
	assert_eq(server.game.players.size(), 2)
	for player in server.game.players:
		assert_false(player.is_local(), "the server plays nobody itself")
	assert_true(MatchState.active)
	assert_true(server.session.locked, "no new machines mid-match")


func test_only_the_owner_starts_the_match() -> void:
	assert_true(await _open(owner_machine.token))
	_start_match(friend)
	await wait_seconds(0.3)
	assert_null(server.game)
	assert_true(_rounds.is_empty())


func test_the_owner_locks_the_party() -> void:
	assert_true(await _open(owner_machine.token))
	friend.lock(true)
	await wait_seconds(0.2)
	assert_false(server.session.locked, "not the friend")
	owner_machine.lock(true)
	assert_true(await _until(func() -> bool: return friend.locked))


func test_on_a_server_of_its_own_the_first_to_join_owns_the_room_and_it_passes_on() -> void:
	assert_true(await _open(""))
	assert_true(await _until(func() -> bool: return owner_machine.is_owner()), "first in")
	owner_machine.leave()
	assert_true(await _until(func() -> bool: return friend.is_owner()), "the next machine takes over")


func test_the_owner_takes_everyone_back_to_the_lobby() -> void:
	assert_true(await _open(owner_machine.token))
	_start_match(owner_machine)
	assert_true(await _until(func() -> bool: return _rounds.has(friend)))
	var back := []
	friend.party_screen_requested.connect(func() -> void: back.append(true))
	friend.send_request("back_to_party")
	await wait_seconds(0.2)
	assert_true(back.is_empty(), "not the friend")
	owner_machine.send_request("back_to_party")
	assert_true(await _until(func() -> bool: return not back.is_empty()), "everyone back")
	assert_true(await _until(func() -> bool: return server.game == null), "the round is gone")
	assert_false(server.session.locked, "open to new machines again")
	assert_false(MatchState.active)


func test_the_servers_game_plays_no_sound_but_tells_the_machines() -> void:
	assert_true(await _open(owner_machine.token))
	_start_match(owner_machine)
	assert_true(await _until(func() -> bool: return _rounds.has(friend)))
	var played := []
	Audio.played.connect(func(sound: StringName, _db: float) -> void: played.append(sound))
	var heard := []
	friend.sound_received.connect(func(sound: StringName, _db: float, _pitch: float) -> void: heard.append(sound))
	server.game.get_node("Arena").play_sound(&"bomb_place")
	assert_true(await _until(func() -> bool: return heard.has(&"bomb_place")), "the friend hears it")
	assert_false(played.has(&"bomb_place"), "not played here")


func test_a_custom_level_the_server_lacks_comes_with_the_request() -> void:
	var level := LevelData.load_file(LEVEL)
	var text := level.to_json()
	var sent := server._match_levels({ "levels": ["user://somewhere/else.json"], "custom": { "user://somewhere/else.json": text } })
	assert_eq(sent.size(), 1)
	assert_true(sent[0].begins_with(GameServer.SENT_LEVELS_DIR), sent[0])
	assert_eq(FileAccess.get_file_as_string(sent[0]), text, "kept as sent")
	assert_eq(level.save_file(TMP_LEVEL), OK)
	var same := server._match_levels({ "levels": [TMP_LEVEL], "custom": { TMP_LEVEL: FileAccess.get_file_as_string(TMP_LEVEL) } })
	assert_eq(same, [TMP_LEVEL] as Array[String], "the same one here: used as it is")
	assert_eq(server._match_levels({ "levels": ["user://nope.json"], "custom": {} }).size(), 0, "nothing to play")


func test_a_machine_on_the_servers_own_gets_a_snapshot_every_tick() -> void:
	assert_true(await _open(owner_machine.token))
	_start_match(owner_machine)
	assert_true(await _until(func() -> bool: return _rounds.has(owner_machine)))
	assert_true(owner_machine.is_host_on_this_machine())
	assert_true(server.session.is_on_this_machine(owner_machine.local_peer_id()))
	var got := [0]
	owner_machine.game_listener = SnapshotCounter.new(got)
	var ticks := 30
	for i in ticks:
		server.game.get_node("Arena").players[0].position.x += 1.0  # (something changes every tick)
		await get_tree().physics_frame
	assert_true(got[0] > ticks - 5, "%d snapshots in %d ticks" % [got[0], ticks])


func test_the_servers_game_runs_on_its_tick_and_shows_nothing() -> void:
	assert_true(await _open(owner_machine.token))
	_start_match(owner_machine)
	assert_true(await _until(func() -> bool: return server.game != null and server.game.round_started))
	var game := server.game
	assert_true(GameClock.is_fixed(game))
	assert_false(game.is_processing(), "Godot doesn't run it a frame at a time")
	var elapsed := game._elapsed
	var ticks := server.clock.ticks
	for i in 10:
		await get_tree().physics_frame
	var ran := server.clock.ticks - ticks
	assert_true(ran >= 9, "%d ticks" % ran)  # (physics_frame comes just before the frame's tick)
	assert_almost_eq(game._elapsed - elapsed, ran / float(Engine.physics_ticks_per_second), 0.001, "a tick's time each")
	assert_false(game.visible, "nothing drawn")
	assert_null(game.get_node_or_null("RadarHud"))
	var arena: Arena = game.get_node("Arena")
	var flash := TeleportFlash.new()
	arena.add_visual(flash)
	assert_false(is_instance_valid(flash), "no effects only to look at")
	var sprite: Node = arena.players[0].get_node("Sprite")
	assert_true(sprite.has_meta(GameClock.STOPPED), "nor animations")
	assert_false(arena.players[0].has_meta(GameClock.STOPPED), "but the player runs")


## Counts the snapshots a session gets (as its game would - see GameSync).
class SnapshotCounter extends RefCounted:
	var count: Array

	func _init(counter: Array) -> void:
		count = counter

	func on_snapshot(_data: PackedByteArray) -> void:
		count[0] += 1

	func on_event(_kind: String, _data: Variant) -> void:
		pass


func test_a_full_party_fits_every_machine_connects_to_the_server() -> void:
	assert_true(await _open(owner_machine.token))
	var more: Array[NetSession] = []
	for i in NetSession.MAX_MACHINES - 2:
		var session := _session("More%d" % i, "joy%d" % i, 2 + i)
		session.join("127.0.0.1:%d" % PORT)
		more.append(session)
	assert_true(await _until(func() -> bool: return server.session.party.size() == NetSession.MAX_MACHINES, 8.0),
		"%d of %d" % [server.session.party.size(), NetSession.MAX_MACHINES])
	for session in more:
		session.leave_now()


func test_a_server_of_its_own_takes_its_port_from_the_command_line() -> void:
	assert_true(ServerMain.wanted(PackedStringArray(["--server"])))
	assert_false(ServerMain.wanted(PackedStringArray([])))
	assert_eq(ServerMain.port_from(PackedStringArray(["--server", "--port=25999"])), 25999)
	assert_eq(ServerMain.port_from(PackedStringArray(["--port", "26000"])), 26000)
	assert_eq(ServerMain.port_from(PackedStringArray(["--port=nope"])), NetSession.DEFAULT_PORT)
	assert_eq(ServerMain.port_from(PackedStringArray([])), NetSession.DEFAULT_PORT)
