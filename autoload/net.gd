extends NetSession
## The game's network session (see NetSession). Autoloaded as "Net".
##
## Game code asks Net instead of assuming the game is local:
##   Net.is_host()        - should this machine decide this? (offline; online
##                          the party's server does - see GameServer)
##   Net.is_owner()       - may this machine run the party (create the match...)?
##   Net.local_peer_id()  - which machine is this? (players belong to one,
##                          see Lobby party slots and Player.peer)
##   Net.is_online()      - hosting or in a party?
##
## Keeps the Lobby in step with the party: this machine's players (edited on
## the Players screen) are shared with the party, and online Lobby.players is
## the whole party - everyone's players. Leaving goes back to just ours.
##
## Hosting runs the party's GameServer here (local_server), and joins it as
## its owner - from then on this machine plays like every other.

## Set while copying the party into the Lobby, so that doesn't count as an edit.
var _applying_party := false
## Client: the round the host started, until the Game takes it.
var _pending_round: Dictionary = {}
## Client: our own match rules, while the host's are in use.
var _own_match_settings: Dictionary = {}
## Hosting: the party's server, here (see host).
var local_server: GameServer = null
## One we stopped, still saying goodbye (it holds the port until it's done).
var _closing_server: GameServer = null


func _ready() -> void:
	super._ready()
	party_changed.connect(_on_party_changed)
	state_changed.connect(_on_state_changed)
	connection_ended.connect(_on_connection_ended)
	round_received.connect(_on_round_received)
	party_screen_requested.connect(_on_party_screen_requested)
	sound_received.connect(func(sound: StringName, extra_db: float, pitch: float) -> void:
		Audio.play_from_host(sound, extra_db, pitch))
	# The Lobby autoload comes after this one.
	_watch_lobby.call_deferred()


## Hosts a party on `port`: runs its GameServer here and joins it like
## everyone else, as the room's owner. Hosting or joining shares our players
## as they are now.
func host(port: int = DEFAULT_PORT) -> Error:
	var err := join("127.0.0.1:%d" % port)  # (leaves first - a server of ours stops)
	if err != OK:
		return err
	_stop_server(true)  # (one still closing lets go of the port now)
	var server := GameServer.new()
	server.name = "GameServer"
	get_tree().root.add_child(server)
	err = server.start(port, token)
	if err != OK:
		server.free()
		leave()
		return err
	local_server = server
	hosted_port = port
	return OK


## True while the party's server runs on this machine (see host).
func is_hosting() -> bool:
	return state == State.HOSTING or local_server != null


## Leaves the party - hosting, it closes for everyone.
func leave() -> void:
	super.leave()
	_stop_server(false)


func leave_now() -> void:
	_stop_server(true)  # (the port is free at once)
	super.leave_now()


func _stop_server(now: bool) -> void:
	if local_server:
		local_server.stop(now)
		_closing_server = null if now else local_server
		local_server = null
	elif now and is_instance_valid(_closing_server):
		_closing_server.stop(true)
		_closing_server = null


## The room's owner: asks the party's server to start the match (see
## GameServer) - our match settings with it, and our custom levels.
func start_match(levels: Array[String], wins: int, shuffle: bool) -> void:
	var custom := {}
	for path in levels:
		if not path.begins_with("res://"):
			custom[path] = FileAccess.get_file_as_string(path)
	send_request("start_match", { "levels": levels, "wins": wins, "shuffle": shuffle,
		"level_rules": GameSettings.match_level_rules, "settings": Game.changed_match_settings(), "custom": custom })


func join(address: String) -> Error:
	_watch_lobby()
	return super.join(address)


## Starts following the Lobby (once), and takes its players now.
func _watch_lobby() -> void:
	if not Lobby.changed.is_connected(_on_lobby_changed):
		Lobby.changed.connect(_on_lobby_changed)
	_on_lobby_changed()


## Our players changed on the Players screen: share them.
func _on_lobby_changed() -> void:
	if _applying_party or state == State.CONNECTING:
		return
	var mine: Array[Dictionary] = []
	for i in Lobby.players.size():
		if Lobby.is_local(i):
			mine.append(Lobby.players[i])
	set_local_slots(mine)


