class_name NetSession
extends Node
## A network session: hosting a party, or joining one by IP. The `Net`
## autoload is the game's session; tests make their own to put a host and a
## client in one process.
##
## Every message between machines goes through here - the rest of the game
## doesn't send any itself. A session is the root of its own multiplayer
## branch (see _enter_tree), so a host and a client session see each other
## at the same path whatever their place in the scene tree.
##
## The party: every machine has its own players ("local slots": device,
## model, name). A client sends its list to the host whenever it changes;
## the host merges them (one machine's players stay together, colors stay
## unique across the party - a clash leaves the newcomer "not selected")
## and sends the whole party to everyone. Party slots carry the machine
## ("peer") they belong to, as in the Lobby.
##
## Joining: the client says hello with its protocol and game version (both
## must match the host's), its token (to recognize it when it reconnects)
## and its players; the host welcomes it - or turns it away with a reason
## (wrong version, party full).
##
## Connecting is plain UDP (ENet): the host forwards the port on their
## router, or uses a tunnel/VPN that carries UDP (playit.gg, Tailscale...).
##
## Playing (see GameSync): the host runs the game. This carries it:
## - events, host -> everyone, reliable: a round starts, a bomb is placed,
##   someone dies... A client loading the round meanwhile gets them once its
##   game is listening (game_listener), in order. What happens in the arena
##   goes packed (raw bytes - see EventCodec), the round's flow as it is.
## - what's only for show, host -> everyone, unreliable (one lost doesn't
##   matter - see SHOW_CHANNEL): events that only show something for a
##   moment (EventCodec.SHOW_ONLY), and sounds - a gameplay sound's number
##   (see send_sound), only those clients don't come to by themselves (see
##   Arena.play_sound_everywhere).
## - snapshots, host -> each machine, unreliable: where everything is now,
##   many times a second - only what the machine may not have yet (see
##   SnapshotWriter): what's lost goes again in the next. Raw bytes (see
##   Raw).
## - requests, client -> host, reliable: pause, continue, ...
## - inputs, client -> host, unreliable: its players' controls, a command a
##   tick, each again till the host says it used it (see InputCodec) - so
##   none is lost with a lost message - and the newest snapshot it's got.
##   Raw bytes too.
##
## Dropped connections, mid-game (in_game, set by the host's GameSync): the
## host keeps the machine's players (machine_lost) and the game waits; the
## client tries to reconnect on its own (RECONNECTING) for RECONNECT_TIME.
## The host knows it again by its token, gives it its players back
## (machine_returned) and the game carries on. If the others choose to go
## on without it, forget_machine() lets it go for good. Outside a game a
## machine that leaves is simply gone. A connection is given up on after
## DROP_TIMEOUT_MS without an answer; shorter hiccups don't disconnect.

## Bumped whenever what machines send each other changes.
const PROTOCOL_VERSION := 9
const DEFAULT_PORT := 25565
## The host's machine id (and every player's in an offline game).
const HOST_PEER := 1
## Addresses of this machine.
const LOOPBACK: Array[String] = ["127.0.0.1", "::1", "::ffff:127.0.0.1"]
## Raw messages (SceneMultiplayer.send_bytes - no RPC around them): their
## first byte says what they are. Events go reliably on channel 0, like the
## RPCs - in order with them.
enum Raw { SNAPSHOT = 1, INPUT = 2, EVENT = 3, SOUND = 4 }
## The ENet channel for what only the newest of matters (snapshots, a
## client's controls) - unreliable, and late ones are dropped.
const LATEST_CHANNEL := 1
## The ENet channel for what's only for show (sounds, some events - see
## EventCodec.SHOW_ONLY) - unreliable, each as it comes, not held up by
## anything else.
const SHOW_CHANNEL := 2
## The round (see round_received) goes zstd-packed; unpacked, it's at most this.
const ROUND_MAX_BYTES := 16 << 20
## Machines in a party, the host's own included - each connects to the
## party's server (see GameServer), which plays nobody itself.
const MAX_MACHINES := 8
## Seconds a turned-away client gets to read why before being disconnected.
const KICK_DELAY := 0.3
## A connection counts as dropped after this long without an answer (ms).
const DROP_TIMEOUT_MS := 4000
## How ENet packs every packet (both ends must agree - a packet packed in
## a way this end doesn't know is dropped, so a machine that differs can't
## even be told so). None: measured (tools/net_measure.gd --compress), with
## snapshots as small as they are now, range coding - ENet's own, made for
## small packets, the best of them - saved about 4% of what goes on the
## wire (most of a packet then is its UDP/IP header). Settable for
## measuring.
static var compression := ENetConnection.COMPRESS_NONE
## How long a client keeps trying to reconnect (s), and how often.
const RECONNECT_TIME := 60.0
## ENet's packet throttle (see _configure_connection): how often it's
## measured (ms, ENet's default) and how fast it goes up and down (in 32nds).
const THROTTLE_INTERVAL := 5000
const THROTTLE_ACCELERATION := 2
const THROTTLE_DECELERATION := 0
const RECONNECT_INTERVAL := 1.5

