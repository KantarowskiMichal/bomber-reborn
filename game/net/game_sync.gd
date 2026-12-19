class_name GameSync
extends Node
## Keeps an online round in step between machines (see NetSession). Added
## by the Game when it's online.
##
## On the host (which runs the game):
## - everything the arena reports (Arena.happened: bombs, explosions,
##   blocks, power-ups, deaths) goes to every client as an event, and the
##   sounds it plays that clients wouldn't come to by themselves
##   (Arena.sound_played),
## - a snapshot of where everyone and every bomb is, SNAPSHOT_RATE times a
##   second (fewer while nothing changes - see SNAPSHOT_REPEATS) - to a
##   machine on the host's own, every step (a server's tick - see GameClock),
##   - each stamped with the time of play (SnapshotCodec.stamp), and with
##   only what changed lately in it (SnapshotWriter) - but a full one every
##   FULL_SNAPSHOT_INTERVAL, for what a client missed,
## - clients' inputs drive their players (Player.receive_input),
## - clients' requests (pause, resume, continue, ...) are handled by the Game,
## - a machine whose connection drops: its players are waited for (the Game
##   pauses for everyone); when it reconnects it gets them back and the
##   round as it is now; "continue without them" lets it go.
##
## On a client (which only shows the game):
## - events are shown (Arena.apply_event, or the Game for round flow) -
##   with their sounds (see Arena.play_sound_everywhere); the host's other
##   sounds are played as they come (Arena.play_from_host),
## - snapshots move players, bombs and decoys (see ReplicaMotion: they glide
##   there - or, the host on this machine, follow its clock, ReplicaClock);
##   what isn't in one stays as it was,
## - our own players' controls go to the host as they change, with their
##   presses counted (see INPUT_RATE, InputCodec) - the host on this machine:
##   at once, every frame if need be.

const SNAPSHOT_RATE := 30.0
## A snapshot just like the one before goes SNAPSHOT_REPEATS times more, then
## every IDLE_SNAPSHOT_INTERVAL seconds (see SendPacer).
const SNAPSHOT_REPEATS := 3
const IDLE_SNAPSHOT_INTERVAL := 0.5
## Seconds between full snapshots (see SnapshotWriter) to the same machines -
## the next one sent after that long is one.
const FULL_SNAPSHOT_INTERVAL := 1.0
## A client sends its players' controls as they change, at most INPUT_RATE
## times a second: each change INPUT_REPEATS times more, and the same again
## every IDLE_INPUT_INTERVAL seconds (see SendPacer, InputCodec).
const INPUT_RATE := 60.0
const INPUT_REPEATS := 2
const IDLE_INPUT_INTERVAL := 0.25

## Client: numbers each GameSync (each round, and each time back after a
## dropped connection), so the host can tell this game's press counts from
## the last one's (see InputCodec).
static var _games_started := 0

var game: Game
var session: NetSession
var is_client := false

var _arena: Arena
var _snapshot_timer := 0.0
var _writer := SnapshotWriter.new()
## Host: the machines far away, and those on this one (see
## NetSession.is_on_this_machine), which get one every tick (a server's - see
## GameClock).
var _far_machines := Audience.new()
var _near_machines := Audience.new()
## Host: which machines are on this one (peer -> bool), as found out.
var _near: Dictionary = {}
## Client: the host is on this machine - our inputs go as they change, every
## frame if need be, right away (see NetSession.is_host_on_this_machine).
var _host_near := false
## Host: the time snapshots are stamped with (see SnapshotCodec.stamp):
## seconds of play - it stops while the game is paused.
var _stamp_time := 0.0
var _input_timer := 0.0
var _input_pacer := SendPacer.new(INPUT_REPEATS, IDLE_INPUT_INTERVAL)
## Client: this game's number (see _games_started).
var _game_number := 0
## Presses counted (see InputCodec): on a client, our players' so far -
## player id -> [bombs, interacts, emotes, the emote last picked]; on the
## host, what each player's machine said last - player id -> [its game
## number, bombs, interacts, emotes].
var _press_counts: Dictionary = {}


