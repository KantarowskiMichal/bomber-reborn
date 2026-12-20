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
##   second - to a machine on the host's own, every step (a server's tick -
##   see GameClock) - each machine its own, with only what it may not have
##   yet: what changed since the newest snapshot it said it got
##   (SnapshotWriter; nothing at all, none goes) - each stamped with the
##   time of play (SnapshotCodec.stamp),
## - clients' inputs drive their players - a command a tick, each used once
##   (Player.receive_commands, InputQueue) - and say which snapshot each got
##   last (SnapshotWriter.confirm); each machine's snapshots say which of its
##   players' commands have been used,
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
## - our own players' controls make a command each tick (the server's rate:
##   presses between ticks are kept for the next), which moves them here at
##   once (Player.predict: we don't wait for the host's answer, we check it
##   when it comes - Player.reconcile) and goes to the host: INPUT_RATE
##   times a second, each again till the host says it used it (see
##   InputCodec) - the host on this machine: every tick, right away - and
##   with them the newest snapshot we've got (paused or out of the round
##   too: that's all then).

const SNAPSHOT_RATE := 30.0
## A client sends its players' commands INPUT_RATE times a second (see
## InputCodec).
const INPUT_RATE := 30.0
## Ticks of commands made in one frame at most: a longer frame's extra time
## is let go (a stall isn't caught up in a rush).
const MAX_TICKS_A_FRAME := 4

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
## Host: which machines are on this one (peer -> bool), as found out - they
## get a snapshot every tick (a server's - see GameClock).
var _near: Dictionary = {}
## Client: the host is on this machine - our inputs go every tick, right
## away (see NetSession.is_host_on_this_machine).
var _host_near := false
## Host: the time snapshots are stamped with (see SnapshotCodec.stamp):
## seconds of play - it stops while the game is paused.
var _stamp_time := 0.0
## Client: this game's number (see _games_started).
var _game_number := 0
## Client: time into the next tick of commands, the newest command's number,
## and seconds since our inputs last went.
var _tick_time := 0.0
var _command := 0
var _since_sent := 0.0
## Client: our players' controls since the last tick (presses kept till the
## next): player id -> PlayerInput.
var _controls: Dictionary = {}
## Client: our players' commands the host hasn't said it used: player id ->
## [[number, PlayerInput], ...], oldest first.
var _unused: Dictionary = {}
## Client: the newest snapshot we've taken (its number - 0 for none), and
## whether the host's been told.
var _snapshot_got := 0
var _snapshot_told := true
## Emotes picked (see InputCodec): on a client, our players' so far - player
## id -> [count, the emote last picked]; on the host, what each player's
## machine said last - player id -> [its game number, count].
var _emote_counts: Dictionary = {}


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
		process_priority = -1  # (our players' commands, before they're shown - see Player.predict)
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


func _exit_tree() -> void:
	if session and session.game_listener == self:
		session.game_listener = null
	if session and session.sound_received.is_connected(_arena.play_from_host):
		session.sound_received.disconnect(_arena.play_from_host)
	if session and not is_client:
		session.in_game = false


func _process(delta: float) -> void:
	if is_client:
		_tick_commands(delta)
		return
	_send_snapshots(delta)


## Host: a snapshot SNAPSHOT_RATE times a second - every step (a server's
## tick) to machines on this one, right away - each machine its own (see
## SnapshotWriter), if there's anything in it.
func _send_snapshots(delta: float) -> void:
	if not (is_inside_tree() and get_tree().paused):
		_stamp_time += delta
	var machines := session.connected_machines()
	_writer.keep_only(machines)
	var near: Array[int] = []
	var far: Array[int] = []
	for peer in machines:
		if not _near.has(peer):
			_near[peer] = session.is_on_this_machine(peer)
		(near if _near[peer] else far).append(peer)
	_snapshot_timer -= delta
	var due := _snapshot_timer <= 0.0
	if due:
		# (kept in step with the clock: SNAPSHOT_RATE a second, whatever the frame rate)
		_snapshot_timer = maxf(_snapshot_timer + 1.0 / SNAPSHOT_RATE, 0.0)
	var to: Array[int] = near.duplicate()
	if due:
		to.append_array(far)
	if to.is_empty():
		return
	take_stock()
	var sent_near := false
	for peer in to:
		var snapshot := snapshot_for(peer)
		if not snapshot.is_empty():
			session.send_snapshot(SnapshotCodec.stamp(snapshot, _stamp_time), [peer])
			sent_near = sent_near or _near[peer]
	if sent_near:
		session.flush()  # (they can have it this frame)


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


## Notes where every player, bomb and decoy is, what the HUD shows about
## players, and sudden death's moving parts - packed tight (see
## SnapshotCodec) - for this tick's snapshots (snapshot_for).
func take_stock() -> void:
	_writer.take_stock(game.round_seed, _stamp_time, _arena.players, _arena.bomb_snapshot(),
		_arena.gadgets.snapshot(), game.sudden_death_snapshot())


## The snapshot for `peer` now (see take_stock): what it may not have, and
## which of its players' commands have been used - empty if there's nothing
## (see SnapshotWriter).
func snapshot_for(peer: int) -> PackedByteArray:
	return _writer.snapshot_for(peer, _used_commands_of(peer))