## Hosting, connecting, joined; or offline.
signal state_changed
## The party (players of every machine) changed.
signal party_changed
## Joining failed, or the connection was lost: why, for the player.
signal connection_ended(reason: String)
## Client: the host started a round (see Game.round_data).
signal round_received(data: Dictionary)
## Client: the host sent everyone back to the party screen.
signal party_screen_requested
## Client: a gameplay sound the host played (see send_sound).
signal sound_received(sound: StringName, extra_db: float, pitch: float)
## Host: a client asks for something (kind: "pause", "continue", ...).
signal request_received(peer: int, kind: String, data: Variant)
## Host: a client's players' inputs.
signal input_received(peer: int, data: PackedByteArray)
## Host: a machine left - its players are gone.
signal machine_left(peer: int)
## Host, mid-game: a machine's connection dropped - its players are kept,
## waiting for it to reconnect.
signal machine_lost(peer: int)
## Host: a dropped machine is back, as new_peer (its players move over).
signal machine_returned(old_peer: int, new_peer: int)

enum State { OFFLINE, HOSTING, CONNECTING, JOINED, RECONNECTING }

var state := State.OFFLINE
## Every player in the party: [{ "peer", "device", "model", "name" }].
var party: Array[Dictionary] = []
## Machines that said they're ready. Every machine must be before the host
## can create the match. The host keeps it; clients get it with the party.
var ready_machines: Array[int] = []
## The host created the match: new machines are turned away (dropped ones
## can still come back) and nobody changes their players or readiness,
## until everyone is back on the party screen (reopen).
var locked := false
## Identifies this machine to a host it reconnects to.
var token := ""
## The port we host on / the address we joined (while online).
var hosted_port := 0
## Host: the token of the machine that owns the room (see owner_peer) - ""
## until one joins: the first to join then does.
var owner_token := ""
## The machine that owns the room: it creates the match, takes everyone back
## to the lobby, ... (see GameServer) - 0 for none yet. If it leaves, the
## next machine in the party takes over.
var owner_peer := 0
## A machine and the host on the same one (the host's own client and its
## server) play as such: a snapshot every tick, blended from one to the
## next, inputs as they come (see GameSync, ReplicaMotion) - off to play as
## if far apart (net_measure).
var same_machine_fast := true
var joined_address := ""
## For tests: pretend to be another game version.
var version_override := ""

## This machine's players: [{ "device", "model", "name" }].
var _local_slots: Array[Dictionary] = []
var _api: SceneMultiplayer
## Every sound's name, by number (see _sound_names).
static var _sounds: Array = []
## Host: each client's token.
var _peer_tokens: Dictionary = {}  # peer id -> String
## Host: a game is being played (dropped machines are waited for).
var in_game := false
## Host: dropped machines, by token -> their old machine id.
var _away: Dictionary = {}
## Client: our machine id (kept while reconnecting), and until when to try.
var _my_id := 0
var _reconnect_until := 0.0
## A connection we left, still open a moment for our goodbye (see leave).
var _closing: MultiplayerPeer = null

## The game that handles events and snapshots now (a GameSync), if any.
var game_listener: Object = null:
	set(value):
		game_listener = value
		_deliver_queued_events()
## Events that arrived while no game was listening: [kind, data].
var _queued_events: Array[Array] = []
## What goes back and forth, measured while something shows it (see
## DebugMenu): call update_stats every frame meanwhile.
var stats := NetStats.new()


func _enter_tree() -> void:
	_api = SceneMultiplayer.new()
	get_tree().set_multiplayer(_api, get_path())
	stats.api = _api


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	token = "%08x%08x" % [rng.randi(), rng.randi()]
	_api.peer_connected.connect(_on_peer_connected)
	_api.peer_disconnected.connect(_on_peer_disconnected)
	_api.connected_to_server.connect(_on_connected_to_server)
	_api.connection_failed.connect(_on_connection_failed)
	_api.server_disconnected.connect(_on_server_disconnected)
	_api.peer_packet.connect(_on_raw_message)


## Gone (e.g. the game quits): leave, and hang up now.
func _exit_tree() -> void:
	leave_now()


## Leaves and hangs up at once, without waiting for goodbyes to arrive
## (e.g. so the port is free right away).
func leave_now() -> void:
	leave()
	if _closing:
		_finish_closing(_closing)


# =============================================================================
# STATE
# =============================================================================

func game_version() -> String:
	return version_override if version_override != "" \
		else ProjectSettings.get_setting("application/config/version", "0")


## Whether a machine can play with this one: same protocol and game version.
func is_compatible(remote_protocol: int, remote_version: String) -> bool:
	return remote_protocol == PROTOCOL_VERSION and remote_version == game_version()


## True while hosting or in a party.
func is_online() -> bool:
	return state == State.HOSTING or state == State.JOINED


