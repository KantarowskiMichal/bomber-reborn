extends Node
## Measures an online round's network traffic, the same way every time, so
## changes to what machines send each other can be compared (see NetStats):
## a host and its clients, each a session and a Game of its own, in this
## one process over real (local) connections. The round is played on the
## match's default settings, players can't die, and the host sets off bombs
## at random free tiles all along (crates break, pickups drop). Players walk
## about, turning every WANDER_TURN seconds: the host's as if steered from
## far away, the clients' by WASD keys pressed here (they all play on WASD).
## After a moment to settle, both ends measure for a while and print their
## reports.
##
##   godot --headless --path . res://tools/net_measure.tscn -- [options]
##     --level=PATH    the level (default res://levels/grand_arena.json)
##     --players=N     players in all (default 8)
##     --clients=N     client machines, one player each (default 1); the
##                     host has the other players
##     --seconds=S     how long to measure (default 5)
##     --bombs=R       bombs set off a second (default 2)
##     --move=0        players stand still (default 1: they walk about)
##     --port=P        UDP port on this machine (default 25661)
##     --compress=C    how ENet packs packets: none (default), range, fastlz,
##                     zlib or zstd (see NetSession.compression)
##
## Under a bad network: run tools/netem.sh first (it slows down loopback).
## Nothing is saved: the settings file is left as it is. The host here is
## the direct kind (its Game plays its own players), and every client plays
## as if far away (NetSession.same_machine_fast off).

const GameScene := preload("res://game/game.tscn")
## Seconds after the round starts before measuring.
const SETTLE := 1.0
## Keyboard and controller profiles for the host's players (one each).
const HOST_DEVICES: Array[String] = ["kb_arrows", "kb_wasd", "joy0", "joy1", "joy2", "joy3", "joy4", "joy5"]
## Walking about: seconds between turns, and the keys the clients' players walk with.
const WANDER_TURN := 0.7
const WASD: Array[StringName] = [&"kb_wasd_left", &"kb_wasd_right", &"kb_wasd_up", &"kb_wasd_down"]

var _options := {
	"level": "res://levels/grand_arena.json", "players": 8, "clients": 1, "seconds": 5.0, "bombs": 2.0,
	"port": 25661, "move": 1, "compress": "none",
}
## --compress: ENet's ways of packing packets.
const COMPRESSIONS := {
	"none": ENetConnection.COMPRESS_NONE, "range": ENetConnection.COMPRESS_RANGE_CODER,
	"fastlz": ENetConnection.COMPRESS_FASTLZ, "zlib": ENetConnection.COMPRESS_ZLIB,
	"zstd": ENetConnection.COMPRESS_ZSTD,
}
var _host: NetSession
var _host_game: Game
var _clients: Array[NetSession] = []
var _client_games: Array[Game] = []
var _rng := RandomNumberGenerator.new()
## The host's players, steered from here: player -> the way they walk.
var _walkers: Dictionary = {}
var _wander_wait := 0.0
var _steer_time := 0.0
var _held_key := StringName()


func _ready() -> void:
	_read_options()
	_rng.seed = 1
	GameSettings.save_to_user_file = false
	GameSettings.reset_to_defaults()
	GameSettings.custom_level_path = _options["level"]
	GameSettings.round_countdown = false
	GameSettings.sudden_death_time = 0.0
	GameSettings.debug_invincible = true
	if not COMPRESSIONS.has(_options["compress"]):
		_finish("--compress: one of %s" % ", ".join(COMPRESSIONS.keys()))
		return
	NetSession.compression = COMPRESSIONS[_options["compress"]]
	_run.call_deferred()


func _read_options() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() == 2 and _options.has(parts[0]):
			var old: Variant = _options[parts[0]]
			_options[parts[0]] = int(parts[1]) if old is int else float(parts[1]) if old is float else parts[1]


func _run() -> void:
	var players: int = _options["players"]
	var clients: int = clampi(_options["clients"], 1, NetSession.MAX_MACHINES - 1)
	var on_host := maxi(players - clients, 1)
	var capacity := LevelLibrary.player_capacity(_options["level"])
	if capacity <= 0:
		_finish("Can't read the level %s" % _options["level"])
		return
	if on_host + clients > capacity:
		_finish("%s has room for %d players, not %d" % [_options["level"], capacity, on_host + clients])
		return
	var slots: Array[Dictionary] = []
	for i in mini(on_host, HOST_DEVICES.size()):
		slots.append({ "device": HOST_DEVICES[i], "model": i, "name": "Host %d" % (i + 1) })
	_host = _session("Host", slots)
	if _host.host(_options["port"]) != OK:
		_finish("Can't host on port %d" % _options["port"])
		return
	var rounds: Array[Dictionary] = []
	for i in clients:
		var client := _session("Client%d" % (i + 1),
			[{ "device": "kb_wasd", "model": slots.size() + i, "name": "Client %d" % (i + 1) }] as Array[Dictionary])
		rounds.append({})
		client.round_received.connect(func(data: Dictionary) -> void: rounds[i] = data)
		client.join("127.0.0.1:%d" % _options["port"])
		_clients.append(client)
	if not await _until(func() -> bool: return _host.party.size() == slots.size() + clients, 5.0):
		_finish("The clients didn't all join")
		return
	_host_game = GameScene.instantiate()
	_host_game.session = _host
	_add_in_own_world(_host_game)
	if _options["move"]:
		for player in _host_game.players:
			if player.is_local():
				player.peer = 100 + player.get_player_id()  # (no machine's: it takes the inputs it's given)
				_walkers[player] = Vector2.ZERO
	if not await _until(func() -> bool: return rounds.all(func(data: Dictionary) -> bool: return not data.is_empty()), 5.0):
		_finish("The round didn't reach every client")
		return
	for i in clients:
		var game: Game = GameScene.instantiate()
		game.session = _clients[i]
		game.round_data = rounds[i]
		_add_in_own_world(game)
		_client_games.append(game)
	await _play(SETTLE)
	for session: NetSession in [_host] + _clients:
		session.stats.window = INF  # (one measurement, closed at the end)
		session.stats.enabled = true
	await _play(_options["seconds"])
	for session: NetSession in [_host] + _clients:
		session.stats.window = 0.0
		session.update_stats(0.0)
	_print_reports()
	_finish("")


