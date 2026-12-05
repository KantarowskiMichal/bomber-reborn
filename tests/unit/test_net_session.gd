extends TestCase
## Hosting and joining a party over a real (local) connection: a host and
## a client session in this one process.

const PORT := 25611
const TIMEOUT := 3.0

var host: NetSession
var client: NetSession


func before_each() -> void:
	host = _session("Host", [{ "device": "kb_wasd", "model": 0, "name": "Hosty" }])
	client = _session("Client", [{ "device": "kb_wasd", "model": 3, "name": "" }])


func after_each() -> void:
	client.leave()
	host.leave()


func _session(session_name: String, slots: Array) -> NetSession:
	var session := NetSession.new()
	session.name = session_name
	add_temp(session)
	var typed: Array[Dictionary] = []
	typed.assign(slots)
	session.set_local_slots(typed)
	return session


## Waits (a few seconds at most) until `condition` is true.
func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(TIMEOUT * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func _join() -> bool:
	assert_eq(host.host(PORT), OK)
	assert_eq(client.join("127.0.0.1:%d" % PORT), OK)
	return await _until(func() -> bool: return client.state == NetSession.State.JOINED and host.party.size() == 2)


# --- Addresses -----------------------------------------------------------------------

func test_addresses() -> void:
	assert_eq(NetSession.parse_address("192.168.1.20"), { "host": "192.168.1.20", "port": NetSession.DEFAULT_PORT })
	assert_eq(NetSession.parse_address(" 100.64.0.7:25570 "), { "host": "100.64.0.7", "port": 25570 })
	assert_eq(NetSession.parse_address("game.joinmc.link:12345"), { "host": "game.joinmc.link", "port": 12345 })
	assert_eq(NetSession.parse_address("[::1]:9000"), { "host": "::1", "port": 9000 })
	assert_eq(NetSession.parse_address("[fe80::1]"), { "host": "fe80::1", "port": NetSession.DEFAULT_PORT })
	assert_eq(NetSession.parse_address("fe80::1"), { "host": "fe80::1", "port": NetSession.DEFAULT_PORT }, "bare IPv6")
	for bad in ["", "host:", "host:abc", "host:70000", "[::1", "not a:valid:address", "my host"]:
		assert_eq(NetSession.parse_address(bad), {}, bad)


# --- Joining -----------------------------------------------------------------------

func test_host_and_join_share_the_party() -> void:
	assert_true(await _join(), "joined")
	assert_true(host.is_host())
	assert_false(client.is_host())
	assert_true(client.is_online())
	assert_true(await _until(func() -> bool: return client.party.size() == 2), "client got the party")
	assert_eq(client.party, host.party, "everyone sees the same party")
	assert_eq(host.party[0]["peer"], NetSession.HOST_PEER)
	assert_eq(host.party[0]["name"], "Hosty")
	assert_eq(host.party[1]["peer"], client.local_peer_id())
	assert_eq(client.local_party_slots().size(), 1)
	assert_eq(host.machines().size(), 2)


func test_the_same_device_on_two_machines_is_fine() -> void:
	assert_true(await _join())
	assert_eq(host.party[1]["device"], "kb_wasd", "the client's own WASD")


func test_colors_stay_unique_across_the_party() -> void:
	client.set_local_slots([{ "device": "kb_wasd", "model": 0, "name": "" }] as Array[Dictionary])  # the host's color
	assert_true(await _join())
	assert_ne(host.party[1]["model"], 0, "taken...")
	assert_ne(host.party[1]["model"], Lobby.NO_MODEL, "...so the newcomer gets a free color")


func test_client_changes_reach_everyone() -> void:
	assert_true(await _join())
	client.set_local_slots([
		{ "device": "kb_wasd", "model": 5, "name": "A" },
		{ "device": "kb_ijkl", "model": 6, "name": "B" },
	] as Array[Dictionary])
	assert_true(await _until(func() -> bool: return host.party.size() == 3), "host merged them")
	assert_true(await _until(func() -> bool: return client.party.size() == 3), "and sent the party back")
	assert_eq(host.party[0]["name"], "Hosty", "the host's players stay first")
	assert_eq(host.party[1]["name"], "A")
	assert_eq(host.party[2]["name"], "B")


func test_host_changes_reach_clients() -> void:
	assert_true(await _join())
	host.set_local_slots([{ "device": "kb_arrows", "model": 7, "name": "New" }] as Array[Dictionary])
	assert_true(await _until(func() -> bool: return client.party.size() == 2 and client.party[0]["model"] == 7))


# --- Turned away -----------------------------------------------------------------------

func test_a_different_version_is_turned_away() -> void:
	client.version_override = "0.0.0-old"
	var reasons: Array[String] = []
	client.connection_ended.connect(func(reason: String) -> void: reasons.append(reason))
	assert_eq(host.host(PORT), OK)
	assert_eq(client.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return not reasons.is_empty()), "told why")
	assert_true(reasons[0].contains("version"), reasons[0])
	assert_eq(client.state, NetSession.State.OFFLINE)
	assert_eq(host.party.size(), 1, "not in the party")