## True if this machine decides what happens: offline, or hosting.
func is_host() -> bool:
	return state == State.OFFLINE or state == State.HOSTING


## True if this machine may do what the room's owner does (see owner_peer):
## offline, hosting, or the party's owner.
func is_owner() -> bool:
	return state == State.OFFLINE or state == State.HOSTING or (owner_peer != 0 and owner_peer == local_peer_id())


## Host: whether `peer` runs on this machine (the host's own client, say -
## see same_machine_fast).
func is_on_this_machine(peer: int) -> bool:
	var enet := _api.multiplayer_peer as ENetMultiplayerPeer
	var connection := enet.get_peer(peer) if enet and state == State.HOSTING and same_machine_fast else null
	return connection != null and connection.get_remote_address() in LOOPBACK


## Client: whether the host runs on this machine (its server, say - see
## GameServer and same_machine_fast).
func is_host_on_this_machine() -> bool:
	return same_machine_fast and state == State.JOINED \
		and parse_address(joined_address).get("host", "") in LOOPBACK + ["localhost"]


## Host: the machines connected now (not ones away).
func connected_machines() -> Array[int]:
	var peers: Array[int] = []
	peers.assign(_peer_tokens.keys())
	return peers


## This machine's id: HOST_PEER offline or when hosting.
func local_peer_id() -> int:
	match state:
		State.JOINED, State.CONNECTING:
			# (a connection that just dropped has no id any more: ours is kept)
			var live := _api.has_multiplayer_peer() and _api.multiplayer_peer.get_connection_status() \
				!= MultiplayerPeer.CONNECTION_DISCONNECTED
			return _api.get_unique_id() if live else _my_id
		State.RECONNECTING:
			return _my_id
	return HOST_PEER


## Host: machines whose connection dropped mid-game (old ids), still waited for.
func away_machines() -> Array[int]:
	var peers: Array[int] = []
	peers.assign(_away.values())
	return peers


## Host: goes on without a dropped machine - its players leave the party; if
## it comes back, it joins anew.
func forget_machine(peer: int) -> void:
	for client_token: String in _away.keys():
		if _away[client_token] == peer:
			_away.erase(client_token)
	machine_left.emit(peer)
	_merge(peer, [] as Array[Dictionary])
	_owner_left(peer)
	_send_party()


## Says this machine is ready (or not any more) to play.
func set_ready(on: bool) -> void:
	match state:
		State.HOSTING:
			_set_machine_ready(HOST_PEER, on)
		State.JOINED:
			_machine_ready.rpc_id(HOST_PEER, on)


func is_ready(peer: int) -> bool:
	return peer in ready_machines


## True once every machine in the party is ready.
func all_ready() -> bool:
	return machines().all(func(peer: int) -> bool: return peer in ready_machines)


## The match is being created (locked) - or not after all. Hosting, or the
## owner asking the host.
func lock(on: bool) -> void:
	if state == State.HOSTING and locked != on:
		locked = on
		_send_party()
	elif state == State.JOINED and is_owner():
		send_request("lock", on)


## Host: back on the party screen after a match - open to new machines
## again, and everyone says they're ready anew.
func reopen() -> void:
	if state == State.HOSTING:
		locked = false
		ready_machines.clear()
		_send_party()


func _set_machine_ready(peer: int, on: bool) -> void:
	if locked or on == (peer in ready_machines):
		return
	if on:
		ready_machines.append(peer)
	else:
		ready_machines.erase(peer)
	_send_party()


## Machine ids in the party, host first.
func machines() -> Array[int]:
	var ids: Array[int] = []
	for slot in party:
		if slot["peer"] not in ids:
			ids.append(slot["peer"])
	ids.sort()
	return ids


# =============================================================================
# HOSTING AND JOINING
# =============================================================================

## Starts hosting a party on `port` (UDP). The party starts with this
## machine's players.
func host(port: int = DEFAULT_PORT) -> Error:
	leave()
	if _closing:  # still saying goodbye on the port we want
		_finish_closing(_closing)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_MACHINES)
	if err != OK:
		return err
	_use_peer(peer)
	hosted_port = port
	_set_state(State.HOSTING)
	party.clear()
	_merge(HOST_PEER, _local_slots)
	_send_party()
	return OK


## Joins the party at `address` ("host", "host:port", "[ipv6]:port").
## Connecting happens in the background: state goes to JOINED once the host
## welcomes us, or connection_ended says why not.
func join(address: String) -> Error:
	leave()
	var target := parse_address(address)
	if target.is_empty():
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target["host"], target["port"])
	if err != OK:
		return err
	_use_peer(peer)
	joined_address = address.strip_edges()
	_set_state(State.CONNECTING)
	return OK