## Adds a Game in a world of its own (each viewport has its own World2D), as
## on a machine of its own: in one world the host's explosions would touch
## the clients' bombs too, and set them off.
func _add_in_own_world(game: Game) -> void:
	var viewport := SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	viewport.add_child(game)


func _session(session_name: String, slots: Array[Dictionary]) -> NetSession:
	var session := NetSession.new()
	session.name = session_name
	session.same_machine_fast = false  # (measured as if each were far away)
	add_child(session)
	session.set_local_slots(slots)
	return session


## Plays on for `seconds`: the host sets off bombs as it goes, and every
## session measures what's going by (while its stats are on).
func _play(seconds: float) -> void:
	var left := seconds
	var bomb_wait := 0.0
	while left > 0.0:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		left -= delta
		bomb_wait -= delta
		if bomb_wait <= 0.0 and _options["bombs"] > 0.0:
			bomb_wait = 1.0 / _options["bombs"]
			_set_off_a_bomb()
		if _options["move"]:
			_wander(delta)
		for session: NetSession in [_host] + _clients:
			session.update_stats(delta)


## Every WANDER_TURN seconds each player turns a random way: the host's are
## told (as a client's commands would tell them: one a tick), the clients'
## keys change.
func _wander(delta: float) -> void:
	_wander_wait -= delta
	if _wander_wait <= 0.0:
		_wander_wait = WANDER_TURN
		for player: Player in _walkers:
			_walkers[player] = Vector2(Grid.DIRECTIONS[_rng.randi() % Grid.DIRECTIONS.size()])
		if _held_key != StringName():
			Input.action_release(_held_key)
		_held_key = WASD[_rng.randi() % WASD.size()]
		Input.action_press(_held_key)
	var tick := 1.0 / Engine.physics_ticks_per_second
	_steer_time += delta
	while _steer_time >= tick:
		_steer_time -= tick
		for player: Player in _walkers:
			if is_instance_valid(player):
				player.receive_input(PlayerInput.new(_walkers[player]))


## Host: a bomb at a random free tile.
func _set_off_a_bomb() -> void:
	var arena: Arena = _host_game.get_node("Arena")
	for attempt in 30:
		var cell := Vector2i(_rng.randi_range(1, arena.width - 2), _rng.randi_range(1, arena.height - 2))
		if arena.can_place_bomb(cell):
			arena.place_bomb(cell, 2)
			return


func _print_reports() -> void:
	print("\n== %s, %d players (%s), %d client machine(s), %.0f s, %.1f bombs/s, compression %s ==" % [
		_options["level"], _host_game.players.size(), "walking" if _options["move"] else "standing",
		_clients.size(), _options["seconds"], _options["bombs"], _options["compress"]])
	print(_host.stats.report("host"))
	print(_average_sizes(_host.stats.last["sent"], "host sends"))
	print("")
	print(_clients[0].stats.report("client 1"))
	print(_average_sizes(_clients[0].stats.last["sent"], "client 1 sends"))
	var arrived: Array[String] = []
	for client in _clients:
		arrived.append("%.1f" % client.stats.last["received"].get("snapshot", [0.0, 0.0])[1])
	var sent_each: float = _host.stats.last["sent"].get("snapshot", [0.0, 0.0])[1] / _clients.size()
	print("snapshots received a second, by each client (the host sent %.1f to each, of at most %d): %s" % [
		sent_each, roundi(GameSync.SNAPSHOT_RATE), ", ".join(arrived)])


## Each kind's average message size: "label: kind N B, ...".
static func _average_sizes(rates: Dictionary, label: String) -> String:
	var sizes: Array[String] = []
	for kind: String in rates:
		if rates[kind][1] > 0.0:
			sizes.append("%s %d B" % [kind, roundi(rates[kind][0] / rates[kind][1])])
	return "average message, %s: %s" % [label, ", ".join(sizes)]


func _until(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func _finish(problem: String) -> void:
	if problem != "":
		printerr(problem)
	if _held_key != StringName():
		Input.action_release(_held_key)
	for client in _clients:
		client.leave_now()
	if _host:
		_host.leave_now()
	get_tree().quit(1 if problem != "" else 0)
