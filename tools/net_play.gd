extends Node
## Play a round over a bad network, to feel what online play is like when
## the connection is poor. A party's server runs here, and every player is
## a client of it, a machine of its own (a session), each through its own
## bad link (see tools/bad_network.gd: packets held back and lost, both
## ways, by amounts that wander as you play). You play one, and bots play
## the rest, walking about and dropping bombs now and then.
##
##   godot --path . res://tools/net_play.tscn -- [--name=value ...]
##
##   --ping=40-120    each link's round trip, ms (it wanders in this range)
##   --loss=1-5       each link's packets lost each way, % (likewise)
##   --bots=7         how many other players
##   --level=res://levels/grand_arena.json
##   --device=        your controls: kb_arrows, kb_wasd, joy0... (default:
##                    a controller if one is plugged in, else the arrows)
##   --bombs=0.4      each bot's bombs a second, about
##   --mortal         players die and rounds end (by default nobody dies and
##                    there's no sudden death: play as long as you like)
##   --autoplay       your player walks by itself too
##   --seconds=0      quits after this long, saying how it went (0: never)
##   --port=25670     the server's: the links take the ones after it
##
## Until the round starts, what it's doing shows in the middle (and in the
## terminal) - and what went wrong, if it can't start. Then your link's ping
## and loss show at the bottom left; F3 shows every link's, and what goes
## over yours. Leaving the game (the pause menu) quits.
## The match plays by your own match rules, like hosting would, on the
## level given.

const GameScene := preload("res://game/game.tscn")
const BadNetwork := preload("res://tools/bad_network.gd")
## Joining and the round's first message take longer through the links.
const TIMEOUT := 15.0
const REFRESH := 0.25


## A player who walks about at random: a direction for a while - an open
## one, if there's one - and another when it's time or it's stuck, and a
## bomb now and then. Plays through Player.controller, as its machine's
## own controls would.
class Bot:
	const DIRECTIONS: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
	## How long it keeps to a direction (ms), and stands stuck before turning.
	const KEEP := Vector2i(400, 2000)
	const STUCK := 250

	var player: Player
	var bombs_a_second := 0.0
	var _rng := RandomNumberGenerator.new()
	var _direction := Vector2.ZERO
	var _turn_at := 0
	var _last_position := Vector2.INF
	var _moved_at := 0
	var _last := 0

	func _init(bombs: float) -> void:
		bombs_a_second = bombs
		_rng.randomize()

	func controls() -> PlayerInput:
		var now := Time.get_ticks_msec()
		var delta := (now - _last) / 1000.0 if _last > 0 else 0.0
		_last = now
		if not is_instance_valid(player) or not player.is_alive or player.arena == null:
			return PlayerInput.new()
		if player.position.distance_to(_last_position) > 0.5:
			_last_position = player.position
			_moved_at = now
		if now >= _turn_at or now - _moved_at > STUCK:
			_direction = _pick_direction()
			_turn_at = now + _rng.randi_range(KEEP.x, KEEP.y)
			_moved_at = now
		return PlayerInput.new(_direction, _rng.randf() < bombs_a_second * delta)

	func _pick_direction() -> Vector2:
		var open: Array[Vector2] = []
		for direction in DIRECTIONS:
			var cell := player.grid_pos + Vector2i(direction)
			if direction != _direction and player.arena.is_tile_walkable(cell) and not player.arena.has_bomb_at(cell):
				open.append(direction)
		if open.is_empty():
			return DIRECTIONS[_rng.randi() % DIRECTIONS.size()]
		return open[_rng.randi() % open.size()]