func setup(owner_game: Game, arena: Arena, owner_session: NetSession, client: bool) -> void:
	game = owner_game
	_arena = arena
	session = owner_session
	is_client = client
	if client:
		_games_started += 1
		_game_number = _games_started & 0xFF


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # requests (resume) come in while paused
	if is_client:
		session.game_listener = self
		session.sound_received.connect(_arena.play_from_host)
		_host_near = session.is_host_on_this_machine()
		_arena.replica_clock = ReplicaClock.new() if _host_near else null
	else:
		_arena.happened.connect(_on_arena_happened)
		_arena.sound_played.connect(_on_sound_played)
		session.input_received.connect(_on_input_received)
		session.request_received.connect(_on_request_received)
		session.machine_left.connect(_on_machine_left)
		session.machine_lost.connect(_wait_for_machine)
		session.machine_returned.connect(_on_machine_returned)
		session.in_game = true
		for peer in session.away_machines():  # still away from an earlier round
			_wait_for_machine(peer)


## Host: machines that get the same snapshots - when to send them one (see
## SendPacer), and how long since their last full one.
class Audience:
	var pacer := SendPacer.new(SNAPSHOT_REPEATS, IDLE_SNAPSHOT_INTERVAL)
	var since_full := INF

	## Their next one goes, changed or not, and full.
	func send_next_full() -> void:
		pacer.send_next()
		since_full = INF


func _exit_tree() -> void:
	if session and session.game_listener == self:
		session.game_listener = null
	if session and session.sound_received.is_connected(_arena.play_from_host):
		session.sound_received.disconnect(_arena.play_from_host)
	if session and not is_client:
		session.in_game = false


func _process(delta: float) -> void:
	if is_client:
		if not get_tree().paused:
			_send_inputs(delta)
		return
	_send_snapshots(delta)


## Host: a snapshot SNAPSHOT_RATE times a second - every step (a server's
## tick) to machines on this one, right away - each as SendPacer says.
func _send_snapshots(delta: float) -> void:
	if not (is_inside_tree() and get_tree().paused):
		_stamp_time += delta
	var near: Array[int] = []
	var far: Array[int] = []
	for peer in session.connected_machines():
		if not _near.has(peer):
			_near[peer] = session.is_on_this_machine(peer)
		(near if _near[peer] else far).append(peer)
	_snapshot_timer -= delta
	for audience: Audience in [_far_machines, _near_machines]:
		audience.pacer.advance(delta)
		audience.since_full += delta
	var snapshot := PackedByteArray()
	if not near.is_empty():
		snapshot = make_snapshot()
		if _offer(_near_machines, near, snapshot):
			session.flush()  # (they can have it this frame)
	if _snapshot_timer <= 0.0:
		# (kept in step with the clock: SNAPSHOT_RATE a second, whatever the frame rate)
		_snapshot_timer = maxf(_snapshot_timer + 1.0 / SNAPSHOT_RATE, 0.0)
		if far.is_empty() and not near.is_empty():
			return
		if snapshot.is_empty():
			snapshot = make_snapshot()
		_offer(_far_machines, far, snapshot)


## Host: sends `snapshot` to `peers` if their pacer says so - a full one
## instead, if it's time (FULL_SNAPSHOT_INTERVAL). True if it went.
func _offer(audience: Audience, peers: Array[int], snapshot: PackedByteArray) -> bool:
	if not audience.pacer.should_send(snapshot):
		return false
	if audience.since_full >= FULL_SNAPSHOT_INTERVAL:
		audience.since_full = 0.0
		snapshot = make_snapshot(true)
	session.send_snapshot(SnapshotCodec.stamp(snapshot, _stamp_time), peers)
	return true


## Host: tells clients about round flow (see Game): "go", "pause", ...
func send(kind: String, data: Variant = null) -> void:
	if not is_client:
		session.send_event(kind, data)


# =============================================================================
# HOST
# =============================================================================

func _on_arena_happened(kind: String, data: Dictionary) -> void:
	session.send_arena_event(kind, data)