## Leaves the party (or stops hosting). Back to just this machine's players.
func leave() -> void:
	if state == State.OFFLINE:
		return
	var connection := _api.multiplayer_peer if _api else null
	var connected := connection != null and is_inside_tree() \
		and connection.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
	if connected and (state == State.JOINED or (state == State.HOSTING and not _peer_tokens.is_empty())):
		# Leaving on purpose: say so - the host doesn't wait for us, the
		# others know the host closed the lobby - and give it a moment to
		# arrive before hanging up (they'd otherwise see the hang-up first).
		if state == State.JOINED:
			_goodbye.rpc_id(HOST_PEER)
		else:
			for peer: int in _peer_tokens:
				_lobby_closed.rpc_id(peer)
		_closing = connection
		get_tree().create_timer(KICK_DELAY, true, false, true).timeout.connect(_finish_closing.bind(connection))
	elif _api and _api.multiplayer_peer:
		_api.multiplayer_peer.close()
		_api.multiplayer_peer = null
	_peer_tokens.clear()
	_queued_events.clear()
	_away.clear()
	in_game = false
	ready_machines.clear()
	locked = false
	owner_token = ""
	owner_peer = 0
	# Offline first (quietly), then our own players, then say so: listeners
	# see neither an online state without a connection nor the old party.
	state = State.OFFLINE
	_reset_party()
	state_changed.emit()


## Hangs up a connection we left (see leave), unless a new one replaced it.
func _finish_closing(connection: MultiplayerPeer) -> void:
	if _closing == connection:
		_closing = null
	connection.close()
	if _api.multiplayer_peer == connection:
		_api.multiplayer_peer = null


## {"host", "port"} from "host", "host:port" or "[ipv6]:port"; {} if invalid.
static func parse_address(text: String) -> Dictionary:
	text = text.strip_edges()
	if text == "":
		return {}
	var host_part := text
	var port := DEFAULT_PORT
	if text.begins_with("["):  # [ipv6] or [ipv6]:port
		var close := text.find("]")
		if close < 0:
			return {}
		host_part = text.substr(1, close - 1)
		var rest := text.substr(close + 1)
		if rest.begins_with(":"):
			if not rest.substr(1).is_valid_int():
				return {}
			port = rest.substr(1).to_int()
	elif text.count(":") == 1:
		var parts := text.split(":")
		if not parts[1].is_valid_int():
			return {}
		host_part = parts[0]
		port = parts[1].to_int()
	elif text.count(":") > 1 and not text.is_valid_ip_address():
		return {}  # several colons: only a bare IPv6 address
	if host_part == "" or " " in host_part or port <= 0 or port > 65535:
		return {}
	return { "host": host_part, "port": port }


# =============================================================================
# THE PARTY
# =============================================================================

## Sets this machine's players ([{ "device", "model", "name", "outfit" }],
## and "character" - ours only, not shared) and shares them with the party.
func set_local_slots(slots: Array[Dictionary]) -> void:
	_local_slots.clear()
	for slot in slots:
		_local_slots.append({ "device": slot["device"], "model": slot["model"], "name": slot.get("name", ""),
			"outfit": Cosmetics.clean(slot.get("outfit")), "character": slot.get("character", "") })
	match state:
		State.HOSTING:
			_merge(HOST_PEER, _local_slots)
			if not locked:
				ready_machines.erase(HOST_PEER)  # changed our players: ready again when we say so
			_send_party()
		State.JOINED:
			stats.count("sent", "lobby", [_local_slots])
			_slots.rpc_id(HOST_PEER, _local_slots)
		State.OFFLINE:
			_reset_party()


## This machine's players with their place in the party.
func local_party_slots() -> Array[Dictionary]:
	var mine: Array[Dictionary] = []
	for slot in party:
		if slot["peer"] == local_peer_id():
			mine.append(slot)
	return mine


## Host: replaces `peer`'s players with `slots`, where theirs were. Keeps
## the party to Lobby.MAX_PLAYERS and colors unique: a taken one becomes the
## first free one (everyone joins as Green otherwise), or "not selected".
func _merge(peer: int, slots: Array[Dictionary]) -> void:
	if slots.is_empty():
		ready_machines.erase(peer)  # it left
	var at := party.size()
	for i in range(party.size() - 1, -1, -1):
		if party[i]["peer"] == peer:
			at = i
			party.remove_at(i)
	var room := Lobby.MAX_PLAYERS - party.size()
	var added: Array[Dictionary] = []
	for slot in slots.slice(0, maxi(room, 0)):
		var model: int = slot.get("model", Lobby.NO_MODEL)
		var taken := party.any(func(other: Dictionary) -> bool: return other["model"] == model) \
			or added.any(func(other: Dictionary) -> bool: return other["model"] == model)
		if model != Lobby.NO_MODEL and (taken or model < 0 or model >= PlayerModels.count()):
			model = Lobby.NO_MODEL
			for free in PlayerModels.count():
				if not party.any(func(other: Dictionary) -> bool: return other["model"] == free) \
						and not added.any(func(other: Dictionary) -> bool: return other["model"] == free):
					model = free
					break
		var device: Variant = slot.get("device", Lobby.NO_DEVICE)
		var player_name: Variant = slot.get("name", "")
		added.append({
			"peer": peer, "model": model,
			"device": device if device is String else Lobby.NO_DEVICE,
			"name": Lobby.clean_name(player_name) if player_name is String else "",
			"outfit": Cosmetics.clean(slot.get("outfit")),
		})
	for i in added.size():
		party.insert(mini(at, party.size()) + i, added[i])


