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
	friend.leave_now()
	Net.leave_now()  # the port is free for the next test


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(TIMEOUT * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


## Net hosts (its server runs here, and it joins it), then the friend joins.
func _host_with_friend() -> bool:
	assert_eq(Net.host(PORT), OK)
	if not await _until(func() -> bool: return Net.state == NetSession.State.JOINED):
		return false
	assert_eq(friend.join("127.0.0.1:%d" % PORT), OK)
	return await _until(func() -> bool: return Lobby.player_count() == 3)


func test_hosting_brings_friends_into_the_lobby() -> void:
	assert_true(await _host_with_friend(), "the friend's player arrived")
	assert_eq(Lobby.players[2]["name"], "Pal")
	assert_false(Lobby.is_local(2), "theirs, not ours")
	assert_true(Lobby.is_local(0))


func test_outfits_travel_with_the_players() -> void:
	var outfit := Cosmetics.default_outfit()
	outfit["shape"] = "star"
	outfit["hat"] = "crown"
	friend.set_local_slots([{ "device": "kb_wasd", "model": 5, "name": "Pal", "outfit": outfit }] as Array[Dictionary])
	assert_true(await _host_with_friend())
	assert_true(await _until(func() -> bool: return Lobby.players[2]["outfit"]["hat"] == "crown"), "their crown")
	var mine := Characters.create("Me")
	Characters.dress(mine["id"], "eyes", "shades")
	Lobby.set_character(0, mine["id"])
	assert_true(await _until(func() -> bool: return friend.party[0]["outfit"]["eyes"] == "shades"), "and our shades")


func test_our_edits_reach_the_friend() -> void:
	assert_true(await _host_with_friend())
	Lobby.set_character(0, Characters.create("Me")["id"])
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
	Lobby.set_character(mine, Characters.create("Newest")["id"])
	# An echo of the party from before the edit arrives late:
	var stale := friend.party.duplicate(true)
	for slot: Dictionary in stale:
		if slot["peer"] == Net.local_peer_id():
			slot["name"] = "Old"
	friend._party.rpc(stale, [], false, friend.owner_peer)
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
	assert_eq(screen.get_node("%BackButton").text, "Close Lobby")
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


# --- Ready, and creating the match ----------------------------------------------------------

func test_everyone_must_be_ready_before_the_match_is_created() -> void:
	assert_true(await _host_with_friend())
	var screen: Control = add_temp(LobbyScene.instantiate())
	await get_tree().process_frame
	var create: Button = screen.get_node("%ContinueButton")
	var ready_button: Button = screen.get_node("%ReadyButton")
	assert_true(ready_button.visible)
	assert_true(create.disabled, "nobody is ready yet")
	ready_button.button_pressed = true  # the host is ready
	assert_true(await _until(func() -> bool: return Net.is_ready(Net.local_peer_id())))
	assert_true(await _until(func() -> bool: return friend.is_ready(Net.local_peer_id())), "the friend sees it")
	assert_true(await _until(func() -> bool: return create.text == "Waiting for 1 not ready"), create.text)
	assert_true(create.disabled, "the friend isn't")
	friend.set_ready(true)
	assert_true(await _until(func() -> bool: return Net.all_ready()))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(create.disabled, "now the host can create the match")
	assert_eq(create.text, "Create Match...")


func test_changing_your_players_takes_back_ready() -> void:
	assert_true(await _host_with_friend())
	friend.set_ready(true)
	assert_true(await _until(func() -> bool: return Net.is_ready(friend.local_peer_id())))
	friend.set_local_slots([{ "device": "kb_wasd", "model": 6, "name": "Pal" }] as Array[Dictionary])
	assert_true(await _until(func() -> bool: return not Net.is_ready(friend.local_peer_id())), "not ready any more")


func test_a_created_match_turns_new_machines_away() -> void:
	assert_true(await _host_with_friend())
	Net.set_ready(true)
	friend.set_ready(true)
	assert_true(await _until(func() -> bool: return Net.all_ready()))
	Net.lock(true)
	assert_true(await _until(func() -> bool: return friend.locked), "the friend knows")
	friend.set_ready(false)
	await wait_seconds(0.2)
	assert_true(Net.all_ready(), "nobody backs out while the match is created")

	var late := NetSession.new()
	late.name = "Late"
	add_temp(late)
	late.set_local_slots([{ "device": "kb_ijkl", "model": 6, "name": "" }] as Array[Dictionary])
	var reasons := []
	late.connection_ended.connect(func(reason: String) -> void: reasons.append(reason))
	assert_eq(late.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return not reasons.is_empty()), "turned away")
	assert_true(reasons[0].contains("started a match"), reasons[0])
	assert_eq(Net.machines().size(), 2)

	Net.local_server.session.reopen()  # everyone back on the party screen
	assert_true(await _until(func() -> bool: return not friend.locked))
	assert_true(await _until(func() -> bool: return not Net.is_ready(Net.local_peer_id())), "everyone readies up anew")


func test_locked_party_shows_our_players_read_only() -> void:
	assert_true(await _host_with_friend())
	var screen: Control = add_temp(LobbyScene.instantiate())
	Net.lock(true)  # (the owner asks the server)
	assert_true(await _until(func() -> bool: return Net.locked))
	await get_tree().process_frame
	assert_true(screen.get_node("%PlayerList").find_children("*", "OptionButton", true, false).is_empty(),
		"nothing to edit while the match is being created")
	assert_true(screen.get_node("%AddButton").disabled)
	assert_true(screen.get_node("%ReadyButton").disabled)


func test_joining_with_a_taken_color_gets_a_free_one() -> void:
	# Online Play starts every machine with the same color.
	friend.set_local_slots([{ "device": "kb_wasd", "model": Lobby.players[0]["model"], "name": "Pal" }] as Array[Dictionary])
	assert_true(await _host_with_friend())
	assert_true(await _until(func() -> bool: return friend.party.size() == 3))
	var theirs: Dictionary = friend.party[2]
	assert_ne(theirs["model"], Lobby.NO_MODEL, "not left without a color")
	assert_ne(theirs["model"], Lobby.players[0]["model"])


func test_joining_takes_the_color_the_host_gave() -> void:
	friend.set_local_slots([{ "device": "kb_wasd", "model": 0, "name": "Hosty" }] as Array[Dictionary])
	assert_eq(friend.host(PORT), OK)
	Lobby.use_online_players()  # Green, like the host
	assert_eq(Net.join("127.0.0.1:%d" % PORT), OK)
	assert_true(await _until(func() -> bool: return Net.state == NetSession.State.JOINED and Lobby.player_count() == 2))
	await wait_seconds(0.3)
	var mine := Lobby.players.find_custom(func(slot: Dictionary) -> bool: return slot["peer"] == Net.local_peer_id())
	assert_ne(Lobby.players[mine]["model"], Lobby.NO_MODEL, "our player shows the color the host gave: %s" % [Lobby.players])
	assert_eq(Lobby.players[mine]["model"], friend.party[1]["model"], "the same on both: %s" % [friend.party])