func test_a_full_party_turns_newcomers_away() -> void:
	var slots: Array[Dictionary] = []
	for model in Lobby.MAX_PLAYERS:
		slots.append({ "device": "kb_wasd", "model": model, "name": "" })
	host.set_local_slots(slots)
	var reasons: Array[String] = []
	client.connection_ended.connect(func(reason: String) -> void: reasons.append(reason))
	assert_eq(host.host(PORT), OK)
	assert_eq(client.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return not reasons.is_empty()))
	assert_true(reasons[0].contains("full"), reasons[0])


func test_cancel_while_connecting() -> void:
	assert_eq(client.join("127.0.0.1:%d" % (PORT + 1)), OK)  # nobody hosting there
	assert_eq(client.state, NetSession.State.CONNECTING)
	assert_false(client.is_online(), "not in a party yet")
	client.leave()  # ENet would give up after a while; leaving works meanwhile
	assert_eq(client.state, NetSession.State.OFFLINE)


# --- Leaving -----------------------------------------------------------------------

func test_a_client_leaving_takes_its_players() -> void:
	assert_true(await _join())
	client.leave()
	assert_true(await _until(func() -> bool: return host.party.size() == 1), "gone from the party")
	assert_eq(client.state, NetSession.State.OFFLINE)
	assert_eq(client.party.size(), 1, "back to its own players")
	assert_eq(client.party[0]["peer"], NetSession.HOST_PEER)


func test_the_host_leaving_ends_the_party() -> void:
	assert_true(await _join())
	var reasons: Array[String] = []
	client.connection_ended.connect(func(reason: String) -> void: reasons.append(reason))
	host.leave()
	assert_true(await _until(func() -> bool: return not reasons.is_empty()), "the client notices")
	assert_eq(reasons[0], "The host closed the lobby.", "told why - not a lost connection")
	assert_eq(client.state, NetSession.State.OFFLINE)


func test_a_closed_lobby_mid_game_isnt_reconnected_to() -> void:
	assert_true(await _join())
	client.game_listener = Node.new()  # in a game: a dropped connection would be retried
	var reasons: Array[String] = []
	client.connection_ended.connect(func(reason: String) -> void: reasons.append(reason))
	host.leave()
	assert_true(await _until(func() -> bool: return not reasons.is_empty()))
	assert_eq(client.state, NetSession.State.OFFLINE, "no point reconnecting to a closed lobby")
	client.game_listener.free()


func test_hosting_again_right_after_closing() -> void:
	assert_true(await _join())
	host.leave()  # still saying goodbye on the port for a moment...
	assert_eq(host.host(PORT), OK, "...but hosting again takes it back at once")