## Host: tells everyone the party (and this machine).
func _send_party() -> void:
	party_changed.emit()
	if state == State.HOSTING:
		stats.count("sent", "lobby", [party, ready_machines, locked, owner_peer], _peer_tokens.size())
		for peer: int in _peer_tokens:
			_party.rpc_id(peer, party, ready_machines, locked, owner_peer)


## Host: a machine joined (or came back) with `client_token`: the first owns
## the room, if nobody does yet.
func _owner_joined(client_token: String) -> void:
	if owner_token == "":
		owner_token = client_token
	owner_peer = _peer_tokens.find_key(owner_token) if _peer_tokens.values().has(owner_token) else 0


## Host: `peer` left for good - if it owned the room, the next machine in
## the party does now.
func _owner_left(peer: int) -> void:
	if peer != owner_peer:
		return
	owner_token = ""
	owner_peer = 0
	for slot in party:
		if _peer_tokens.has(slot["peer"]):
			owner_peer = slot["peer"]
			owner_token = _peer_tokens[owner_peer]
			return


## Offline: the party is just this machine's players.
func _reset_party() -> void:
	party.clear()
	for slot in _local_slots:
		var entry := slot.duplicate()
		entry["peer"] = HOST_PEER
		party.append(entry)
	party_changed.emit()


func _set_state(new_state: State) -> void:
	if state != new_state:
		state = new_state
		state_changed.emit()


func _end(reason: String) -> void:
	var was_online := state != State.OFFLINE
	leave()
	if was_online:
		connection_ended.emit(TranslationServer.translate(reason))  # (sent by the host: in English)


# =============================================================================
# PLAYING - see GameSync
# =============================================================================

## Host: tells every client something happened (reliable, in order).
func send_event(kind: String, data: Variant = null) -> void:
	if state == State.HOSTING:
		if kind == "round":
			data = _pack_round(data)  # (once, for everyone)
		stats.count("sent", _event_traffic(kind), [kind, data], _peer_tokens.size(), kind)
		for peer: int in _peer_tokens:  # only machines in the party (not stale connections)
			_event.rpc_id(peer, kind, data)


## Host: tells every client something happened in the arena - packed (see
## EventCodec), once for everyone. Reliable, in order with send_event's -
## but what's only for show (EventCodec.SHOW_ONLY) goes unreliably, on
## SHOW_CHANNEL.
func send_arena_event(kind: String, data: Dictionary) -> void:
	if state != State.HOSTING or _peer_tokens.is_empty():
		return
	var message := PackedByteArray([Raw.EVENT])
	message.append_array(EventCodec.pack(kind, data))
	var show_only := EventCodec.SHOW_ONLY.has(kind)
	stats.count_bytes("sent", "show" if show_only else "event", message.size() + NetStats.RAW_HEADER,
		_peer_tokens.size(), kind)
	for peer: int in _peer_tokens:  # only machines in the party (not stale connections)
		if show_only:
			_api.send_bytes(message, peer, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, SHOW_CHANNEL)
		else:
			_api.send_bytes(message, peer, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0)


## Host: a gameplay sound for every client to play (unreliable): its number
## (its place in Audio.SOUNDS - a byte), then, only if they aren't the usual,
## its extra volume and pitch (half precision each).
func send_sound(sound: StringName, extra_db := 0.0, pitch := 1.0) -> void:
	var number := _sound_names().find(sound)
	if state != State.HOSTING or _peer_tokens.is_empty() or number < 0:
		return
	var out := ByteWriter.new()
	out.u8(Raw.SOUND)
	out.u8(number)
	if extra_db != 0.0 or pitch != 1.0:
		out.half(extra_db)
		out.half(pitch)
	var message := out.data()
	stats.count_bytes("sent", "sound", message.size() + NetStats.RAW_HEADER, _peer_tokens.size())
	for peer: int in _peer_tokens:
		_api.send_bytes(message, peer, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, SHOW_CHANNEL)


## Every sound's name, by number (see send_sound).
static func _sound_names() -> Array:
	if _sounds.is_empty():
		_sounds = Audio.SOUNDS.keys()
	return _sounds


## Host: tells one client something (e.g. the round, after it reconnects).
func send_event_to(peer: int, kind: String, data: Variant = null) -> void:
	if state == State.HOSTING:
		if kind == "round":
			data = _pack_round(data)
		stats.count("sent", _event_traffic(kind), [kind, data], 1, kind)
		_event.rpc_id(peer, kind, data)