var _options := {
	"ping": "40-120", "loss": "1-5", "bots": 7, "level": "res://levels/grand_arena.json", "device": "",
	"bombs": 0.4, "mortal": false, "autoplay": false, "seconds": 0.0, "port": 25670,
}
var _network: BadNetwork
var _server: GameServer
var _you: NetSession
var _sessions: Array[NetSession] = []
## Each session's Game (the round it's showing), and its bot (none for yours
## unless --autoplay).
var _games := {}
var _bots := {}
var _worlds := {}
## The settings this changes, as they were (put back at the end).
var _kept_settings := {}
var _label: Label
## What it's doing until the round starts, big in the middle.
var _stage: Label
var _details := false
var _refresh := 0.0
var _started_at := 0
## How long each frame took, seconds (real time - not the smoothed delta).
var _frames: Array[float] = []
var _frame_at := 0
var _quitting := false
## Your player's corrections (the host saw it elsewhere than predicted -
## see Player.reconcile): how far each moved it, px, and what was left of
## them last frame.
var _corrections: Array[float] = []
var _offset := 0.0


func _ready() -> void:
	_read_options()
	_make_label()
	_say("Starting...")
	var pings := _range_of("ping")
	var losses := _range_of("loss") / 100.0
	if pings.x < 0.0 or losses.x < 0.0 or losses.y >= 1.0:
		_finish("--ping and --loss take ranges such as 40-120 and 1-5")
		return
	for key in ["debug_invincible", "sudden_death_time"]:
		_kept_settings[key] = GameSettings.get(key)
	if not _options["mortal"]:
		GameSettings.debug_invincible = true
		GameSettings.sudden_death_time = 0.0
	_run.call_deferred(pings, losses)


func _exit_tree() -> void:
	if _network:
		_network.stop()
	for key: String in _kept_settings:
		GameSettings.set(key, _kept_settings[key])
	for session in _sessions:
		session.leave_now()
	if _server:
		_server.stop(true)
	if not _quitting:
		get_tree().quit()  # (left the game: the tool is done)


func _read_options() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if not _options.has(parts[0]):
			printerr("Unknown option %s" % arg)
			continue
		var old: Variant = _options[parts[0]]
		if old is bool:
			_options[parts[0]] = parts.size() == 1 or parts[1] in ["1", "true", "yes"]
		elif parts.size() == 2:
			_options[parts[0]] = int(parts[1]) if old is int else float(parts[1]) if old is float else parts[1]


## An option's range ("40-120", or one number for no range) - (-1, -1) if
## it isn't one.
func _range_of(key: String) -> Vector2:
	var parts := str(_options[key]).split("-")
	if parts.size() > 2 or not Array(parts).all(func(part: String) -> bool: return part.is_valid_float()):
		return -Vector2.ONE
	var low := parts[0].to_float()
	var high := parts[-1].to_float()
	return Vector2(minf(low, high), maxf(low, high))


func _run(pings: Vector2, losses: Vector2) -> void:
	var bots: int = clampi(_options["bots"], 1, NetSession.MAX_MACHINES - 1)
	var level: String = _options["level"]
	var capacity := LevelLibrary.player_capacity(level)
	if capacity <= 0:
		_finish("Can't read the level %s" % level)
		return
	if bots + 1 > capacity:
		_finish("%s has room for %d players, not %d" % [level, capacity, bots + 1])
		return
	var port: int = _options["port"]
	_say("Opening a server on port %d..." % port)
	_server = GameServer.new()
	_server.name = "GameServer"
	add_child(_server)
	_server.session.same_machine_fast = false  # (each machine as far away as its link makes it)
	if _server.start(port) != OK:
		_finish("Can't open a server on port %d" % port)
		return
	_network = BadNetwork.new()
	for i in bots + 1:
		if _network.add_link("You" if i == 0 else "Bot %d" % i, port + 1 + i, port, pings, losses) == null:
			_finish("Can't open port %d for a link" % (port + 1 + i))
			return
	_network.start()

	_you = _session("You", _your_device(), 0)
	if _options["autoplay"]:
		_bots[_you] = Bot.new(_options["bombs"])
	_say("Joining it, through your link...")
	_you.join("127.0.0.1:%d" % (port + 1))
	if not await _until(func() -> bool: return _you.is_owner()):  # (the first to join owns the room)
		_finish("Couldn't join the server through your link")
		return
	for i in bots:
		var session := _session("Bot %d" % (i + 1), Lobby.NO_DEVICE, i + 1)
		_bots[session] = Bot.new(_options["bombs"])
		var world := SubViewport.new()  # (a world of its own, nobody sees: see Game.is_server)
		world.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(world)
		_worlds[session] = world
		session.join("127.0.0.1:%d" % (port + 2 + i))
	if not await _until(func() -> bool: return _server.session.party.size() == bots + 1,
			func() -> String: return "Bots joining: %d of %d in..." % [_server.session.party.size() - 1, bots]):
		_finish("Not every bot could join (%d of %d did)" % [_server.session.party.size() - 1, bots])
		return
	var custom := {}
	if not level.begins_with("res://"):
		custom[level] = FileAccess.get_file_as_string(level)
	_you.send_request("start_match", { "levels": [level], "wins": 99, "shuffle": false,
		"level_rules": GameSettings.match_level_rules, "settings": Game.changed_match_settings(), "custom": custom })
	print("Playing %s with %d bots - each link: ping %d-%d ms, loss %.0f-%.0f%% each way%s" % [
		level, bots, pings.x, pings.y, losses.x * 100.0, losses.y * 100.0, "" if _options["mortal"] else " (nobody dies)"])
	_say("Starting the round...")
	if not await _until(func() -> bool: return _games.size() == bots + 1):
		_finish("The round didn't reach everyone")
		return
	_started_at = Time.get_ticks_msec()


