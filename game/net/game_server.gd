class_name GameServer
extends Node
## The server of an online party: the machines in it (its session), the
## match and its rounds. It talks to every machine only through messages,
## plays nobody itself and shows nothing: each round is a Game nobody
## watches (Game.is_server), in a world of its own (so its physics don't
## meet a Game shown on this machine), on a fixed tick (GameClock) - each
## tick, the inputs that came since, then the game's step.
##
## Hosting runs one in the host's own game (see Net.host), and the host
## then joins it like everyone else. The same runs on a machine of its own
## (ServerMain, --server).
##
## The room's owner (NetSession.owner_peer) runs the party: it locks it
## while creating the match (NetSession handles that), starts the match,
## and takes everyone back to the lobby (the Game handles that):
##   "start_match" { levels, wins, shuffle, level_rules, settings, custom }
## where settings are the match settings off their defaults (see
## Game.changed_match_settings) and custom the levels that aren't the
## game's own: { path: the level file's text }.

const GameScene := preload("res://game/game.tscn")
## Where custom levels sent by the owner are kept, if this machine doesn't
## have them (see _match_levels).
const SENT_LEVELS_DIR := "user://sent_levels"

var session: NetSession
## The round being played, if any.
var game: Game
## The world's clock - a tick a physics frame.
var clock: GameClock
var _world: SubViewport


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # requests come in while paused
	_world = SubViewport.new()
	_world.name = "World"  # (a SubViewport has a World2D of its own)
	_world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_world.gui_disable_input = true
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	clock = GameClock.new(_world)
	session = NetSession.new()
	session.name = "Session"
	add_child(session)


func _exit_tree() -> void:
	clock.stop()


func _physics_process(delta: float) -> void:
	session.poll()  # (inputs that came since this frame began, in time for this tick)
	clock.step(delta)


## Opens the party on `port`. `owner_token`: the machine that owns the room
## (the host's own) - "" for the first to join.
func start(port: int, owner_token := "") -> Error:
	var err := session.host(port)
	if err != OK:
		return err
	session.owner_token = owner_token
	session.request_received.connect(_on_request_received)
	session.machine_left.connect(func(_peer: int) -> void: _when_everyone_left.call_deferred())
	return OK


## Closes the party (everyone is told) and goes. `now`: hangs up at once,
## without waiting for the goodbyes to go out (the port is free right away).
func stop(now := false) -> void:
	_end_round()
	if now:
		session.leave_now()
		queue_free()
		return
	session.leave()
	# (a moment for the goodbyes to go out - see NetSession.leave)
	get_tree().create_timer(NetSession.KICK_DELAY * 2, true, false, true).timeout.connect(queue_free)


func _on_request_received(peer: int, kind: String, data: Variant) -> void:
	if kind == "start_match" and peer == session.owner_peer and game == null and data is Dictionary:
		_start_match(data)


func _start_match(request: Dictionary) -> void:
	var levels := _match_levels(request)
	if levels.is_empty() or session.party.size() < Lobby.MIN_PLAYERS:
		return
	Game.use_match_settings(request.get("settings", {}))
	GameSettings.match_level_rules = request.get("level_rules", true) == true
	MatchState.start(levels, clampi(int(request.get("wins", 1)), 1, 99), request.get("shuffle", false) == true)
	session.lock(true)
	_start_round()


## Everyone left (a server of its own keeps going for the next party): the
## match is over.
func _when_everyone_left() -> void:
	if session.connected_machines().is_empty() and session.away_machines().is_empty():
		_end_round()
		MatchState.end()
		session.reopen()


## The match's levels (paths): the game's own as they are; a custom one as
## it is here if it's the same as the owner's, else as the owner sent it
## (kept in SENT_LEVELS_DIR). Ones that can't be read are left out.
func _match_levels(request: Dictionary) -> Array[String]:
	var levels: Array[String] = []
	var custom: Variant = request.get("custom", {})
	var paths: Variant = request.get("levels", [])
	if not paths is Array or not custom is Dictionary:
		return levels
	for path: Variant in paths:
		if not path is String:
			continue
		if not custom.has(path):
			if (path as String).begins_with("res://") and LevelData.load_file(path):
				levels.append(path)
			continue
		var text := str(custom[path])
		if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == text:
			levels.append(path)
			continue
		if LevelData.from_json(text) == null:
			continue
		LevelLibrary.ensure_user_dir(SENT_LEVELS_DIR)
		var kept := LevelLibrary.user_level_path("%d_%s" % [levels.size(), path.get_file().get_basename()],
			SENT_LEVELS_DIR)
		var file := FileAccess.open(kept, FileAccess.WRITE)
		if file:
			file.store_string(text)
			file.close()
			levels.append(kept)
	return levels


## The match's next round (or the first): a Game nobody watches, which tells
## every machine about it.
func _start_round() -> void:
	_end_round()
	game = GameScene.instantiate()
	game.session = session
	game.is_server = true
	game.round_closed.connect(func(next: StringName) -> void: _after_round.call_deferred(next))
	_world.add_child(game)


func _end_round() -> void:
	if is_instance_valid(game):
		game.free()
	game = null


## The round is over (see Game.round_closed): the next one - or back to the
## lobby, where the owner creates the next match.
func _after_round(next: StringName) -> void:
	if next == &"party":
		_end_round()
	else:
		_start_round()