## Host: where everything is now (unreliable: only the newest matters) -
## packed already (see SnapshotCodec), the same bytes to every machine (or
## to `peers`).
func send_snapshot(snapshot: PackedByteArray, peers: Array[int] = []) -> void:
	var to: Array = peers if not peers.is_empty() else _peer_tokens.keys()
	if state != State.HOSTING or to.is_empty():
		return
	var message := PackedByteArray([Raw.SNAPSHOT])
	message.append_array(snapshot)
	stats.count_bytes("sent", "snapshot", message.size() + NetStats.RAW_HEADER, to.size())
	for peer: int in to:
		_api.send_bytes(message, peer, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, LATEST_CHANNEL)


## Asks the host for something. On the host itself it's handled right away.
func send_request(kind: String, data: Variant = null) -> void:
	match state:
		State.HOSTING:
			request_received.emit(HOST_PEER, kind, data)
		State.JOINED:
			stats.count("sent", "request", [kind, data])
			_request.rpc_id(HOST_PEER, kind, data)


## Client: our players' controls (unreliable: each says all of them -
## packed already, see InputCodec).
func send_input(controls: PackedByteArray) -> void:
	if state != State.JOINED:
		return
	var message := PackedByteArray([Raw.INPUT])
	message.append_array(controls)
	stats.count_bytes("sent", "input", message.size() + NetStats.RAW_HEADER)
	_api.send_bytes(message, HOST_PEER, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, LATEST_CHANNEL)


## Sends what's waiting now, not at the next poll (next frame) - for a
## machine on this one, which can have it this frame (see GameSync).
func flush() -> void:
	var enet := _api.multiplayer_peer as ENetMultiplayerPeer if _api.has_multiplayer_peer() else null
	if enet and enet.host:
		enet.host.flush()


## Takes in what's come now, not just at the start of the next frame (Godot
## polls then) - a server, just before its tick (see GameServer).
func poll() -> void:
	if _api.has_multiplayer_peer():
		_api.poll()


## The round, packed: its size unpacked (4 bytes - zstd needs it), then the
## round zstd-packed (it's mostly the level and the settings - see
## Game._round_data_for_clients - which shrink to a tenth or so).
static func _pack_round(data: Variant) -> PackedByteArray:
	var bytes := var_to_bytes(data)
	var packed := PackedByteArray()
	packed.resize(4)
	packed.encode_u32(0, bytes.size())
	packed.append_array(bytes.compress(FileAccess.COMPRESSION_ZSTD))
	return packed


## The round, unpacked (see _pack_round) - {} if it isn't one.
static func _unpack_round(data: Variant) -> Dictionary:
	if not data is PackedByteArray or (data as PackedByteArray).size() <= 4:
		return {}
	var size := (data as PackedByteArray).decode_u32(0)
	if size == 0 or size > ROUND_MAX_BYTES:
		return {}
	var bytes := (data as PackedByteArray).slice(4).decompress(size, FileAccess.COMPRESSION_ZSTD)
	var round_data: Variant = bytes_to_var(bytes) if bytes.size() == size else null
	return round_data if round_data is Dictionary else {}


## Measures another frame's traffic (see stats).
func update_stats(delta: float) -> void:
	stats.tick(delta)


## Which kind of traffic (see NetStats.CHANNELS) an event is.
static func _event_traffic(kind: String) -> String:
	match kind:
		"round":
			return "round"
	return "event"


@rpc("authority", "call_remote", "reliable")
func _event(kind: String, data: Variant) -> void:
	stats.count("received", _event_traffic(kind), [kind, data], 1, kind)
	if state != State.JOINED:
		return  # e.g. just left, while saying goodbye
	match kind:
		"round":
			var round_data := _unpack_round(data)
			if round_data.is_empty():
				return
			_queued_events.clear()  # a new round: anything older is stale
			round_received.emit(round_data)
		"party_screen":
			_queued_events.clear()
			party_screen_requested.emit()
		_:
			_queued_events.append([kind, data])
			_deliver_queued_events()


## A raw message (see Raw) from `sender`.
func _on_raw_message(sender: int, message: PackedByteArray) -> void:
	if message.is_empty():
		return
	match message[0]:
		Raw.SNAPSHOT:
			stats.count_bytes("received", "snapshot", message.size() + NetStats.RAW_HEADER)
			if state == State.JOINED and sender == HOST_PEER and game_listener:
				game_listener.on_snapshot(message.slice(1))
		Raw.INPUT:
			stats.count_bytes("received", "input", message.size() + NetStats.RAW_HEADER)
			if state == State.HOSTING and _peer_tokens.has(sender):
				input_received.emit(sender, message.slice(1))
		Raw.SOUND:
			stats.count_bytes("received", "sound", message.size() + NetStats.RAW_HEADER)
			var input := ByteReader.new(message.slice(1))
			var number := input.u8()
			var extra_db := input.half() if input.left() > 0 else 0.0
			var pitch := input.half() if input.left() > 0 else 1.0
			if state == State.JOINED and sender == HOST_PEER and not input.short and number < _sound_names().size():
				sound_received.emit(_sound_names()[number], extra_db, pitch)
		Raw.EVENT:
			var event := EventCodec.unpack(message.slice(1))
			var kind: String = event[0] if not event.is_empty() else "?"
			stats.count_bytes("received", "show" if EventCodec.SHOW_ONLY.has(kind) else "event",
				message.size() + NetStats.RAW_HEADER, 1, kind)
			if state == State.JOINED and sender == HOST_PEER and not event.is_empty():
				_queued_events.append(event)
				_deliver_queued_events()