func _session(session_name: String, device: String, model: int) -> NetSession:
	var session := NetSession.new()
	session.name = session_name
	session.same_machine_fast = false
	add_child(session)
	session.set_local_slots([{ "device": device, "model": model, "name": session_name }] as Array[Dictionary])
	session.round_received.connect(func(data: Dictionary) -> void: _show_round.call_deferred(session, data))
	_sessions.append(session)
	return session


func _your_device() -> String:
	if _options["device"] != "":
		return _options["device"]
	var joypads := Controls.connected_joypads()
	return Controls.joypad_device(joypads[0]) if not joypads.is_empty() else "kb_arrows"


## The server started a round: `session` shows it - yours here, a bot's in
## its own world, where nobody sees or hears it.
func _show_round(session: NetSession, data: Dictionary) -> void:
	if is_instance_valid(_games.get(session)):
		(_games[session] as Game).free()
	var game: Game = GameScene.instantiate()
	game.session = session
	game.round_data = data
	if session == _you:
		add_child(game)
		_stage.visible = false
	else:
		game.is_server = true  # (no sound, music or effects - nobody's there)
		(_worlds[session] as SubViewport).add_child(game)
	_games[session] = game
	var bot: Bot = _bots.get(session)
	if bot:
		for player in game.players:
			if player.is_local():
				bot.player = player
				player.controller = bot.controls


## Waits until `condition` - false if it took longer than `seconds`.
## `progress`: what to say meanwhile (text), if anything.
func _until(condition: Callable, progress := Callable(), seconds := TIMEOUT) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > deadline or not is_inside_tree():
			return false
		if progress.is_valid() and progress.call() != _stage.text:
			_say(progress.call())
		await get_tree().process_frame
	return true


func _process(delta: float) -> void:
	if _started_at > 0:
		var now := Time.get_ticks_usec()
		if _frame_at > 0:
			_frames.append((now - _frame_at) / 1e6)
		_frame_at = now
		var seconds: float = _options["seconds"]
		if seconds > 0.0 and Time.get_ticks_msec() - _started_at >= seconds * 1000.0:
			print(_summary())
			_finish("")
			return
	_watch_corrections()
	if _you and _details:
		_you.update_stats(delta)
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH
		_label.text = _status()


## A correction shows as a jump in what's left to fade out (Player._offset).
func _watch_corrections() -> void:
	var game: Game = _games.get(_you)
	if not is_instance_valid(game):
		return
	for player in game.players:
		if player.is_local():
			var offset: float = player._offset.length() if player.predicted else 0.0
			if offset > _offset + 0.5:
				_corrections.append(offset - _offset)
			_offset = offset
			return


