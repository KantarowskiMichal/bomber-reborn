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
		# (kept in step with the clock: SNAPSHOT_RATE a second, whatever the frame rate)
		_snapshot_timer = maxf(_snapshot_timer + 1.0 / SNAPSHOT_RATE, 0.0)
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


## Where every player and bomb is, and what the HUD shows about players -
## packed tight (see pack_players, pack_bombs): sent unreliably, a snapshot
## should fit in one network packet (~1400 bytes) - one split in several is
## lost whenever any piece of it is.
func make_snapshot() -> Dictionary:
	return { "round": game.round_seed, "players": pack_players(_arena.players),
		"bombs": pack_bombs(_arena.bomb_snapshot()), "sudden_death": game.sudden_death_snapshot(),
		"decoys": _arena.gadgets.snapshot() }


## The yes/no parts of a player's state, one bit each (see pack_player).
const FLAGS: Array[String] = ["has_kick", "has_throw", "has_radar", "has_pierce", "has_superbomb", "has_max_fire"]
## Their timers (seconds), in order - to a thousandth of a second or so
## (half precision: they're for showing).
const TIMERS: Array[String] = ["_move_timer", "_last_move_cooldown", "poison", "speed_boost_time",
	"invulnerable_time", "daze_build", "daze_time"]


## Every player's state, one after another: their id, then pack_player.
static func pack_players(players: Array) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	for player: Player in players:
		if is_instance_valid(player):
			out.put_u16(player.get_player_id())
			pack_player(player, out)
	return out.data_array


## A player's state for a snapshot: where they are, which way they face,
## and what the HUD and their look show - their power-ups, curses,
## blessings, items, timers. See apply_player.
static func pack_player(player: Player, out: StreamPeerBuffer) -> void:
	out.put_float(player.position.x)
	out.put_float(player.position.y)
	out.put_16(player.grid_pos.x)
	out.put_16(player.grid_pos.y)
	out.put_8(player.facing_direction.x)
	out.put_8(player.facing_direction.y)
	out.put_u8(clampi(player.max_bombs, 0, 255))
	out.put_u8(clampi(player.bomb_range, 0, 255))
	out.put_16(clampi(player.lives, -32768, 32767))
	var flags := 0
	for i in FLAGS.size():
		if player.get(FLAGS[i]):
			flags |= 1 << i
	out.put_u8(flags)
	for timer: String in TIMERS:
		out.put_half(player.get(timer))
	_put_times(out, player._bomb_reloads)
	_put_table(out, player.curses)
	_put_table(out, player.blessings)
	out.put_u16(player.emote_serial & 0xFFFF)
	out.put_8(player.emote_index)
	var items: Array = player.items.snapshot()  # [held, aim, laser at, uses left, waiting]
	out.put_8(items[0])
	out.put_16(clampi(items[3], -32768, 32767))
	var aim: Vector2 = items[1]
	var laser_at: Vector2 = items[2]
	out.put_u8((1 if aim.is_finite() else 0) | (2 if laser_at.is_finite() else 0))
	if aim.is_finite():
		_put_point(out, aim)
	if laser_at.is_finite():
		_put_point(out, laser_at)
	_put_list(out, items[4])


static func _put_point(out: StreamPeerBuffer, point: Vector2) -> void:
	out.put_float(point.x)
	out.put_float(point.y)


static func _put_times(out: StreamPeerBuffer, times: Array) -> void:
	out.put_u8(mini(times.size(), 255))
	for time: float in times.slice(0, 255):
		out.put_half(time)


## A {kind: seconds} table (curses, blessings).
static func _put_table(out: StreamPeerBuffer, table: Dictionary) -> void:
	out.put_u8(mini(table.size(), 255))
	for kind: int in table.keys().slice(0, 255):
		out.put_u8(kind)
		out.put_half(table[kind])


static func _put_list(out: StreamPeerBuffer, list: Array) -> void:
	out.put_u8(mini(list.size(), 255))
	for entry: int in list.slice(0, 255):
		out.put_8(entry)


## Where every bomb is ({id: [position, height above ground, flying]} - see
## Arena.bomb_snapshot), packed: 14 bytes a bomb.
static func pack_bombs(bombs: Dictionary) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	for id: int in bombs:
		var bomb: Array = bombs[id]
		out.put_u32(id)
		_put_point(out, bomb[0])
		out.put_u16(clampi(roundi(bomb[1]), 0, 0x7FFF) | (0x8000 if bomb[2] else 0))
	return out.data_array


