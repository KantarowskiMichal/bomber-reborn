extends TestCase
## Playing online: a host Game and a client Game side by side in this one
## process, each with its own session, over a real (local) connection. The
## host runs the round; the client shows it and sends its player's inputs.

const PORT := 25641
const TIMEOUT := 4.0
const GameScene := preload("res://game/game.tscn")

var host: NetSession
var client: NetSession
var host_game: Game
var client_game: Game
var _round_data: Dictionary = {}


func before_each() -> void:
	_round_data = {}
	EventCodec.unpacked_kinds.clear()
	GameSettings.round_countdown = false
	GameSettings.draw_window = 0.0
	GameSettings.bomb_fuse_time = 0.6
	GameSettings.explosion_duration = 0.3
	host = _session("Host", "kb_arrows", 0)
	client = _session("Client", "kb_wasd", 1)
	client.round_received.connect(func(data: Dictionary) -> void: _round_data = data)


func after_each() -> void:
	assert_eq(EventCodec.unpacked_kinds, {}, "every event in the round packed small (see EventCodec.EVENTS)")
	for action in ["kb_wasd_bomb", "kb_wasd_left", "kb_wasd_right", "kb_wasd_up", "kb_wasd_down"]:
		_key(action, false)
	get_tree().paused = false
	client.leave()
	host.leave()


func _session(session_name: String, device: String, model: int) -> NetSession:
	var session := NetSession.new()
	session.name = session_name
	add_temp(session)
	session.set_local_slots([{ "device": device, "model": model, "name": "" }] as Array[Dictionary])
	return session


func _until(condition: Callable, seconds := TIMEOUT) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


## The party gets together, the host starts a round, the client loads it.
func _start_round() -> bool:
	assert_eq(host.host(PORT), OK)
	assert_eq(client.join("127.0.0.1:%d" % PORT), OK)
	if not await _until(func() -> bool: return client.state == NetSession.State.JOINED and host.party.size() == 2):
		return false
	host_game = GameScene.instantiate()
	host_game.session = host
	add_temp(host_game)
	if not await _until(func() -> bool: return not _round_data.is_empty()):
		return false
	client_game = GameScene.instantiate()
	client_game.session = client
	client_game.round_data = _round_data
	add_temp(client_game)
	return true


func test_a_client_whose_level_differs_gets_the_round_whole() -> void:
	assert_true(await _start_round())
	assert_true(_round_data.has("level_path"), "the game's own level: just which")
	_round_data = {}
	client.send_request("whole_round")  # (what Net asks when its copy isn't the host's)
	assert_true(await _until(func() -> bool: return not _round_data.is_empty()))
	assert_true(_round_data.has("level"), "the level itself")
	assert_true(_round_data.has("state"), "as it is now")


func _host_arena() -> Arena:
	return host_game.get_node("Arena")


func _client_arena() -> Arena:
	return client_game.get_node("Arena")


