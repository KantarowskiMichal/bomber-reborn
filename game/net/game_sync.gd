class_name GameSync
extends Node
## Keeps an online round in step between machines (see NetSession). Added
## by the Game when it's online.
##
## On the host (which runs the game):
## - everything the arena reports (Arena.happened: bombs, explosions,
##   blocks, power-ups, deaths) goes to every client as an event,
## - a snapshot of where everyone and every bomb is, SNAPSHOT_RATE times a
##   second,
## - clients' inputs drive their players (Player.remote_*),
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

var game: Game
var session: NetSession
var is_client := false

var _arena: Arena
var _snapshot_timer := 0.0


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
	if _snapshot_timer <= 0.0:
		_snapshot_timer = 1.0 / SNAPSHOT_RATE
		session.send_snapshot(make_snapshot())


## Host: tells clients about round flow (see Game): "go", "pause", ...
func send(kind: String, data: Variant = null) -> void:
	if not is_client:
		session.send_event(kind, data)


# =============================================================================
# HOST
# =============================================================================

func _on_arena_happened(kind: String, data: Dictionary) -> void:
	session.send_event(kind, data)


## Where every player and bomb is, and what the HUD shows about players.
func make_snapshot() -> Dictionary:
	var players := {}
	for player in _arena.players:
		if not is_instance_valid(player):
			continue
		players[player.get_player_id()] = [
			player.position, player.grid_pos, player.facing_direction, player.curses,
			player.max_bombs, player.bomb_range, player._bomb_reloads, 0.0,  # (was the curse's time)
			player._move_timer, player._last_move_cooldown, player.has_kick, player.has_throw,
			player.poison, player.speed_boost_time, player.blessings, player.items.snapshot(), player.invulnerable_time,
			player.has_radar, player.emote_serial, player.emote_index,
			[player.has_pierce, player.has_superbomb, player.has_max_fire], player.lives,
			[player.daze_build, player.daze_time],
		]
	return { "players": players, "bombs": _arena.bomb_snapshot(), "sudden_death": game.sudden_death_snapshot(),
		"decoys": _arena.gadgets.snapshot() }


## A client's controls for its players: {player id: [held, pressed, bomb,
## interact, emote]}.
func _on_input_received(peer: int, data: Dictionary) -> void:
	for player_id: Variant in data:
		var player := _arena.get_player_by_id(int(player_id))
		if not player or player.peer != peer:
			continue  # only its own players
		var input: Array = data[player_id]
		for body in player.bodies():  # (clones are on the same controls)
			body.remote_held = (input[0] as Vector2).limit_length(1.0)
			if input[1] != Vector2i.ZERO:
				body.remote_pressed = input[1]
			if input[2]:
				body.remote_bomb = true
			if input.size() > 3 and input[3]:
				body.remote_interact = true
			if input.size() > 4 and int(input[4]) >= 0:
				body.emote(int(input[4]))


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
			player.remote_held = Vector2.ZERO
	game.wait_for_players(_reason(old_peer), [] as Array[Player], "")
	session.send_event_to(new_peer, "round", game.round_data_for_rejoin())


static func _reason(peer: int) -> String:
	return "connection_%d" % peer


# =============================================================================
# CLIENT
# =============================================================================

## An event from the host (see NetSession.game_listener).
func on_event(kind: String, data: Variant) -> void:
	match kind:
		"bomb", "explosion", "bomb_fell", "block", "powerup", "powerup_gone", "powerup_knock", "powerup_magnet", \
				"bomb_defused", "death", "respawn", "force_field", "player_launch", "airdrop", "clone", "corpse_hit", "void", "teleport", \
				"gas", "gas_back", "storm", "bridge_crack", "bridge", "spawner", "button", "channel", "gate", "vent", "vent_puff", "vent_gone", "launch", "void_blast", "mine", "mine_gone", "decoy", \
				"decoy_gone", "smoke", "shockwave", "swap", "curse_grenade", "orbital", "item_missile", "portal", "portal_gone":
			_arena.apply_event(kind, data)
		_:
			game.apply_round_event(kind, data)


func on_snapshot(data: Dictionary) -> void:
	var players: Dictionary = data.get("players", {})
	for player_id: Variant in players:
		var player := _arena.get_player_by_id(int(player_id))
		if player and player.is_respawning and (players[player_id] as Array).size() > 21:
			player.lives = players[player_id][21]
		if not player or not player.is_alive:
			continue
		var state: Array = players[player_id]
		player.target_position = state[0]
		player.grid_pos = state[1]
		player.facing_direction = state[2]
		player.curses = (state[3] as Dictionary).duplicate()
		player.max_bombs = state[4]
		player.bomb_range = state[5]
		player._bomb_reloads.assign(state[6])
		player._move_timer = state[8]
		player._last_move_cooldown = state[9]
		player.has_kick = state[10]
		player.has_throw = state[11]
		player.poison = state[12]
		player.speed_boost_time = state[13]
		player.blessings = (state[14] as Dictionary).duplicate()
		player.items.apply_snapshot(state[15])
		player.invulnerable_time = state[16]
		player.has_radar = state[17]
		if state.size() > 19 and state[18] != player.emote_serial:
			player.emote_serial = state[18]
			player.emote_index = state[19]
			player.show_emote(player.emote_index)
		if state.size() > 20:
			var fire: Array = state[20]
			player.has_pierce = fire[0]
			player.has_superbomb = fire[1]
			player.has_max_fire = fire[2]
		if state.size() > 21:
			player.lives = state[21]
		if state.size() > 22:
			player.daze_build = state[22][0]
			player.daze_time = state[22][1]
	_arena.apply_bomb_snapshot(data.get("bombs", {}))
	game.apply_sudden_death_snapshot(data.get("sudden_death", {}))
	_arena.gadgets.apply_snapshot(data.get("decoys", {}))


## Our players' controls to the host.
func _send_inputs() -> void:
	var data := {}
	var pressed_something := false
	for player in game.players:
		if player.is_local() and player.team_in_round():
			var input := player.read_raw_input()
			data[player.get_player_id()] = input
			pressed_something = pressed_something or input[1] != Vector2i.ZERO or input[2] or input[3] or input[4] >= 0
	if not data.is_empty():
		session.send_input(data, pressed_something)