@rpc("any_peer", "call_remote", "reliable")
func _request(kind: String, data: Variant) -> void:
	stats.count("received", "request", [kind, data])
	var sender := _api.get_remote_sender_id()
	if state != State.HOSTING or not _peer_tokens.has(sender):
		return
	if kind == "lock":
		if sender == owner_peer and data is bool:
			lock(data)
		return
	request_received.emit(sender, kind, data)


func _deliver_queued_events() -> void:
	while game_listener and not _queued_events.is_empty():
		var entry: Array = _queued_events.pop_front()
		game_listener.on_event(entry[0], entry[1])


# =============================================================================
# MESSAGES
# =============================================================================

func _on_connected_to_server() -> void:
	_configure_connection(HOST_PEER)
	_hello.rpc_id(HOST_PEER, PROTOCOL_VERSION, game_version(), token, _local_slots)


func _on_peer_connected(peer: int) -> void:
	if state == State.HOSTING:
		_configure_connection(peer)


## Connects through `peer` (just made): packets packed as `compression` says.
func _use_peer(peer: ENetMultiplayerPeer) -> void:
	peer.host.compress(compression)
	_api.multiplayer_peer = peer


## Sets up a new connection: a dead one is noticed within DROP_TIMEOUT_MS
## (ENet waits up to 30 s), and ENet's packet throttle never drops anything.
## The throttle is meant for congested links: each time the round trip time
## jumps it drops a share of the unreliable packets before they're sent -
## snapshots and held directions, which are small and already sent at a set
## rate, and a client missing snapshots sees the game stutter. With
## THROTTLE_DECELERATION 0 it stays at full (ENet tells the other end too).
func _configure_connection(peer: int) -> void:
	var enet := _api.multiplayer_peer as ENetMultiplayerPeer
	var connection := enet.get_peer(peer) if enet else null
	if connection:
		connection.set_timeout(32, DROP_TIMEOUT_MS / 2, DROP_TIMEOUT_MS)
		connection.throttle_configure(THROTTLE_INTERVAL, THROTTLE_ACCELERATION, THROTTLE_DECELERATION)


func _on_connection_failed() -> void:
	if state == State.RECONNECTING:
		_retry_reconnect()
	else:
		_end("Could not reach the host - check the address, and that the host's port is open.")


## Client: lost the host. Mid-game, try to get back in; otherwise it's over.
func _on_server_disconnected() -> void:
	if state == State.JOINED and game_listener != null:
		_start_reconnecting()
	elif state == State.RECONNECTING:
		_retry_reconnect()
	else:
		_end("Lost connection to the host.")


## Client: the connection dropped mid-game - keep trying to reconnect.
func _start_reconnecting() -> void:
	_my_id = local_peer_id()
	_drop_connection()
	_reconnect_until = Time.get_ticks_msec() / 1000.0 + RECONNECT_TIME
	_set_state(State.RECONNECTING)
	_reconnect()


func _reconnect() -> void:
	if state != State.RECONNECTING:
		return
	_drop_connection()
	var target := parse_address(joined_address)
	var peer := ENetMultiplayerPeer.new()
	if target.is_empty() or peer.create_client(target["host"], target["port"]) != OK:
		_retry_reconnect()
		return
	_use_peer(peer)


func _retry_reconnect() -> void:
	_drop_connection()
	if Time.get_ticks_msec() / 1000.0 > _reconnect_until:
		_end("Lost connection to the host.")
		return
	get_tree().create_timer(RECONNECT_INTERVAL, true, false, true).timeout.connect(_reconnect)


## For tests: the connection to the host drops (as if the network went).
func simulate_connection_drop() -> void:
	if state == State.JOINED:
		_drop_connection()
		_on_server_disconnected()


## Closes and lets go of a connection that's gone (a closed one left in
## place would still be polled).
func _drop_connection() -> void:
	if _api.multiplayer_peer:
		_api.multiplayer_peer.close()
		_api.multiplayer_peer = null