func _corrections_line() -> String:
	var minutes := maxf((Time.get_ticks_msec() - _started_at) / 60000.0, 1.0 / 60.0) if _started_at > 0 else 1.0
	var sizes := _corrections.duplicate()
	sizes.sort()
	return "Your corrections: %d (%.0f a minute)%s" % [sizes.size(), sizes.size() / minutes,
		", %.1f px typically, %.1f px the largest" % [sizes[sizes.size() / 2], sizes[-1]] if not sizes.is_empty() else ""]


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F3:
		_details = not _details
		if _you:
			_you.stats.enabled = _details
		_refresh = 0.0


func _make_label() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "monospace"])
	_label.add_theme_font_override("font", mono)
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.6))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_label)
	_stage = Label.new()
	_stage.add_theme_font_size_override("font_size", 32)
	_stage.add_theme_color_override("font_outline_color", Color.BLACK)
	_stage.add_theme_constant_override("outline_size", 8)
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_stage)


func _say(text: String) -> void:
	_stage.text = text
	print(text)


func _status() -> String:
	if _network == null or _network.links.is_empty():
		return "Starting..."
	var you := _network.links[0]
	var text := "Your link: ping %3d ms  loss %4.1f%% each way   (F3: more)" % [you.ping, you.loss * 100.0]
	if not _details:
		return text
	var lines: Array[String] = [text, ""]
	for link in _network.links:
		lines.append(_link_line(link))
	lines.append(_corrections_line())
	lines.append("")
	lines.append(_you.stats.report("You, as your machine has it"))
	return "\n".join(lines)


func _link_line(link: BadNetwork.Link) -> String:
	var all := link.relayed + link.dropped
	return "%-6s ping %3d ms  loss %4.1f%%   %6d packets, %4.1f%% lost so far" % [
		link.name, link.ping, link.loss * 100.0, all, 100.0 * link.dropped / maxi(all, 1)]


func _summary() -> String:
	var sorted := _frames.duplicate()
	sorted.sort()
	var average := 0.0
	for frame in _frames:
		average += frame
	average /= maxi(_frames.size(), 1)
	var lines: Array[String] = ["Frames: %d, %.1f ms on average, %.1f ms at the 99th percentile, %.1f ms the longest" % [
		_frames.size(), average * 1000.0, sorted[int(sorted.size() * 0.99)] * 1000.0, sorted[-1] * 1000.0]]
	for link in _network.links:
		lines.append(_link_line(link))
	lines.append(_corrections_line())
	lines.append(_late_line())
	return "\n".join(lines)


## How often the host ran out of the players' commands (see InputQueue):
## ticks it carried them on by a guess, and ticks they stood still - for all
## of them, a minute.
func _late_line() -> String:
	if not _server or not is_instance_valid(_server.game):
		return "Late commands: (no game)"
	var minutes := maxf((Time.get_ticks_msec() - _started_at) / 60000.0, 1.0 / 60.0) if _started_at > 0 else 1.0
	var guessed := 0
	var stalled := 0
	for player in _server.game.players:
		if is_instance_valid(player):
			guessed += player.remote_input.guessed_ticks
			stalled += player.remote_input.stalled_ticks
	return "Late commands, all players: guessed %d ticks (%.0f a minute), stood still %d (%.0f a minute)" % [
		guessed, guessed / minutes, stalled, stalled / minutes]


## Done - or, `problem`, it can't go on. In a window, the problem stays up
## (and the window open) to be read; headless, or timed, it quits.
func _finish(problem: String) -> void:
	if problem == "" or DisplayServer.get_name() == "headless" or _options["seconds"] > 0.0:
		if problem != "":
			printerr(problem)
		_quitting = true
		get_tree().quit(1 if problem != "" else 0)
		return
	printerr(problem)
	_stage.text = "Couldn't start: %s\n\n(close the window to quit)" % problem
	_stage.visible = true