## Presses or releases a key on the client's keyboard, as a real key event
## does: it counts from the start of the next frame.
func _key(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


## Presses a button for a few frames.
func _tap(action: StringName) -> void:
	_key(action, true)
	for i in 3:
		await get_tree().process_frame
	_key(action, false)
	await get_tree().process_frame


# --- Starting ----------------------------------------------------------------------

func test_client_shows_the_same_round() -> void:
	assert_true(await _start_round(), "round started on both")
	assert_true(client_game.is_client())
	assert_false(host_game.is_client())
	assert_eq(_client_arena().grid, _host_arena().grid, "the same arena")
	assert_eq(client_game.players.size(), 2)
	assert_true(client_game.players[0].replicated, "the host runs every player")
	assert_true(client_game.players[1].is_local(), "this one is ours (we send its input)")
	assert_false(host_game.players[1].is_local(), "on the host, it's the client's")


func test_players_move_where_the_host_says() -> void:
	assert_true(await _start_round())
	var hosted := host_game.players[0]
	hosted.position += Vector2(40, 0)
	var shown := client_game.players[0]
	assert_true(await _until(func() -> bool: return shown.position.distance_to(hosted.position) < 2.0),
		"glided there: %s vs %s" % [shown.position, hosted.position])


func test_once_the_client_has_it_all_nothing_more_goes() -> void:
	assert_true(await _start_round())
	var writer: SnapshotWriter = host_game.get_node("GameSync")._writer
	var peer: int = host.connected_machines()[0]
	assert_true(await _until(func() -> bool:
		return writer._machines.has(peer) and writer._machines[peer].unconfirmed.is_empty()),
		"it said it got what there is")
	host_game.players[0].position += Vector2(40, 0)
	var shown := client_game.players[0]
	assert_true(await _until(func() -> bool: return shown.position.distance_to(host_game.players[0].position) < 2.0),
		"a change goes")
	assert_true(await _until(func() -> bool: return writer._machines[peer].unconfirmed.is_empty()), "and is got")


# --- Inputs and what happens ----------------------------------------------------------------

func test_the_client_moves_its_own_player_at_once_and_the_host_agrees() -> void:
	assert_true(await _start_round())
	var mine := client_game.players[1]
	var hosted := host_game.players[1]
	var keys := { Vector2i.RIGHT: &"kb_wasd_right", Vector2i.LEFT: &"kb_wasd_left", Vector2i.DOWN: &"kb_wasd_down",
		Vector2i.UP: &"kb_wasd_up" }
	var way := Vector2i.ZERO
	for step: Vector2i in keys:  # (they start anywhere: a way out, a crate in it broken)
		var cell := hosted.grid_pos + step
		if _host_arena().get_cell_type(cell) == Arena.CellType.SOFT_BLOCK:
			_host_arena()._soft_blocks[cell].destroy()
			assert_true(await _until(func() -> bool: return not _client_arena()._soft_blocks.has(cell)))
		if _host_arena().is_tile_walkable(cell):
			way = step
			break
	var start := mine.position
	_key(keys[way], true)
	assert_true(await _until(func() -> bool: return mine.position.distance_to(start) > 2.0), "it moves")
	assert_true(mine.predicted, "moved here, not shown as the host has it")
	await wait_seconds(0.4)
	_key(keys[way], false)
	await wait_seconds(0.4)
	assert_true(mine.position.distance_to(start) > 32.0, "walked a fair way: %s to %s" % [start, mine.position])
	assert_almost_eq(mine.position.distance_to(hosted.position), 0.0, 0.25, "where the host has them")
	assert_eq(mine._offset, Vector2.ZERO, "nothing left to fix")


func test_once_the_round_is_decided_the_client_cant_move_its_player() -> void:
	assert_true(await _start_round())
	var mine := client_game.players[1]
	_host_arena().kill_player(host_game.players[0], Vector2.ZERO)
	assert_true(await _until(func() -> bool: return _client_arena().finishing), "frozen on the client too")
	var start := mine.position
	var sim := mine._sim
	for action: StringName in [&"kb_wasd_right", &"kb_wasd_left", &"kb_wasd_down", &"kb_wasd_up"]:
		_key(action, true)
		await wait_seconds(0.3)
		_key(action, false)
	await get_tree().process_frame
	assert_almost_eq(mine._sim.distance_to(sim), 0.0, 0.01, "not moved here")
	assert_almost_eq(mine.position.distance_to(start), 0.0, 0.01, "nor shown moved")


func test_client_bomb_goes_through_the_host() -> void:
	assert_true(await _start_round())
	await _tap(&"kb_wasd_bomb")
	assert_true(await _until(func() -> bool: return _host_arena().bombs.size() == 1), "the host placed it")
	assert_true(await _until(func() -> bool: return _client_arena()._replica_bombs.size() == 1), "and the client shows it")
	assert_true(_client_arena().bombs.is_empty(), "the client didn't place one itself")


func test_a_bomb_pressed_during_the_countdown_isnt_placed_after_it() -> void:
	GameSettings.round_countdown = true
	assert_true(await _start_round())
	assert_false(host_game.round_started, "counting down")
	await _tap(&"kb_wasd_bomb")
	await wait_seconds(0.3)  # (the press reaches the host meanwhile)
	assert_false(host_game.round_started, "still counting down")
	assert_true(await _until(func() -> bool: return host_game.round_started, RoundCountdown.duration() + 2.0))
	await wait_seconds(0.3)
	assert_true(_host_arena().bombs.is_empty(), "the press before GO was dropped")


func test_explosion_and_death_come_from_the_host() -> void:
	assert_true(await _start_round())
	await _tap(&"kb_wasd_bomb")  # the client's player stands on its own bomb
	var victim := client_game.players[1]
	assert_true(await _until(func() -> bool: return not victim.is_alive), "died on the client too")
	assert_true(_client_arena()._replica_bombs.is_empty(), "the bomb went off")
	assert_true(_client_arena().get_effect_count() > 0, "with the death animation the host picked")
	assert_true(await _until(func() -> bool: return client_game.game_over), "round over")
	assert_eq(client_game.round_winners, [client_game.players[0]] as Array[Player], "the host's player won")
	assert_true(client_game.get_node("RoundResult").visible)


func test_the_client_hears_what_the_host_does() -> void:
	assert_true(await _start_round())
	var heard := { "host": [], "client": [] }
	# (one Audio for both machines here: a blast heard a moment later counts as a chain's)
	var note := func(sound: StringName, machine: String) -> void:
		heard[machine].append(&"explosion" if sound == &"explosion_chain" else sound)
	_host_arena().sound_heard.connect(note.bind("host"))
	_client_arena().sound_heard.connect(note.bind("client"))
	var cell: Vector2i = _host_arena()._soft_blocks.keys()[0]
	_host_arena()._soft_blocks[cell].destroy()
	await _tap(&"kb_wasd_bomb")  # the client's player stands on its own bomb
	assert_true(await _until(func() -> bool: return client_game.game_over, 8.0), "round over")
	await wait_seconds(2.0)  # (the death animation plays out)
	for sound: StringName in [&"block_break", &"bomb_place", &"explosion", &"player_death"]:
		assert_has(heard["host"], sound)
	heard["host"].sort()
	heard["client"].sort()
	assert_eq(heard["client"], heard["host"], "each sound once - played itself, or sent by the host")


func test_poison_shows_and_kills_on_the_client_too() -> void:
	assert_true(await _start_round())
	var hosted := host_game.players[1]
	hosted.poison = 0.6
	var shown := client_game.players[1]
	assert_true(await _until(func() -> bool: return shown.poison > 0.5), "the client sees how poisoned they are")
	_host_arena().poison_player(hosted)
	assert_true(await _until(func() -> bool: return not shown.is_alive), "died on the client too")
	assert_true(_client_arena()._effects.get_children().any(func(e: Node) -> bool: return e is PoisonDeathEffect),
		"of poison")
	assert_true(await _until(func() -> bool: return client_game.game_over, 8.0), "round over once it's played out")


func test_blocks_and_powerups_follow_the_host() -> void:
	assert_true(await _start_round())
	var cell: Vector2i = _host_arena()._soft_blocks.keys()[0]
	_host_arena()._soft_blocks[cell].destroy()
	assert_true(await _until(func() -> bool: return not _client_arena()._soft_blocks.has(cell)), "broken on the client")
	assert_eq(_client_arena().get_cell_type(cell), _host_arena().get_cell_type(cell))
	_host_arena().spawn_powerup(Vector2i(1, 1) + Vector2i(1, 0), Powerup.Type.KICK)
	assert_true(await _until(func() -> bool: return _client_arena().powerups.has(Vector2i(2, 1))), "power-up shown")


func test_client_movement_goes_through_the_host() -> void:
	assert_true(await _start_round())
	var hosted := host_game.players[1]
	var start := hosted.grid_pos
	# (they start in a corner - whichever: walk away from its wall)
	var way := &"kb_wasd_left" if start.x > 1 else &"kb_wasd_right"
	_key(way, true)
	var moved := await _until(func() -> bool: return hosted.grid_pos != start)
	_key(way, false)
	assert_true(moved, "the host moved the client's player")


# --- Pausing ----------------------------------------------------------------------

func test_pausing_is_for_everyone() -> void:
	assert_true(await _start_round())
	client.send_request("pause", "Blue")
	var client_menu: PauseMenu = client_game.get_node("PauseMenu")
	var host_menu: PauseMenu = host_game.get_node("PauseMenu")
	assert_true(await _until(func() -> bool: return host_menu.visible and client_menu.visible), "both paused")
	assert_eq(client_menu.get_node("%PausedBy").text, "by Blue")
	client_menu._on_resume()  # Resume on the client asks the host
	assert_true(await _until(func() -> bool: return not host_menu.visible and not client_menu.visible), "both resumed")


# --- Leaving ----------------------------------------------------------------------

func test_a_machine_leaving_takes_its_players_out() -> void:
	assert_true(await _start_round())
	client.leave()
	assert_true(await _until(func() -> bool: return not host_game.players[1].is_alive), "out of the round")
	assert_true(await _until(func() -> bool: return host_game.game_over), "and the host's player wins")


# --- Dropped connections ----------------------------------------------------------------

func test_leaving_on_purpose_is_not_waited_for() -> void:
	assert_true(await _start_round())
	client.leave()
	assert_true(await _until(func() -> bool: return not host_game.players[1].is_alive))
	assert_false(host_game.get_node("DisconnectOverlay").visible, "nobody waits for someone who left")


func test_a_dropped_client_is_waited_for_and_comes_back() -> void:
	assert_true(await _start_round())
	_host_arena()._soft_blocks.values()[0].destroy()  # something changed during the round
	var old_id := client.local_peer_id()
	_round_data = {}
	client.simulate_connection_drop()
	assert_eq(client.state, NetSession.State.RECONNECTING)
	assert_true(client_game.get_node("DisconnectOverlay").visible, "the client says it's reconnecting")

	var host_overlay: DisconnectOverlay = host_game.get_node("DisconnectOverlay")
	assert_true(await _until(func() -> bool: return host_overlay.visible), "the host waits")
	assert_true(get_tree().paused, "everyone waits")
	assert_true(host_overlay.get_message().contains(host_game.players[1].get_display_name()))
	assert_true(host_game.players[1].is_alive, "their player is kept")

	assert_true(await _until(func() -> bool: return client.state == NetSession.State.JOINED), "got back in")
	assert_true(await _until(func() -> bool: return not host_overlay.visible), "carry on")
	assert_false(get_tree().paused)
	assert_ne(client.local_peer_id(), old_id, "a new connection...")
	assert_eq(host_game.players[1].peer, client.local_peer_id(), "...with its player back")
	assert_eq(host.party.size(), 2, "still in the party")

	assert_true(await _until(func() -> bool: return not _round_data.is_empty()), "got the round as it is now")
	assert_true(_round_data.has("state"))
	client_game.queue_free()
	client_game = GameScene.instantiate()
	client_game.session = client
	client_game.round_data = _round_data
	add_temp(client_game)
	assert_true(client_game.round_started, "already going: no countdown")
	assert_eq(_client_arena()._soft_blocks.size(), _host_arena()._soft_blocks.size(), "the broken block stays broken")
	assert_true(client_game.players[1].is_local(), "and it's ours again")


func test_continue_without_a_dropped_machine() -> void:
	assert_true(await _start_round())
	client.simulate_connection_drop()
	var host_overlay: DisconnectOverlay = host_game.get_node("DisconnectOverlay")
	assert_true(await _until(func() -> bool: return host_overlay.visible))
	host_game._continue_without_missing()  # someone pressed "Continue without them"
	assert_false(get_tree().paused)
	assert_false(host_game.players[1].is_alive, "their player is out")
	assert_true(host.away_machines().is_empty(), "and the machine let go")
	client.leave()


func test_clients_see_the_waiting_screen_too() -> void:
	assert_true(await _start_round())
	host_game.wait_for_players("connection_99", [host_game.players[0]] as Array[Player], "Green lost connection")
	var overlay: DisconnectOverlay = client_game.get_node("DisconnectOverlay")
	assert_true(await _until(func() -> bool: return overlay.visible), "shown on the client")
	assert_true(overlay.get_message().contains("Green lost connection"))
	host_game.wait_for_players("connection_99", [] as Array[Player], "")
	assert_true(await _until(func() -> bool: return not overlay.visible), "and gone again")


func test_coming_back_before_the_host_noticed_the_drop() -> void:
	# On a real network the dropped side often reconnects before the host
	# times out the old connection: the same machine says hello again.
	assert_true(await _start_round())
	# The old connection goes quiet (as when a machine loses its network):
	# the host doesn't know yet. The same machine then says hello again.
	var silent: MultiplayerPeer = client._api.multiplayer_peer
	client.game_listener = null
	client._api.multiplayer_peer = null
	client.state = NetSession.State.OFFLINE
	var again := NetSession.new()
	again.name = "ClientAgain"
	add_temp(again)
	again.token = client.token
	again.set_local_slots([{ "device": "kb_wasd", "model": 1, "name": "" }] as Array[Dictionary])
	var returned := []
	host.machine_returned.connect(func(old_peer: int, new_peer: int) -> void: returned.append([old_peer, new_peer]))
	assert_eq(again.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return again.state == NetSession.State.JOINED), "welcomed back")
	assert_eq(returned.size(), 1, "recognized as the same machine")
	assert_eq(host.party.size(), 2, "not a new machine")
	assert_eq(host_game.players[1].peer, again.local_peer_id(), "its player moved to the new connection")
	await wait_seconds(0.3)
	assert_false(host_game.get_node("DisconnectOverlay").visible, "the old connection's hang-up isn't waited for")
	again.leave()
	silent.close()