static func unpack_bombs(data: PackedByteArray) -> Dictionary:
	var bombs := {}
	var input := StreamPeerBuffer.new()
	input.data_array = data
	while input.get_available_bytes() >= 14:
		var id := input.get_u32()
		var at := Vector2(input.get_float(), input.get_float())
		var height := input.get_u16()
		bombs[id] = [at, float(height & 0x7FFF), height & 0x8000 != 0]
	return bombs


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
	if data.get("round") != game.round_seed:
		return  # a late one from the round before (snapshots and events don't wait for each other)
	var players: Variant = data.get("players")
	if players is PackedByteArray:
		apply_players(players, _arena.get_player_by_id)
	var bombs: Variant = data.get("bombs")
	_arena.apply_bomb_snapshot(unpack_bombs(bombs) if bombs is PackedByteArray else {})
	game.apply_sudden_death_snapshot(data.get("sudden_death", {}))
	_arena.gadgets.apply_snapshot(data.get("decoys", {}))


## Client: every player in `data` (see pack_players) as the host has them;
## find_player: id -> Player (or null: one we don't have - skipped).
static func apply_players(data: PackedByteArray, find_player: Callable) -> void:
	var input := StreamPeerBuffer.new()
	input.data_array = data
	while input.get_available_bytes() > 0:
		var player: Player = find_player.call(input.get_u16())
		var state := _read_player(input)
		if player:
			apply_player(player, state)


## One player's state (see pack_player), read off `input`.
static func _read_player(input: StreamPeerBuffer) -> Dictionary:
	var state := {
		"at": Vector2(input.get_float(), input.get_float()),
		"cell": Vector2i(input.get_16(), input.get_16()),
		"facing": Vector2i(input.get_8(), input.get_8()),
		"max_bombs": input.get_u8(), "bomb_range": input.get_u8(), "lives": input.get_16(),
		"flags": input.get_u8(),
	}
	var timers := []
	for timer in TIMERS:
		timers.append(input.get_half())
	state["timers"] = timers
	var reloads: Array[float] = []
	for i in input.get_u8():
		reloads.append(input.get_half())
	state["reloads"] = reloads
	state["curses"] = _get_table(input)
	state["blessings"] = _get_table(input)
	state["emote_serial"] = input.get_u16()
	state["emote_index"] = input.get_8()
	var held := input.get_8()
	var uses_left := input.get_16()
	var points := input.get_u8()
	var aim := Vector2(input.get_float(), input.get_float()) if points & 1 else Vector2.INF
	var laser_at := Vector2(input.get_float(), input.get_float()) if points & 2 else Vector2.INF
	var waiting: Array = []
	for i in input.get_u8():
		waiting.append(input.get_8())
	state["items"] = [held, aim, laser_at, uses_left, waiting]
	return state


## Client: shows a player as the host has them. Only their lives while they
## wait to respawn; nothing else while they're out.
static func apply_player(player: Player, state: Dictionary) -> void:
	if player.is_respawning:
		player.lives = state["lives"]
	if not player.is_alive:
		return
	player.target_position = state["at"]
	player.grid_pos = state["cell"]
	player.facing_direction = state["facing"]
	player.max_bombs = state["max_bombs"]
	player.bomb_range = state["bomb_range"]
	player.lives = state["lives"]
	for i in FLAGS.size():
		player.set(FLAGS[i], state["flags"] & (1 << i) != 0)
	for i in TIMERS.size():
		player.set(TIMERS[i], state["timers"][i])
	player._bomb_reloads.assign(state["reloads"])
	player.curses = state["curses"]
	player.blessings = state["blessings"]
	if state["emote_serial"] != player.emote_serial & 0xFFFF:
		player.emote_serial = state["emote_serial"]
		player.emote_index = state["emote_index"]
		player.show_emote(player.emote_index)
	player.items.apply_snapshot(state["items"])


static func _get_table(input: StreamPeerBuffer) -> Dictionary:
	var table := {}
	for i in input.get_u8():
		var kind := input.get_u8()
		table[kind] = input.get_half()
	return table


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