## Client -> host: wants to join.
@rpc("any_peer", "reliable")
func _hello(protocol: int, version: String, client_token: String, slots: Array) -> void:
	if state != State.HOSTING:
		return
	var sender := _api.get_remote_sender_id()
	if not is_compatible(protocol, version):
		_turn_away(sender, "The host has game version %s, you have %s - you need the same version." % [
			game_version(), version])
		return
	var stale_peer: int = _peer_tokens.find_key(client_token) if _peer_tokens.values().has(client_token) else 0
	if stale_peer != 0 and stale_peer != sender:
		# It's back before we even noticed it had dropped: the old connection
		# is dead - let it go (its late hang-up is then ignored) and treat
		# this as the machine coming back.
		_peer_tokens.erase(stale_peer)
		_away[client_token] = stale_peer
		_api.multiplayer_peer.disconnect_peer(stale_peer)
	if _away.has(client_token):
		# A dropped machine is back: it gets its players again.
		var old_peer: int = _away[client_token]
		_away.erase(client_token)
		_peer_tokens[sender] = client_token
		for slot in party:
			if slot["peer"] == old_peer:
				slot["peer"] = sender
		if old_peer in ready_machines:
			ready_machines[ready_machines.find(old_peer)] = sender
		_owner_joined(client_token)
		_welcome.rpc_id(sender)
		_send_party()
		machine_returned.emit(old_peer, sender)
		return
	if locked:
		_turn_away(sender, "The host has started a match - try again once it's over.")
		return
	if party.size() >= Lobby.MAX_PLAYERS:
		_turn_away(sender, "The lobby is full (%d players)." % Lobby.MAX_PLAYERS)
		return
	_peer_tokens[sender] = client_token
	var typed: Array[Dictionary] = []
	typed.assign(slots.filter(func(slot: Variant) -> bool: return slot is Dictionary))
	_merge(sender, typed)
	_owner_joined(client_token)
	_welcome.rpc_id(sender)
	_send_party()


## Host -> client: the host closed the lobby (on purpose).
@rpc("authority", "reliable")
func _lobby_closed() -> void:
	if state != State.OFFLINE:
		_end("The host closed the lobby.")


## Client -> host: leaving on purpose (not a dropped connection).
@rpc("any_peer", "reliable")
func _goodbye() -> void:
	var sender := _api.get_remote_sender_id()
	if state != State.HOSTING or not _peer_tokens.has(sender):
		return
	_peer_tokens.erase(sender)
	machine_left.emit(sender)
	_merge(sender, [] as Array[Dictionary])
	_owner_left(sender)
	_send_party()


## Host -> client: you're in.
@rpc("authority", "reliable")
func _welcome() -> void:
	if state != State.CONNECTING and state != State.RECONNECTING:
		return
	_my_id = _api.get_unique_id()
	_set_state(State.JOINED)


## Host -> client: you can't join, and why.
@rpc("authority", "reliable")
func _turned_away(reason: String) -> void:
	if state == State.OFFLINE:
		return
	_end(reason)


## Client -> host: my players changed.
@rpc("any_peer", "reliable")
func _slots(slots: Array) -> void:
	stats.count("received", "lobby", [slots])
	var sender := _api.get_remote_sender_id()
	if state != State.HOSTING or not _peer_tokens.has(sender):
		return
	var typed: Array[Dictionary] = []
	typed.assign(slots.filter(func(slot: Variant) -> bool: return slot is Dictionary))
	_merge(sender, typed)
	if not locked:
		ready_machines.erase(sender)  # changed their players: ready again when they say so
	_send_party()


## Client -> host: this machine is ready (or not any more).
@rpc("any_peer", "reliable")
func _machine_ready(on: Variant) -> void:
	var sender := _api.get_remote_sender_id()
	if state == State.HOSTING and _peer_tokens.has(sender) and on is bool:
		_set_machine_ready(sender, on)


## Host -> everyone: the party, who's ready, whether it's locked, and who
## owns the room.
@rpc("authority", "reliable")
func _party(players: Array, ready_peers: Array, is_locked: bool, owner: int) -> void:
	stats.count("received", "lobby", [players, ready_peers, is_locked, owner])
	if state != State.JOINED and state != State.CONNECTING and state != State.RECONNECTING:
		return
	party.assign(players)
	ready_machines.assign(ready_peers)
	locked = is_locked
	owner_peer = owner
	party_changed.emit()


func _turn_away(peer: int, reason: String) -> void:
	_turned_away.rpc_id(peer, reason)
	get_tree().create_timer(KICK_DELAY, true, false, true).timeout.connect(func() -> void:
		if state == State.HOSTING and _api.multiplayer_peer:
			_api.multiplayer_peer.disconnect_peer(peer))


## Host: a machine left - its players go too.
func _on_peer_disconnected(peer: int) -> void:
	if state != State.HOSTING or not _peer_tokens.has(peer):
		return
	var client_token: String = _peer_tokens[peer]
	_peer_tokens.erase(peer)
	if in_game:
		_away[client_token] = peer  # mid-game: keep its players, it may come back
		machine_lost.emit(peer)
		return
	machine_left.emit(peer)
	_merge(peer, [] as Array[Dictionary])
	_owner_left(peer)
	_send_party()