## `peer`'s players' newest commands used (see SnapshotCodec.pack_inputs):
## {id: [number, velocity on ice - INF elsewhere]}.
func _used_commands_of(peer: int) -> Dictionary:
	var used := {}
	for player in game.players:
		if player.peer == peer and player.remote_input.used >= 0:
			used[player.get_player_id()] = [player.remote_input.used,
				player.velocity if player.is_on_ice() else Vector2.INF]
	return used


## A client's commands for its players (see InputCodec) - each waits its
## turn (see InputQueue); an emote picked shows - and the newest snapshot it
## got.
func _on_input_received(peer: int, data: PackedByteArray) -> void:
	_writer.confirm(peer, InputCodec.snapshot_of(data))
	var game_number := InputCodec.game_of(data)
	for entry in InputCodec.unpack(data):
		var player := _arena.get_player_by_id(entry[0])
		if not player or player.peer != peer:
			continue  # only its own players
		var last: Array = _emote_counts.get(entry[0], [])
		if last.is_empty() or last[0] != game_number:
			last = [game_number, 0]  # a game of theirs we hadn't heard from: it counts from 0, its commands too
			for body in player.bodies():
				body.remote_input.reset()
		_emote_counts[entry[0]] = [game_number, entry[1]]
		var emoted: bool = InputCodec.presses_since(entry[1], last[1]) > 0 and entry[2] < Emotes.COUNT
		for body in player.bodies():  # (clones are on the same controls)
			body.receive_commands(entry[3], entry[2] if emoted else -1)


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
			player.remote_input.reset()
	game.wait_for_players(_reason(old_peer), [] as Array[Player], "")
	session.send_event_to(new_peer, "round", game.round_data_for_rejoin())
	# (a machine new to the writer: its first snapshot has everything)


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


## A snapshot from the host (see snapshot_for): what's in it moves to where
## the host has it (the rest hasn't changed). The host's told we got it.
func on_snapshot(data: PackedByteArray) -> void:
	var snapshot := SnapshotCodec.unpack(SnapshotCodec.unstamped(data))
	if snapshot.is_empty() or snapshot["round"] != game.round_seed & 0xFFFFFFFF:
		return  # a late one from the round before (snapshots and events don't wait for each other)
	_snapshot_got = snapshot["number"]
	_snapshot_told = false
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
	for id: int in snapshot["inputs"]:
		var used: int = snapshot["inputs"][id][0]
		var unused: Array = _unused.get(id, [])
		while not unused.is_empty() and not InputQueue.is_after(unused[0][0], used):
			unused.pop_front()  # (no need to send them again)
		var player := _arena.get_player_by_id(id)
		if player and player.predicted:
			player.reconcile(used, snapshot["inputs"][id][1])


## Our players' controls, read every frame (no press is missed) and made
## into a command each tick (the server's rate): it moves them here at once
## (see Player.predict) and goes to the host with those it hasn't said it
## used (INPUT_RATE times a second - the host on this machine: every tick,
## right away) - and with them the newest snapshot we've got, which goes as
## soon as it can too. Paused, or with none of our players in the round,
## that's all that goes.
func _tick_commands(delta: float) -> void:
	var players: Array[Player] = []
	for player in game.players:
		if player.is_local() and player.team_in_round():
			players.append(player)
		else:
			player.predicted = false
	for id: int in _unused.keys():
		if not players.any(func(player: Player) -> bool: return player.get_player_id() == id):
			_unused.erase(id)
			_controls.erase(id)
	if get_tree().paused:
		players.clear()  # (no ticks: nothing moves, nothing's sent but the snapshot we've got)
	for player in players:
		_read_controls(player)
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ticks := 0
	if players.is_empty():
		_tick_time = 0.0
	else:
		_tick_time += delta
		ticks = mini(floori(_tick_time / tick), MAX_TICKS_A_FRAME)
		_tick_time = clampf(_tick_time - ticks * tick, 0.0, tick)
	for i in ticks:
		_command = (_command + 1) & 0xFFFF
		for player in players:
			var id := player.get_player_id()
			var command: PlayerInput = _controls[id].take()
			var unused: Array = _unused.get_or_add(id, [])
			unused.append([_command, command])
			if unused.size() > InputCodec.MAX_COMMANDS:
				unused.pop_front()
			player.predicted = player.can_be_predicted()
			if player.predicted:
				player.predict(_command, command.held)
	_arena.tick_fraction = _tick_time / tick
	_since_sent += delta
	var due := ticks > 0 and (_host_near or _since_sent >= 1.0 / INPUT_RATE - 0.001)
	if not due and (not players.is_empty() or _snapshot_told):
		return
	var entries: Array = []
	for player in players:
		var id := player.get_player_id()
		var emotes: Array = _emote_counts.get(id, [0, 0])
		var commands: Array = []
		for entry: Array in _unused.get(id, []):
			commands.append(entry[1])
		entries.append([id, emotes[0], emotes[1], _command, commands])
	_since_sent = 0.0
	_snapshot_told = true
	session.send_input(InputCodec.pack(_game_number, _snapshot_got, entries))
	if _host_near:
		session.flush()  # (in time for the server's next tick)


## Client: `player`'s controls this frame, kept for the next tick (presses
## till then - see PlayerInput.add); an emote picked is counted.
func _read_controls(player: Player) -> void:
	var frame := player.read_device_input()
	var id := player.get_player_id()
	(_controls.get_or_add(id, PlayerInput.new()) as PlayerInput).add(frame)
	if frame.emote >= 0:
		var counts: Array = _emote_counts.get_or_add(id, [0, 0])
		counts[0] = (counts[0] + 1) & 0xFF
		counts[1] = frame.emote