# --- Matches ----------------------------------------------------------------------

func test_a_match_round_reaches_the_client_with_its_score() -> void:
	MatchState.start(["res://levels/classic.json", "res://levels/open_arena.json"] as Array[String], 3, false)
	assert_true(await _start_round())
	var match_data: Dictionary = _round_data["match"]
	assert_true(match_data["active"])
	assert_eq(match_data["wins_needed"], 3)
	assert_eq(match_data["levels"], MatchState.levels)
	assert_true(client_game.get_node("ScoreHud").visible, "the score bar shows on the client")
	await _tap(&"kb_wasd_bomb")  # the client's player blows themselves up
	assert_true(await _until(func() -> bool: return client_game.game_over), "round over on the client")
	var result: RoundResult = client_game.get_node("RoundResult")
	assert_true(await _until(func() -> bool: return result.visible))
	assert_eq(MatchState.get_score(1), 1, "the host's player scored")
	assert_eq(client_game.round_winners, [client_game.players[0]] as Array[Player])


## A match round over on both: the client's player blew themselves up. The
## host's result moves on into `continued` instead of the next round.
## `owner`: the room's owner (0: the client - it joined first).
func _end_match_round(continued: Array, owner := 0) -> RoundResult:
	MatchState.start(["res://levels/classic.json", "res://levels/open_arena.json"] as Array[String], 3, false)
	assert_true(await _start_round())
	if owner != 0:
		host.owner_peer = owner
		client.owner_peer = owner
	var host_result: RoundResult = host_game.get_node("RoundResult")
	for connection in host_result.continue_requested.get_connections():
		host_result.continue_requested.disconnect(connection["callable"])  # (no next round here)
	host_result.continue_requested.connect(func() -> void: continued.append(true))
	await _tap(&"kb_wasd_bomb")
	var result: RoundResult = client_game.get_node("RoundResult")
	assert_true(await _until(func() -> bool: return result.visible and result.is_accepting_continue()))
	await get_tree().process_frame
	return result


