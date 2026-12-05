extends TestCase
## The game's own session (Net) with the Lobby and the Players screen: a
## test session plays the friend on another machine, over a real (local)
## connection.

const PORT := 25621
const TIMEOUT := 3.0
const LobbyScene := preload("res://ui/lobby/lobby.tscn")
const OnlineScene := preload("res://ui/online/online_menu.tscn")

var friend: NetSession


func before_each() -> void:
	friend = NetSession.new()
	friend.name = "Friend"
	add_temp(friend)
	friend.set_local_slots([{ "device": "kb_wasd", "model": 5, "name": "Pal" }] as Array[Dictionary])


func after_each() -> void:
	friend.leave()
	Net.leave()


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(TIMEOUT * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


## Net hosts, the friend joins.
func _host_with_friend() -> bool:
	assert_eq(Net.host(PORT), OK)
	assert_eq(friend.join("127.0.0.1:%d" % PORT), OK)
	return await _until(func() -> bool: return Lobby.player_count() == 3)


func test_hosting_brings_friends_into_the_lobby() -> void:
	assert_true(await _host_with_friend(), "the friend's player arrived")
	assert_eq(Lobby.players[2]["name"], "Pal")
	assert_false(Lobby.is_local(2), "theirs, not ours")
	assert_true(Lobby.is_local(0))


func test_our_edits_reach_the_friend() -> void:
	assert_true(await _host_with_friend())
	Lobby.set_player_name(0, "Me")
	assert_true(await _until(func() -> bool: return friend.party[0]["name"] == "Me"), "names too")
	Lobby.add_player()
	assert_true(await _until(func() -> bool: return friend.party.size() == 4))


func test_the_friend_leaving_removes_their_player() -> void:
	assert_true(await _host_with_friend())
	friend.leave()
	assert_true(await _until(func() -> bool: return Lobby.player_count() == 2))


func test_closing_the_party_brings_back_just_ours() -> void:
	assert_true(await _host_with_friend())
	Net.leave()
	assert_eq(Lobby.player_count(), 2)
	for i in Lobby.player_count():
		assert_true(Lobby.is_local(i))


func test_as_a_client_our_newer_edits_win_over_old_echoes() -> void:
	# This time the friend hosts and Net joins.
	assert_eq(friend.host(PORT), OK)
	assert_eq(Net.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return Net.state == NetSession.State.JOINED and Lobby.player_count() == 3))
	var mine := Lobby.players.find_custom(func(slot: Dictionary) -> bool: return slot["peer"] == Net.local_peer_id())
	assert_true(mine >= 0)
	Lobby.set_player_name(mine, "Newest")
	# An echo of the party from before the edit arrives late:
	var stale := friend.party.duplicate(true)
	for slot: Dictionary in stale:
		if slot["peer"] == Net.local_peer_id():
			slot["name"] = "Old"
	friend._party.rpc(stale)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(Lobby.players[mine]["name"], "Newest", "not overwritten")
	assert_true(await _until(func() -> bool:
		return friend.party.any(func(slot: Dictionary) -> bool: return slot["name"] == "Newest")), "and the host has it")


func test_players_screen_in_a_party() -> void:
	assert_true(await _host_with_friend())
	var screen: Control = add_temp(LobbyScene.instantiate())
	await get_tree().process_frame
	var rows: Array[Node] = screen.get_node("%PlayerList").get_children()
	assert_eq(rows.size(), 3)
	assert_true(rows[2].find_children("*", "OptionButton", true, false).is_empty(), "the friend's player can't be edited here")
	assert_false(rows[0].find_children("*", "OptionButton", true, false).is_empty(), "ours can")
	assert_true(screen.get_node("%DevicesLabel").text.contains("hosting on port %d" % PORT), screen.get_node("%DevicesLabel").text)
	assert_eq(screen.get_node("%BackButton").text, "Close Party")
	screen._on_back_pressed()
	assert_not_null(screen.get_node_or_null("LeaveDialog"), "asks before closing the party")


func test_online_screen_checks_the_address() -> void:
	var screen: Control = add_temp(OnlineScene.instantiate())
	screen.get_node("%AddressEdit").text = "not a:valid:address"
	screen._on_join_pressed()
	assert_eq(Net.state, NetSession.State.OFFLINE, "didn't try")
	assert_true(screen.get_node("%Status").text.begins_with("Enter the host's address"))


func test_party_screen_fits_a_720_high_screen() -> void:
	assert_true(await _host_with_friend())
	var viewport: SubViewport = add_temp(SubViewport.new())
	viewport.size = Vector2i(1280, 720)  # the game's base size
	var screen: Control = LobbyScene.instantiate()
	viewport.add_child(screen)
	Lobby.set_device(0, Lobby.NO_DEVICE)  # a problem line shows too
	for i in 3:
		await get_tree().process_frame
	var footer: Control = screen.get_node("Margin/Layout/Footer")
	assert_true(screen.get_node("%ProblemLabel").visible)
	assert_true(footer.get_global_rect().end.y <= 720.0, "buttons on screen: %s" % footer.get_global_rect())
