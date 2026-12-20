extends TestCase
## Measuring network traffic (NetStats, shown by the debug menu): what a
## session sends and receives by kind, what ENet puts on the wire, and each
## connection's round trip time and loss.

const PORT := 25651
const TIMEOUT := 3.0

var host: NetSession
var client: NetSession


func after_each() -> void:
	if client:
		client.leave_now()
	if host:
		host.leave_now()


# --- Counting -------------------------------------------------------------------------

func test_nothing_is_counted_while_off() -> void:
	var stats := NetStats.new()
	stats.count("sent", "event", ["bomb", { "cell": Vector2i(1, 1) }])
	stats.tick(NetStats.WINDOW)
	assert_eq(stats.last, {})


func test_a_message_weighs_its_encoded_arguments_and_a_header() -> void:
	var args := ["bomb", { "cell": Vector2i(1, 1) }]
	var expected := NetStats.RPC_HEADER + var_to_bytes(args[0]).size() + var_to_bytes(args[1]).size()
	assert_eq(NetStats.message_size(args), expected)


func test_rates_come_per_second_by_kind_and_event_kind() -> void:
	var stats := NetStats.new()
	stats.enabled = true
	var args := ["explosion", { "id": 3 }]
	stats.count("sent", "event", args, 3, "explosion")  # (to three machines)
	stats.count("sent", "snapshot", [{ "round": 1 }])
	stats.count("received", "input", [{ 1: [] }])
	stats.tick(0.4)
	assert_eq(stats.last, {}, "the window isn't over yet")
	stats.tick(NetStats.WINDOW - 0.4)
	var size := NetStats.message_size(args)
	assert_almost_eq(stats.last["sent"]["event"][0], size * 3.0 / NetStats.WINDOW, 0.01)
	assert_almost_eq(stats.last["sent"]["event"][1], 3.0 / NetStats.WINDOW, 0.01)
	assert_almost_eq(stats.last["events_sent"]["explosion"][1], 3.0 / NetStats.WINDOW, 0.01)
	assert_true(stats.last["sent"].has("snapshot"))
	assert_true(stats.last["received"].has("input"))
	assert_eq(stats.last["wire"], {}, "no connection: nothing from ENet")


func test_each_window_starts_afresh() -> void:
	var stats := NetStats.new()
	stats.enabled = true
	stats.count("sent", "snapshot", [{}])
	stats.tick(NetStats.WINDOW)
	stats.tick(NetStats.WINDOW)
	assert_false(stats.last["sent"].has("snapshot"), "nothing sent in the second")


func test_the_report_lists_what_went_by() -> void:
	var stats := NetStats.new()
	assert_true(stats.report("offline").contains("measuring"), "nothing measured yet")
	stats.enabled = true
	stats.count("sent", "snapshot", [PackedByteArray()], 30)
	stats.count("sent", "sound", ["sound", ["bomb_place", 0.0, 1.0]], 1, "sound")
	stats.tick(NetStats.WINDOW)
	var text := stats.report("hosting")
	assert_true(text.begins_with("NET  hosting"), text)
	assert_true(text.contains("snapshot"), text)
	assert_true(text.contains("30/s"), text)
	assert_true(text.contains("sound"), text)
	assert_false(text.contains("input"), "nothing of it: no row")
	assert_true(text.contains("unreliable"), text)


# --- Over a real connection ----------------------------------------------------------

func _session(session_name: String) -> NetSession:
	var session := NetSession.new()
	session.name = session_name
	add_temp(session)
	session.set_local_slots([{ "device": "kb_wasd", "model": 0, "name": session_name }] as Array[Dictionary])
	return session


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(TIMEOUT * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func test_a_session_measures_both_ends_of_a_connection() -> void:
	host = _session("Host")
	client = _session("Client")
	assert_eq(host.host(PORT), OK)
	assert_eq(client.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return client.state == NetSession.State.JOINED))
	host.stats.enabled = true
	client.stats.enabled = true
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < int(NetStats.WINDOW * 1000) + 100:
		host.send_snapshot(PackedByteArray([1, 2, 3, 4]))
		client.send_input(InputCodec.pack(1, 0, [[1, 0, 0, 1, [PlayerInput.new(Vector2.RIGHT)]]]))
		var delta := get_process_delta_time()
		host.update_stats(delta)
		client.update_stats(delta)
		await get_tree().process_frame
	assert_false(host.stats.last.is_empty(), "measured")
	assert_true(host.stats.last["sent"]["snapshot"][1] > 0.0)
	assert_true(client.stats.last["received"]["snapshot"][1] > 0.0, "the client got them")
	assert_true(host.stats.last["received"]["input"][1] > 0.0, "and the host the inputs")
	assert_true(host.stats.last["wire"]["sent"][0] > 0.0, "ENet counted the bytes")
	assert_eq(host.stats.last["peers"].size(), 1, "one connection")
	assert_eq(client.stats.last["peers"][0]["id"], NetSession.HOST_PEER, "the client's is to the host")
	var text := host.stats.report("hosting")
	assert_true(text.contains("rtt"), text)
	assert_true(text.contains("ENet"), text)
