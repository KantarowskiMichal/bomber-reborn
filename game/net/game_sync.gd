class_name GameSync
extends Node
## Keeps an online round in step between machines (see NetSession). Added
## by the Game when it's online.
##
## On the host (which runs the game):
## - everything the arena reports (Arena.happened: bombs, explosions,
##   blocks, power-ups, deaths) goes to every client as an event,
## - a snapshot of where everyone and every bomb is, SNAPSHOT_RATE times a
##   second (fewer while nothing changes - see SNAPSHOT_REPEATS),
## - clients' inputs drive their players (Player.receive_input),
## - clients' requests (pause, resume, continue, ...) are handled by the Game,
## - a machine whose connection drops: its players are waited for (the Game
##   pauses for everyone); when it reconnects it gets them back and the
##   round as it is now; "continue without them" lets it go.
##
## On a client (which only shows the game):
## - events are shown (Arena.apply_event, or the Game for round flow),
## - snapshots move players and bombs (they glide there),
## - our own players' controls go to the host every frame: held directions
##   unreliably, frames with a button press reliably.

const SNAPSHOT_RATE := 30.0
## A snapshot just like the one before isn't sent again - but SNAPSHOT_REPEATS
## times more all the same (one may be lost), and after that every
## IDLE_SNAPSHOT_INTERVAL seconds: while nothing moves (paused, say) almost
## nothing goes out.
const SNAPSHOT_REPEATS := 3
const IDLE_SNAPSHOT_INTERVAL := 0.5

var game: Game
var session: NetSession
var is_client := false

var _arena: Arena
var _snapshot_timer := 0.0
var _last_snapshot := PackedByteArray()
var _repeats_left := 0
var _since_sent := 0.0


func setup(owner_game: Game, arena: Arena, owner_session: NetSession, client: bool) -> void:
	game = owner_game
	_arena = arena
	session = owner_session
	is_client = client


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # requests (resume) come in while paused
	if is_client:
		session.game_listener = self
	else:
		_arena.happened.connect(_on_arena_happened)
		session.input_received.connect(_on_input_received)
		session.request_received.connect(_on_request_received)
		session.machine_left.connect(_on_machine_left)
		session.machine_lost.connect(_wait_for_machine)
		session.machine_returned.connect(_on_machine_returned)
		session.in_game = true
		for peer in session.away_machines():  # still away from an earlier round
			_wait_for_machine(peer)


func _exit_tree() -> void:
	if session and session.game_listener == self:
		session.game_listener = null
	if session and not is_client:
		session.in_game = false


func _process(delta: float) -> void:
	if is_client:
		if not get_tree().paused:
			_send_inputs()
		return
	_snapshot_timer -= delta
	_since_sent += delta
	if _snapshot_timer <= 0.0:
		# (kept in step with the clock: SNAPSHOT_RATE a second, whatever the frame rate)
		_snapshot_timer = maxf(_snapshot_timer + 1.0 / SNAPSHOT_RATE, 0.0)
		_send_snapshot()


## Host: the snapshot now, unless it's just like the last one sent (see
## SNAPSHOT_REPEATS).
func _send_snapshot() -> void:
	var snapshot := make_snapshot()
	if snapshot != _last_snapshot:
		_last_snapshot = snapshot
		_repeats_left = SNAPSHOT_REPEATS
	elif _repeats_left > 0:
		_repeats_left -= 1
	elif _since_sent < IDLE_SNAPSHOT_INTERVAL:
		return
	_since_sent = 0.0
	session.send_snapshot(snapshot)


## Host: tells clients about round flow (see Game): "go", "pause", ...
func send(kind: String, data: Variant = null) -> void:
	if not is_client:
		session.send_event(kind, data)


# =============================================================================
# HOST
# =============================================================================

func _on_arena_happened(kind: String, data: Dictionary) -> void:
	session.send_event(kind, data)


## Where every player, bomb and decoy is, what the HUD shows about players,
## and sudden death's moving parts - packed tight (see SnapshotCodec).
func make_snapshot() -> PackedByteArray:
	return SnapshotCodec.pack_snapshot(game.round_seed, _arena.players, _arena.bomb_snapshot(),
		_arena.gadgets.snapshot(), game.sudden_death_snapshot())


## A client's controls for its players: {player id: PlayerInput.to_wire()}.
func _on_input_received(peer: int, data: Dictionary) -> void:
	for player_id: Variant in data:
		var player := _arena.get_player_by_id(player_id) if player_id is int else null
		if not player or player.peer != peer:
			continue  # only its own players
		var frame := PlayerInput.from_wire(data[player_id])
		if frame == null:
			continue
		for body in player.bodies():  # (clones are on the same controls)
			body.receive_input(frame)


func _on_request_received(peer: int, kind: String, data: Variant) -> void:
	game.handle_request(peer, kind, data)


## A machine left (or the others went on without it): its players are out.
func _on_machine_left(peer: int) -> void:
	game.wait_for_players(_reason(peer), [] as Array[Player], "")
	for player in game.players:
		if player.peer == peer and player.team_in_round():
			player.leave_round()


## A machine's connection dropped: everyone waits while its players are in
## the round.
func _wait_for_machine(peer: int) -> void:
	var waiting: Array[Player] = []
	var names: Array[String] = []
	for player in game.players:
		if player.peer == peer and player.team_in_round():
			waiting.append(player)
			names.append(player.get_display_name())
	if waiting.is_empty():
		return
	game.wait_for_players(_reason(peer), waiting,
		tr("%s lost connection - waiting for them to reconnect.") % ", ".join(names))


## A dropped machine is back: its players again, and the round as it is now.
func _on_machine_returned(old_peer: int, new_peer: int) -> void:
	for player in game.players:
		if player.peer == old_peer:
			player.peer = new_peer
			player.remote_input.held = Vector2.ZERO
	game.wait_for_players(_reason(old_peer), [] as Array[Player], "")
	session.send_event_to(new_peer, "round", game.round_data_for_rejoin())
	_last_snapshot = PackedByteArray()  # (the next one goes out, changed or not)


static func _reason(peer: int) -> String:
	return "connection_%d" % peer


# =============================================================================
# CLIENT
# =============================================================================

## An event from the host (see NetSession.game_listener): the round's
## flow (Game.is_round_event), or something that happened in the arena.
func on_event(kind: String, data: Variant) -> void:
	if Game.is_round_event(kind):
		game.apply_round_event(kind, data)
	elif data is Dictionary:
		_arena.apply_event(kind, data)


## A snapshot from the host (see make_snapshot): everything moves to where
## the host has it.
func on_snapshot(data: PackedByteArray) -> void:
	var snapshot := SnapshotCodec.unpack_snapshot(data)
	if snapshot.is_empty() or snapshot["round"] != game.round_seed & 0xFFFFFFFF:
		return  # a late one from the round before (snapshots and events don't wait for each other)
	SnapshotCodec.apply_players(snapshot["players"], _arena.get_player_by_id)
	_arena.apply_bomb_snapshot(snapshot["bombs"])
	game.apply_sudden_death_snapshot(snapshot["sudden_death"])
	_arena.gadgets.apply_snapshot(snapshot["decoys"])


## Our players' controls to the host.
func _send_inputs() -> void:
	var data := {}
	var pressed_something := false
	for player in game.players:
		if player.is_local() and player.team_in_round():
			var frame := player.read_device_input()
			data[player.get_player_id()] = frame.to_wire()
			pressed_something = pressed_something or frame.has_press()
	if not data.is_empty():
		session.send_input(data, pressed_something)