## Online, the Lobby shows the whole party.
func _on_party_changed() -> void:
	if not is_online():
		return
	_copy_party_to_lobby()


## Lost the connection (or was turned away) while in the party or a game:
## back to the Online screen, which says why.
func _on_connection_ended(reason: String) -> void:
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path != SceneRouter.ONLINE:
		SceneRouter.goto_online(reason)


## Left the party: back to just our players (and our own match rules).
func _on_state_changed() -> void:
	if state == State.OFFLINE or state == State.JOINED:
		_copy_party_to_lobby()
	if state == State.OFFLINE:
		_restore_own_match_settings()
		MatchState.end()  # a match in the party ends with it


# =============================================================================
# ROUNDS (client)
# =============================================================================

## The host started a round: play by its rules (the defaults, but for those
## it sent), and load it - unless our copy of its level isn't the host's:
## then we ask for the whole round (see Game.round_level).
func _on_round_received(data: Dictionary) -> void:
	if Game.round_level(data) == null:
		Log.warn("Net", "Our %s isn't the host's - asking for it whole" % data.get("level_path"))
		send_request("whole_round")
		return
	if local_server == null:  # (ours plays by our settings already)
		_play_by_host_rules(data.get("settings", {}))
	_pending_round = data
	SceneRouter.goto_online_round()


## The match settings the host sent, and the defaults for the rest (see
## Game.use_match_settings). Ours come back after the game
## (_restore_own_match_settings).
func _play_by_host_rules(settings: Dictionary) -> void:
	if _own_match_settings.is_empty():
		for key in SettingsCatalog.keys(SettingsCatalog.MATCH):
			_own_match_settings[key] = GameSettings.get(key)
	Game.use_match_settings(settings)


func has_pending_round() -> bool:
	return not _pending_round.is_empty()


## The round to show (the Game takes it when it loads).
func take_pending_round() -> Dictionary:
	var data := _pending_round
	_pending_round = {}
	return data


func _on_party_screen_requested() -> void:
	MatchState.end()
	SceneRouter.goto_lobby()


func _restore_own_match_settings() -> void:
	for key: String in _own_match_settings:
		GameSettings.set(key, _own_match_settings[key])
	_own_match_settings.clear()


## The Lobby becomes the party: other machines' players as the host sent
## them, and ours as we have them (so an echo of an older edit - a name
## half typed - never overwrites a newer one), where the host put them. One
## of our colors taken by another machine becomes the one the host gave us
## instead (and is ours from now on) - or "not selected" if it gave none.
## Only redraws if something changed.
func _copy_party_to_lobby() -> void:
	var me := local_peer_id()
	var mine: Array[Dictionary] = []
	for slot in _local_slots:
		var entry := slot.duplicate()
		entry["peer"] = me
		mine.append(entry)
	var result: Array[Dictionary] = []
	var placed := false
	for slot in party:
		if slot["peer"] != me:
			result.append(slot.duplicate())
		elif not placed:
			result.append_array(mine)
			placed = true
	if not placed:
		result.append_array(mine)
	var given := party.filter(func(slot: Dictionary) -> bool: return slot["peer"] == me)
	for i in mine.size():
		var entry := mine[i]
		var model: int = entry["model"]
		if model != Lobby.NO_MODEL and result.any(func(other: Dictionary) -> bool:
				return other["peer"] != me and other["model"] == model):
			if i >= given.size():
				continue  # the host hasn't placed us yet (this is an old party)
			var instead: int = given[i]["model"]
			var free := instead != model and instead != Lobby.NO_MODEL \
				and not result.any(func(other: Dictionary) -> bool:
					return other["peer"] != me and other["model"] == instead)
			entry["model"] = instead if free else Lobby.NO_MODEL
			if free:
				_local_slots[i]["model"] = instead  # the host's pick is ours now
	if result == Lobby.players:
		return
	_applying_party = true
	Lobby.players = result
	Lobby.changed.emit()
	_applying_party = false