static func _any_key() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	return key


func test_the_rooms_owner_moves_the_match_on() -> void:
	var continued := []
	var result := await _end_match_round(continued)  # (the client joined first: it owns the room)
	assert_true(result.get_node("%Hint").visible, "the owner is asked to press a button")
	result._input(_any_key())
	assert_true(await _until(func() -> bool: return not continued.is_empty()), "the host moved on")


func test_the_others_wait_for_the_owner() -> void:
	var continued := []
	var result := await _end_match_round(continued, 99)  # someone else owns the room
	assert_false(result.get_node("%Hint").visible, "no prompt")
	result._input(_any_key())
	client.send_request("continue")  # (as an older client would)
	for i in 10:
		await get_tree().process_frame
	assert_eq(continued, [], "the host didn't move on")
	assert_true(result.visible, "still on the result")


# --- Sudden death ------------------------------------------------------------------

func _holes(arena: Arena) -> Array[Vector2i]:
	var holes: Array[Vector2i] = []
	for x in arena.width:
		for y in arena.height:
			if arena.is_hole(Vector2i(x, y)):
				holes.append(Vector2i(x, y))
	return holes


func test_sudden_death_plays_out_the_same_on_the_client() -> void:
	GameSettings.sudden_death_time = 0.3
	for key: String in SuddenDeath.SCENARIO_SETTINGS.values():
		GameSettings.set(key, 0)
	GameSettings.sudden_death_weight_void = 10
	GameSettings.void_interval = 0.15
	assert_true(await _start_round())
	var client_hud: SuddenDeathHud = client_game.get_node("SuddenDeathHud")
	assert_true(await _until(client_hud.is_banner_showing), "the client sees it start")
	assert_true(await _until(func() -> bool: return _holes(_host_arena()).size() >= 3, 10.0), "tiles fall away on the host")
	assert_true(await _until(func() -> bool: return _holes(_client_arena()) == _holes(_host_arena())),
		"the same ones on the client")
	var bouncer := client_game.get_node("Arena/SuddenDeath").get_children().filter(
		func(child: Node) -> bool: return child is VoidBouncer)
	assert_eq(bouncer.size(), 1, "and the bouncing bomb")