func _on_sound_played(sound: StringName, extra_db: float, pitch: float) -> void:
	session.send_sound(sound, extra_db, pitch)


## Where every player, bomb and decoy is, what the HUD shows about players,
## and sudden death's moving parts - packed tight (see SnapshotCodec), and
## only what changed lately unless it's `full` (see SnapshotWriter).
func make_snapshot(full := false) -> PackedByteArray:
	return _writer.pack(game.round_seed, _stamp_time, _arena.players, _arena.bomb_snapshot(),
		_arena.gadgets.snapshot(), game.sudden_death_snapshot(), full)


## A client's controls for its players (see InputCodec): each held direction
## as it is, and a press for each count that went up since its last.
func _on_input_received(peer: int, data: PackedByteArray) -> void:
	var game_number := InputCodec.game_of(data)
	for entry in InputCodec.unpack(data):
		var player := _arena.get_player_by_id(entry[0])
		if not player or player.peer != peer:
			continue  # only its own players
		var last: Array = _press_counts.get(entry[0], [])
		if last.is_empty() or last[0] != game_number:
			last = [game_number, 0, 0, 0]  # a game of theirs we hadn't heard from: it counts from 0
		_press_counts[entry[0]] = [game_number, entry[2], entry[3], entry[4]]
		var emoted: bool = InputCodec.presses_since(entry[4], last[3]) > 0 and entry[5] < Emotes.COUNT
		var frame := PlayerInput.new(entry[1], InputCodec.presses_since(entry[2], last[1]) > 0,
			InputCodec.presses_since(entry[3], last[2]) > 0, entry[5] if emoted else -1)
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
	_far_machines.send_next_full()
	_near_machines.send_next_full()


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


## A snapshot from the host (see make_snapshot): what's in it moves to where
## the host has it (the rest hasn't changed).
func on_snapshot(data: PackedByteArray) -> void:
	var snapshot := SnapshotCodec.unpack(SnapshotCodec.unstamped(data))
	if snapshot.is_empty() or snapshot["round"] != game.round_seed & 0xFFFFFFFF:
		return  # a late one from the round before (snapshots and events don't wait for each other)
	var time := SnapshotCodec.time_of(data)
	if _arena.replica_clock:
		_arena.replica_clock.received(time)
	for record: Array in snapshot["players"]:
		var player := _arena.get_player_by_id(record[0])
		if player:
			SnapshotCodec.apply_record(player, record, time)
	_arena.apply_bomb_snapshot(snapshot["bombs"])
	game.apply_sudden_death_snapshot(snapshot["sudden_death"])
	_arena.gadgets.apply_snapshot(snapshot["decoys"])


## Our players' controls to the host: read every frame (no press is
## missed), sent as they change (see INPUT_RATE).
func _send_inputs(delta: float) -> void:
	var controls: Array[Array] = []
	for player in game.players:
		if player.is_local() and player.team_in_round():
			controls.append(_controls_of(player))
	_input_timer -= delta
	_input_pacer.advance(delta)
	if controls.is_empty() or _input_timer > 0.0:
		return
	var message := InputCodec.pack(_game_number, controls)
	if _input_pacer.should_send(message):
		_input_timer = 0.0 if _host_near else 1.0 / INPUT_RATE
		session.send_input(message)
		if _host_near:
			session.flush()  # (in time for the server's next tick)


## Client: what we tell the host of `player` (see InputCodec): their controls
## now, with this frame's presses counted.
func _controls_of(player: Player) -> Array:
	var frame := player.read_device_input()
	var id := player.get_player_id()
	var counts: Array = _press_counts.get_or_add(id, [0, 0, 0, 0])
	if frame.bomb:
		counts[0] = (counts[0] + 1) & 0xFF
	if frame.interact:
		counts[1] = (counts[1] + 1) & 0xFF
	if frame.emote >= 0:
		counts[2] = (counts[2] + 1) & 0xFF
		counts[3] = frame.emote
	return [id, frame.held] + counts
