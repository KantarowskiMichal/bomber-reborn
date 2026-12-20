class_name Game
extends Node2D
## Runs one round: builds the arena, spawns the players, watches for a winner
## and shows the result. Match bookkeeping lives in the MatchState autoload.
##
## Who plays comes from the Lobby autoload (1-8 players, each with a device
## and a model).
##
## Starting a round: a 3-2-1-GO countdown (GameSettings.round_countdown, not
## in the Test Arena); players can't move or drop bombs until GO, and the
## battle music starts with it.
##
## Pausing is for everyone: Escape or a controller's Start opens the pause
## menu, which says whose controller paused.
##
## Waiting for players (wait_for_players): the game pauses for everyone with a
## DisconnectOverlay until they're back, or until someone chooses to continue
## without them. Online that's for a machine whose connection dropped (they
## reconnect); in local play also for an unplugged controller - online, an
## unplugged controller doesn't stop everyone.
##
## Ending a round: once at most one player is alive, the game waits
## GameSettings.draw_window seconds. If the last players all die within that
## window of each other, it's a draw between them; otherwise the survivor wins.
##
## Online (see GameSync): the host runs the round as above and tells the
## clients about it; a client's Game (round_data set) shows the round the
## host sent - the same level, seed and players - and decides nothing: deaths,
## round ends, pausing and moving on all come from the host. Pausing,
## continuing etc. are requests to the host, which does them for everyone.
## The room's owner (NetSession.owner_peer) also takes everyone back to the
## lobby, and moves a match on to its next round. Hosting runs a GameServer, whose Game nobody watches (is_server):
## it decides the round and tells every machine - the host's own too, which
## plays as a client like everyone else.
##
## Which level is played:
##   round_data         -> the level the host sent (online, on a client)
##   test_mode          -> the Test Arena sandbox (TestLevel) - or with
##                         large_test, the extra large one, played solo
##   MatchState.active  -> the match's current level
##   otherwise          -> GameSettings.custom_level_path ("" = random arena)

## Seconds before a match automatically moves on to the next round.
const AUTO_ADVANCE_DELAY := 4.0
## Letting death animations finish (GameSettings.finish_death_animations):
## the pause after everything has landed, and the longest it may all take.
const AFTER_ANIMATIONS_DELAY := 0.5
const MAX_ANIMATIONS_WAIT := 8.0
const PlayerScene := preload("res://game/player/player.tscn")

## Server (is_server): the round is over and the server moves on - to
## &"next_round" (the match's next), &"restart" (a quick game, again) or
## &"party" (everyone back to the lobby).
signal round_closed(next: StringName)

## Play the Test Arena sandbox instead of a real level (set in test_game.tscn).
@export var test_mode := false
## Nobody watches this game: it's a GameServer's. It decides the round and
## tells every machine, but plays no sound or music, and moves on through
## the server (round_closed) instead of changing screens.
var is_server := false
## With test_mode: the extra large Test Arena (TestLevel.create_large),
## played solo - the first player in the Lobby, with dummies that stand
## still in the corners (to blow up, and for the radar to point to). Set in
## test_game_large.tscn.
@export var large_test := false

var players: Array[Player] = []
## The network session the game runs in (Net unless a test gives its own).
var session: NetSession = null
## Online, on a client: the round as the host sent it (see
## _round_data_for_clients). Empty when this machine runs the round.
var round_data: Dictionary = {}
## The round's random seed: the random arena, power-up drops, tie-breaks and
## death effects all come from it (see Arena.rng). Online, the host picks it.
var round_seed := 0
## False during the countdown: players are waiting for GO.
var round_started := false
var game_over := false:
	set(value):
		game_over = value
		if _touch_controls:
			_touch_controls.playing = not game_over  # (the results go on with a tap)
## Who won the round: one player, several (a draw), or empty while running.
var round_winners: Array[Player] = []

## Game time in seconds (stops while paused). Used to time deaths.
var _elapsed := 0.0
## When each dead player died, in _elapsed time.
var _death_times: Dictionary = {}  # Player -> float
var _decision_scheduled := false

@onready var _arena: Arena = $Arena
@onready var _players_root: Node2D = $Players
## What this machine shows of the arena (see GameCamera).
@onready var camera: GameCamera = $Camera2D
@onready var _score_hud: ScoreHud = $ScoreHud
@onready var _player_panels: PlayerPanels = $PlayerPanels
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _round_result: RoundResult = $RoundResult
@onready var _disconnect_overlay: DisconnectOverlay = _create_disconnect_overlay()

var _sync: GameSync = null
## The on-screen controls, if a player here plays on the touchscreen.
var _touch_controls: TouchControls = null
## Sudden death (null if off this round), and its clock on screen.
var _sudden_death: SuddenDeath = null
var _sudden_death_hud: SuddenDeathHud = null
var _level: LevelData
## Host: the level's file if it's one of the game's own, as loaded (clients
## have those too: the round tells them just which) - "" for a custom one.
var _builtin_level_path := ""
## Client: already asked the host to play again / move on.
var _requested := false

## Players the game is paused for, and why (see wait_for_players).
## reason -> Array[Player]; a player can be waited for for several reasons.
var _waiting: Dictionary = {}
## The round is decided and the death animations are finishing (see
## _finish_death_animations).
var _finishing := false


func _ready() -> void:
	if session == null:
		session = Net
	if round_data.is_empty() and session == Net and Net.has_pending_round():
		round_data = Net.take_pending_round()
	if is_client():
		round_seed = round_data["seed"]
		_apply_host_match_state(round_data["match"])
	elif round_seed == 0:
		round_seed = randi()
	_arena.seed_random(round_seed)
	_arena.authority = not is_client()
	_arena.is_server = is_server
	var party: Array = _party()
	if MatchState.active and not is_client():
		# Scores follow the players, whoever left the party since last round.
		MatchState.use_roster(party.map(func(slot: Dictionary) -> int: return slot["model"]))
	_level = _client_level() if is_client() else _create_level()
	# The level's own rules, if it has some, for this round (a client gets
	# the host's rules, these included, with the round).
	if not is_client() and not test_mode:
		GameSettings.apply_level_rules(_level.settings if _plays_by_level_rules() else {})
	_arena.build(_level)
	_arena.clone_added.connect(_on_clone_added)
	if test_mode:
		if large_test:
			TestLevel.spawn_large_powerups(_arena)
		else:
			TestLevel.spawn_powerups(_arena)

	var spawn_cells := _arena.get_spawn_cells(party.size())
	if not large_test:  # (solo: the player starts in the pickup hall)
		spawn_cells = shuffled_spawns(spawn_cells, round_seed)
	for i in party.size():
		_spawn_player(i, party[i], spawn_cells[i])

	camera.setup(_arena, players, _level.extra_large, _hud_top)
	camera.fit()
	if is_server:
		_show_nothing()
	else:
		var radar := RadarHud.new()
		radar.name = "RadarHud"
		radar.players = players.duplicate()  # (and the clones, as they come - see _on_clone_added)
		radar.top_of_room = _hud_top
		add_child(radar)
		if players.any(func(player: Player) -> bool: return player.is_local() and Controls.is_touch(player.device)):
			_touch_controls = TouchControls.new()
			_touch_controls.name = "TouchControls"
			_touch_controls.top_of_room = func() -> float:
				var bar: Control = _score_hud.get_node_or_null("Bar")
				return bar.get_global_rect().end.y if _score_hud.visible and bar else 0.0
			add_child(_touch_controls)

	_player_panels.setup(players, Vector2i(_arena.width, _arena.height), MatchState.active)
	_score_hud.visible = MatchState.active
	if MatchState.active:
		_score_hud.refresh(players)
	_setup_sudden_death()
	# Again once the HUD at the top has its size (see _hud_top), and whenever
	# the window changes shape.
	camera.fit.call_deferred()
	get_viewport().size_changed.connect(camera.fit)

	_pause_menu.quit_requested.connect(_on_quit_requested)
	if SceneRouter.is_playtesting() and not test_mode and not session.is_online():
		_pause_menu.show_editor_button()
		_pause_menu.editor_requested.connect(SceneRouter.back_to_editor)
		_round_result.show_editor_hint = true
	_pause_menu.closed.connect(_keep_paused_while_waiting)
	_disconnect_overlay.continue_without_requested.connect(_continue_without_missing)
	Controls.devices_changed.connect(_check_devices)
	_check_devices.call_deferred()  # someone's controller may be unplugged already
	_round_result.continue_requested.connect(_on_continue_requested)
	_round_result.menu_requested.connect(_on_menu_requested)
	_round_result.restart_requested.connect(_on_restart_requested)
	_round_result.pause_requested.connect(func() -> void: _request_pause(""))
	_round_result.keys_allowed = func() -> bool:
		return not _pause_menu.visible and not _disconnect_overlay.visible
	_round_result.continue_allowed = func() -> bool:
		return not is_client() or session.is_owner()  # (asked live: the owner can change)

	if session.is_online() and not test_mode:
		_sync = GameSync.new()
		_sync.name = "GameSync"
		_sync.setup(self, _arena, session, is_client())
		add_child(_sync)
		_pause_menu.request_resume = true
		_pause_menu.resume_requested.connect(session.send_request.bind("resume", null))
		# The owner takes everyone back to the lobby (nobody is disconnected).
		_pause_menu.set_menu_button_text("Quit to Lobby" if session.is_owner() else "Leave Lobby")
		_round_result.set_menu_button_text("Back to Lobby")
		if not is_client():
			session.send_event("round", _round_data_for_clients(party))
		else:
			session.state_changed.connect(_on_session_state_changed)

	if not is_server:
		Audio.stop_music()
	var rejoin_state: Dictionary = round_data.get("state", {})
	if not rejoin_state.is_empty():
		_apply_rejoin_state(rejoin_state)
	if rejoin_state.get("started", false):
		_start_round()  # reconnected mid-round: it's already going
	elif test_mode or not GameSettings.round_countdown:
		if not is_client():
			_start_round()
	else:
		_start_countdown()


## A server's game: nobody watches it. Nothing is drawn - the world and the
## backdrop hidden (the HUD stays: the round's flow goes through it, and it
## only draws when it changes), the camera still; no radar.
func _show_nothing() -> void:
	visible = false
	($Backdrop as CanvasLayer).visible = false
	_player_panels.visible = false
	GameClock.stop_processing(_player_panels)  # (it shows itself as the settings say)
	GameClock.stop_processing(camera)


func _process(delta: float) -> void:
	_elapsed += delta
	if _sudden_death_hud:
		_sudden_death_hud.show_time(_sudden_death.time_left)


func _unhandled_input(event: InputEvent) -> void:
	# Only reached while the game is running - this node stops when paused.
	# Escape or a controller's Start (not B: players press buttons mid-round).
	if event.is_action_pressed("pause") and not game_over:  # the results handle their own keys
		get_viewport().set_input_as_handled()
		_request_pause(_who_paused(event))


func _request_pause(paused_by: String) -> void:
	if _sync:
		session.send_request("pause", paused_by)  # the host pauses everyone
	else:
		_pause_menu.open(paused_by)


## Quick Game over: Space / A plays again (online, the host restarts it for
## everyone).
func _on_restart_requested() -> void:
	if is_client():
		if not _requested:
			_requested = true
			session.send_request("restart")
	else:
		_restart()


# =============================================================================
# SETUP
# =============================================================================

## True for a client's Game (online): it only shows the host's round.
func is_client() -> bool:
	return not round_data.is_empty()


## The Game `node` is in (it, or one of its parents) - null if none.
static func of(node: Node) -> Game:
	while node and not node is Game:
		node = node.get_parent()
	return node as Game


## Whether someone watches what `node` shows: not in a server's Game
## (is_server) - its menus run, but nobody sees or hears them.
static func is_watched(node: Node) -> bool:
	var game := of(node)
	return game == null or not game.is_server


## Who plays: the party online (everyone's players), the Lobby offline.
func _party() -> Array:
	if is_client():
		return round_data["party"]
	if test_mode and large_test:
		return large_test_party()
	return session.party if session.is_online() else Lobby.players


## The large Test Arena's players: the first in the Lobby, and a dummy for
## each corner - each "on a machine of its own" that sends nothing, so they
## stand still and the camera still follows the player (see GameCamera.follows_players).
static func large_test_party() -> Array:
	var party: Array = [Lobby.players[0]]
	var model := 0
	for i in TestLevel.LARGE_DUMMIES.size():
		while model == Lobby.players[0]["model"]:
			model += 1
		party.append({ "peer": DUMMY_PEER + i, "device": Lobby.NO_DEVICE, "model": model % PlayerModels.count(),
			"name": "Dummy %d" % (i + 1) })
		model += 1
	return party


## The large Test Arena's dummies' machines (none of them real).
const DUMMY_PEER := 1000


## What a client needs to show this round: the seed, the players, the match
## rules and score, and the level - which of the game's own it is (with a
## check it's the same as theirs), or the whole of a custom one (those are
## only on the host). See round_level.
func _round_data_for_clients(party: Array) -> Dictionary:
	var data := _round_data_without_level(party)
	if _builtin_level_path != "":
		data["level_path"] = _builtin_level_path
		data["level_hash"] = _level.to_dict().hash()
	else:
		data["level"] = _level.to_dict()
	return data


## The round's data (see _round_data_for_clients) but its level. Of the
## match settings only those not at their defaults go (see
## changed_match_settings).
func _round_data_without_level(party: Array) -> Dictionary:
	return {
		"seed": round_seed,
		"party": party,
		"settings": changed_match_settings(),
		"match": {
			"active": MatchState.active, "levels": MatchState.levels, "index": MatchState.current_index,
			"scores": MatchState.scores, "wins_needed": MatchState.wins_needed,
		},
	}


## The match settings that aren't at their defaults - what goes to another
## machine, which takes the defaults for the rest (see use_match_settings).
static func changed_match_settings() -> Dictionary:
	var settings := {}
	for key in SettingsCatalog.keys(SettingsCatalog.MATCH):
		var value: Variant = GameSettings.get(key)
		if value != GameSettings.DEFAULTS.get(key):
			settings[key] = value
	return settings


## Plays by match settings another machine sent (see changed_match_settings):
## those, and the defaults for the rest.
static func use_match_settings(settings: Variant) -> void:
	var sent: Dictionary = settings if settings is Dictionary else {}
	for key in SettingsCatalog.keys(SettingsCatalog.MATCH):
		if GameSettings.DEFAULTS.has(key):
			var value: Variant = sent.get(key, GameSettings.DEFAULTS[key])
			if GameSettings.get(key) != value:
				GameSettings.set(key, value)


## The level a round's data says (see _round_data_for_clients): sent whole,
## or one of the game's own - null if this machine's copy of it isn't the
## host's (or it has none).
static func round_level(data: Dictionary) -> LevelData:
	if data.has("level"):
		return LevelData.from_dict(data["level"])
	var path := str(data.get("level_path", ""))
	if not path.begins_with("res://"):
		return null
	var level := LevelData.load_file(path)
	if level == null or level.to_dict().hash() != data.get("level_hash"):
		return null
	return level


## Client: the round's level (see round_level). One this machine has another
## copy of was asked for whole before the round loaded (Net._on_round_received).
func _client_level() -> LevelData:
	var level := round_level(round_data)
	if level == null:
		Log.error("Game", "This machine's %s isn't the host's - playing %s" % [round_data.get("level_path"),
			LevelLibrary.DEFAULT_LEVEL])
		level = LevelData.load_file(LevelLibrary.DEFAULT_LEVEL)
	return level


## Sudden death for this round (not in the Test Arena), with its clock on
## screen - under the score bar in a match.
func _setup_sudden_death() -> void:
	if test_mode or not SuddenDeath.is_enabled():
		return
	_create_sudden_death()


func _create_sudden_death() -> void:
	_sudden_death = SuddenDeath.new()
	_sudden_death.name = "SuddenDeath"
	_sudden_death.setup(_arena, not is_client())
	_arena.add_child(_sudden_death)
	_sudden_death.started.connect(_on_sudden_death_started)
	_sudden_death_hud = SuddenDeathHud.new()
	_sudden_death_hud.name = "SuddenDeathHud"
	add_child(_sudden_death_hud)
	_sudden_death_hud.show_time(_sudden_death.time_left)
	var bar: PanelContainer = _score_hud.get_node_or_null("Bar")
	if _score_hud.visible and bar:
		_sudden_death_hud.dock_in(bar)


## Debug menu (see DebugMenu): starts sudden death's `scenario` now - in
## the Test Arena, or with sudden death off, too. Only on the host (or
## offline), and once a round: returns why it can't, or "" if it started.
func debug_start_sudden_death(scenario: SuddenDeath.Scenario) -> String:
	if is_client():
		return tr("Only the host can start it.")
	if game_over:
		return tr("The round is over.")
	if _sudden_death and _sudden_death.scenario >= 0:
		return tr("Sudden death has already started this round.")
	if not _sudden_death:
		_create_sudden_death()
	_sudden_death.start_clock()
	_sudden_death.begin(scenario)
	return ""


func _on_sudden_death_started(scenario: SuddenDeath.Scenario) -> void:
	_sudden_death_hud.show_started(scenario)
	if _sync:
		_sync.send("sudden_death", scenario)


## Host: the round as it is now, for a machine that reconnected: the
## level with its broken blocks, power-ups on the ground, bombs, who's out.
func round_data_for_rejoin() -> Dictionary:
	var data := _round_data_without_level(_party())
	var level := LevelData.from_dict(_level.to_dict())
	for x in level.width:
		for y in level.height:
			var cell := Vector2i(x, y)
			if level.get_tile(cell, LevelData.Layer.SOLID) == LevelData.Tile.SOFT_BLOCK \
					and _arena.get_cell_type(cell) != Arena.CellType.SOFT_BLOCK:
				level.clear_layer(cell, LevelData.Layer.SOLID)  # broken: its floor's left
			if level.get_tile(cell, LevelData.Layer.SOLID) == LevelData.Tile.POWERUP:
				level.clear_layer(cell, LevelData.Layer.SOLID)  # the power-ups now are in "state"
			if _arena.is_hole(cell) and level.get_tile(cell, LevelData.Layer.FLOOR) != LevelData.Tile.HOLE:
				level.set_tile(cell, LevelData.Tile.EMPTY)  # fallen into the void, and all on it
				level.set_tile(cell, LevelData.Tile.HOLE)
	data["level"] = level.to_dict()
	var bombs: Array = []
	for bomb in _arena.all_bombs():
		bombs.append({ "id": bomb.net_id, "cell": bomb.grid_pos, "range": bomb.explosion_range,
			"color": bomb.get_color(), "fuse": bomb.fuse_left(), "quiet": true })
	data["state"] = {
		"started": round_started,
		"out": players.filter(func(p: Player) -> bool: return not p.team_in_round()).map(func(p: Player) -> int: return p.get_player_id()),
		"powerups": _arena.powerups.keys().map(func(cell: Vector2i) -> Array: return [cell, _arena.powerups[cell].type]),
		"bombs": bombs,
		"sudden_death": [_sudden_death.time_left, _sudden_death.scenario] if _sudden_death else [],
	}
	return data


## Host: sudden death's moving parts, for clients' snapshots ({} if none).
func sudden_death_snapshot() -> Dictionary:
	return _sudden_death.snapshot() if _sudden_death else {}


## Client: sudden death's moving parts, where the host has them.
func apply_sudden_death_snapshot(data: Dictionary) -> void:
	if _sudden_death and not data.is_empty():
		_sudden_death.apply_snapshot(data)


## Client (reconnected): catches up with the round as the host has it now.
func _apply_rejoin_state(state: Dictionary) -> void:
	for player_id: int in state["out"]:
		var player := _arena.get_player_by_id(player_id)
		if player:
			player.leave_round()
	for entry: Array in state["powerups"]:
		_arena.spawn_powerup(entry[0], entry[1])
	for bomb: Dictionary in state["bombs"]:
		_arena.apply_event("bomb", bomb)
	var sudden: Array = state.get("sudden_death", [])
	if _sudden_death and not sudden.is_empty():
		_sudden_death.time_left = sudden[0]
		if sudden[1] >= 0:
			_sudden_death.begin(sudden[1])


## Client: the connection to the host dropped - we're trying to get back in.
func _on_session_state_changed() -> void:
	if session.state == NetSession.State.RECONNECTING:
		_disconnect_overlay.set_button_text("Leave Lobby")
		_disconnect_overlay.open(tr("Lost connection to the host - reconnecting..."))


## Client: the match as the host has it (for the score bar and results).
static func _apply_host_match_state(data: Dictionary) -> void:
	MatchState.active = data["active"]
	MatchState.levels.assign(data["levels"])
	MatchState.current_index = data["index"]
	MatchState.scores = data["scores"]
	MatchState.wins_needed = data["wins_needed"]


## Whether the level's own rules (LevelData.settings) are played by: in a
## match if the match setup says so; always in the editor's playtest.
func _plays_by_level_rules() -> bool:
	return GameSettings.match_level_rules if MatchState.active else true


func _exit_tree() -> void:
	if not is_client():
		GameSettings.clear_level_rules()  # the next round applies its own level's


func _create_level() -> LevelData:
	if test_mode:
		return TestLevel.create_large() if large_test else TestLevel.create()

	var path := MatchState.current_level_path() if MatchState.active else GameSettings.custom_level_path
	if path != "":
		var level := LevelData.load_file(path)
		if level:
			_builtin_level_path = path if path.begins_with("res://") else ""
			return level
		Log.warn("Game", "Could not load level %s - playing %s" % [path, LevelLibrary.DEFAULT_LEVEL])
	_builtin_level_path = LevelLibrary.DEFAULT_LEVEL
	return LevelData.load_file(LevelLibrary.DEFAULT_LEVEL)


## Who starts where: the spawn points (1 to the number of players - see
## Arena.get_spawn_cells) dealt out at random - the same way on every
## machine, from the round's seed (and without touching the round's own
## random numbers).
static func shuffled_spawns(cells: Array[Vector2i], seed_value: int) -> Array[Vector2i]:
	var shuffled := cells.duplicate()
	var dealer := RandomNumberGenerator.new()
	dealer.seed = hash([seed_value, "spawns"])
	for i in range(shuffled.size() - 1, 0, -1):
		var j := dealer.randi_range(0, i)
		var swap: Vector2i = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = swap
	return shuffled


## slot is a Lobby entry: { "device": String, "model": int, "name": String, "outfit": Dictionary }.
func _spawn_player(index: int, slot: Dictionary, cell: Vector2i) -> void:
	var player: Player = PlayerScene.instantiate()
	player.player_id = index + 1
	player.device = slot["device"]
	player.peer = slot.get("peer", Net.HOST_PEER)
	player.session = session
	player.replicated = is_client()
	player.custom_name = slot.get("name", "")
	player.name = "Player%d" % (index + 1)
	player.arena = _arena
	_players_root.add_child(player)

	player.spawn_at(cell)
	player.set_model(slot["model"])
	player.set_outfit(slot.get("outfit", {}))
	player.apply_starting_stats()
	player.bomb_placed.connect(_on_player_bomb_placed.bind(player))
	player.died.connect(_on_player_died)

	_arena.register_player(player)
	players.append(player)


## How far down the screen the HUD at the top reaches (the match score bar,
## with the round clock in it - or the clock's own pill outside a match),
## plus a small gap - 0 if there's none.
func _hud_top() -> float:
	const GAP := 6.0
	var top := 0.0
	if _score_hud.visible:
		var bar: Control = _score_hud.get_node_or_null("Bar")
		if bar:
			top = bar.get_global_rect().end.y
	if _sudden_death_hud:
		top = maxf(top, _sudden_death_hud.get_bottom())
	return top + GAP if top > 0.0 else 0.0


## Holds the players and counts down; GO! starts the round.
func _start_countdown() -> void:
	for player in players:
		player.controls_enabled = false
	var countdown := RoundCountdown.new()
	countdown.name = "RoundCountdown"
	countdown.arena = _arena
	add_child(countdown)
	if not is_client():  # a client starts when the host says "go"
		countdown.finished.connect(_start_round)
	countdown.start()


func _start_round() -> void:
	if round_started:
		return
	round_started = true
	for player in players:
		player.controls_enabled = true
	if not is_client():
		_give_starting_pickups()
		_arena.airdrops.start()
		_arena.start_storms()
	_arena.bridges.start()
	if not is_client():
		_arena.spawners.start()
		_arena.vents.start()
	if _sudden_death:
		_sudden_death.start_clock()
	if not is_server:
		Audio.play_battle_music()
	if _sync:
		_sync.send("go")


## Host, at GO: every player gets what the match rules say they start the
## round with (GameSettings.start_curse, start_blessing, start_item) - that
## one, or a random one by the crates' chances - and its time starts now;
## and their clones (GameSettings.starting_clones), who get the same.
func _give_starting_pickups() -> void:
	for player in players:
		if not is_instance_valid(player) or not player.is_alive:
			continue
		for i in mini(GameSettings.starting_clones, maxi(GameSettings.clone_max, 1)):
			_arena.clone_player(player)
		for body in player.bodies():
			for setting: String in ["start_curse", "start_blessing", "start_item"]:
				var type := _starting_pickup(setting)
				if type < 0:
					continue
				if Powerup.is_curse(type):
					body.apply_curse(Powerup.curse_of(type))
				elif Powerup.is_blessing(type):
					body.apply_blessing(Powerup.blessing_of(type))
				elif Powerup.is_item(type):
					body.items.take(Powerup.item_of(type))


## The pickup a start_* setting gives: its Powerup.Type, a random one of
## its kind (START_RANDOM), or -1 (START_NONE).
func _starting_pickup(setting: String) -> int:
	var value: int = GameSettings.get(setting)
	if value != GameSettings.START_RANDOM:
		return value if value >= 0 else -1
	var roll := _arena.rng.randf()
	match setting:
		"start_curse":
			return Powerup.roll_curse(roll)
		"start_blessing":
			return Powerup.roll_from(Powerup.blessing_weights(), roll)
		_:
			return Powerup.roll_from(Powerup.item_weights(), roll)


# =============================================================================
# ONLINE ROUND FLOW
# =============================================================================

## Host: a machine asks for something (see GameSync). The host's own asks
## come through here too, so everyone sees the same.
func handle_request(peer: int, kind: String, data: Variant) -> void:
	if kind == "whole_round":
		# (their copy of the level isn't ours - see Net._on_round_received)
		session.send_event_to(peer, "round", round_data_for_rejoin())
		return
	if kind == "back_to_party":
		if peer == session.owner_peer:
			back_to_party()
		return
	if _finishing:
		return  # the death animations finish first (nothing to pause or continue yet)
	match kind:
		"pause":
			if not _pause_menu.visible:
				_pause_menu.open(str(data) if data != null else "")
				_sync.send("pause", data)
		"resume":
			if _pause_menu.visible:
				_pause_menu.close()
				_sync.send("resume")
		"continue":
			if game_over and MatchState.active and peer == session.owner_peer:
				_round_result.continue_now()
		"restart":
			if game_over and not MatchState.active:
				_restart()
		"continue_without":
			if not _waiting.is_empty():
				_continue_without_missing()


## The round flow the host sends (see GameSync.send), and sudden death's
## (SuddenDeath.EVENTS) - everything else that happens is the arena's.
const ROUND_EVENTS: Array[String] = ["go", "pause", "resume", "round_over", "freeze", "waiting"]


## True for an event about the round (see ROUND_EVENTS) rather than the arena.
static func is_round_event(kind: String) -> bool:
	return kind in ROUND_EVENTS or kind in SuddenDeath.EVENTS


## Client: the host's round flow (see GameSync.send).
func apply_round_event(kind: String, data: Variant) -> void:
	match kind:
		"go":
			var countdown: RoundCountdown = get_node_or_null("RoundCountdown")
			if countdown:
				countdown.skip_to_go()  # (ours started later than the host's)
			_start_round()
		"pause":
			_pause_menu.open(str(data) if data != null else "")
		"resume":
			if _pause_menu.visible:
				_pause_menu.close()
		"round_over":
			_show_host_round_over(data)
		"freeze":
			_arena.freeze_round()
		"waiting":
			if str(data) == "":
				if _disconnect_overlay.visible:
					_close_disconnect_overlay()
			else:
				_disconnect_overlay.set_button_text("Continue without them")
				_disconnect_overlay.open(str(data))
		_:
			if _sudden_death and kind in SuddenDeath.EVENTS:
				_sudden_death.apply_event(kind, data)


## Host: the round's result, for clients to show.
func _send_round_over(scorers: Array[Player], match_winners: Array[Player]) -> void:
	if not _sync:
		return
	var ids := func(group: Array[Player]) -> Array: return group.map(func(p: Player) -> int: return p.get_player_id())
	_sync.send("round_over", {
		"winners": ids.call(round_winners), "scorers": ids.call(scorers),
		"match_winners": ids.call(match_winners), "scores": MatchState.scores,
	})


## Client: shows the result the host decided.
func _show_host_round_over(data: Dictionary) -> void:
	game_over = true
	_arena.freeze_round()
	var by_ids := func(ids: Array) -> Array[Player]:
		var group: Array[Player] = []
		for id: int in ids:
			var player := _arena.get_player_by_id(id)
			if player:
				group.append(player)
		return group
	round_winners = by_ids.call(data["winners"])
	if MatchState.active:
		MatchState.scores = data["scores"]
		_score_hud.refresh(players)
		_round_result.show_match_result(round_winners, by_ids.call(data["scorers"]),
			by_ids.call(data["match_winners"]), players, AUTO_ADVANCE_DELAY)
		if not data["match_winners"].is_empty() and not session.is_owner():
			_round_result.show_waiting_for_host("Waiting for the host to go back to the lobby" if Platform.is_mobile()
				else "Waiting for the host to go back to the lobby   ·   Esc / Start: menu")
	else:
		_round_result.show_quick_result(round_winners)


## Moving on after a match round: the host does it, a client asks - only
## the room's owner's counts (the others' countdowns run out here too).
func _on_continue_requested() -> void:
	if is_client():
		if session.is_owner():
			session.send_request("continue")
	elif session.is_online() and session.party.size() < Lobby.MIN_PLAYERS:
		back_to_party()  # everyone else has left - not enough players for a round
	elif is_server:
		round_closed.emit(&"next_round")
	else:
		SceneRouter.start_match_round()


## "Back to Menu" at the end of a match - online "Back to Lobby": the host
## takes everyone back to the lobby, still connected.
func _on_menu_requested() -> void:
	if not _sync:
		SceneRouter.goto_main_menu()
	elif not is_client():
		back_to_party()
	elif session.is_owner():  # (the others wait for the owner - see show_waiting_for_host)
		session.send_request("back_to_party")


## The pause menu's "Back to Main Menu" / "Quit to Lobby" / "Leave Lobby".
func _on_quit_requested() -> void:
	if not _sync:
		SceneRouter.goto_main_menu()
	elif is_client() and session.is_owner():
		session.send_request("back_to_party")
	elif is_client():
		get_tree().paused = false
		session.leave()
		SceneRouter.goto_main_menu()
	else:
		back_to_party()


## Host: everyone back to the lobby (the party screen), still connected -
## to change levels or rules, or let new machines join. Machines still away
## are let go.
func back_to_party() -> void:
	for peer in session.away_machines():
		session.forget_machine(peer)
	session.reopen()  # new machines may join again; everyone readies up anew
	session.send_event("party_screen")
	MatchState.end()
	get_tree().paused = false
	if is_server:
		round_closed.emit(&"party")
	else:
		SceneRouter.goto_lobby()


## Quick Game: play again (a new round - online, for everyone).
func _restart() -> void:
	get_tree().paused = false
	if is_server:
		round_closed.emit(&"restart")
	else:
		get_tree().reload_current_scene()


# =============================================================================
# PAUSING AND MISSING PLAYERS
# =============================================================================

## The name of the player whose controller pressed pause ("" for a keyboard,
## which several players may share).
func _who_paused(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		var device := Controls.joypad_device(event.device)
		for player in players:
			if player.device == device and player.is_local():
				return player.get_display_name()
	return ""


## Pauses the game for everyone until `waiting` (players) are back - call
## again with an empty list once they are. `reason` keeps different causes
## apart (an unplugged controller, a dropped connection); `message` says
## what's wrong, e.g. "Blue lost connection".
func wait_for_players(reason: String, waiting: Array[Player], message: String) -> void:
	if waiting.is_empty():
		_waiting.erase(reason)
	else:
		_waiting[reason] = { "players": waiting, "message": message }
	if game_over or not is_inside_tree():
		return
	if _waiting.is_empty():
		if _disconnect_overlay.visible:
			_close_disconnect_overlay()
		if _sync:
			_sync.send("waiting", "")
		return
	var messages: Array[String] = []
	for entry: Dictionary in _waiting.values():
		messages.append(entry["message"])
	_disconnect_overlay.open("\n".join(messages))
	if _sync:
		_sync.send("waiting", "\n".join(messages))  # everyone waits


## Players the game is waiting for, for any reason.
func waiting_for() -> Array[Player]:
	var result: Array[Player] = []
	for entry: Dictionary in _waiting.values():
		for player: Player in entry["players"]:
			if player not in result:
				result.append(player)
	return result


## Local play: wait while a player in the round has their controller
## unplugged. (Online, a machine's own controller trouble is its own business.)
func _check_devices() -> void:
	if session.is_online():
		return
	var unplugged: Array[Player] = []
	var names: Array[String] = []
	for player in players:
		if player.is_alive and player.is_local() and Controls.is_joypad(player.device) \
				and not Controls.is_available(player.device):
			unplugged.append(player)
			names.append(player.get_display_name())
	var message := ""
	if names.size() == 1:
		message = tr("%s's controller is disconnected - plug it back in to carry on.") % names[0]
	elif names.size() > 1:
		message = tr("The controllers of %s are disconnected - plug them back in to carry on.") % ", ".join(names)
	wait_for_players("controllers", unplugged, message)


## "Continue without them": those players are out of this round - online, a
## dropped machine is let go for good (if it comes back, it joins anew).
func _continue_without_missing() -> void:
	if is_client():
		if session.state == NetSession.State.RECONNECTING:
			session.leave()  # this button says "Leave Lobby" while we reconnect
			SceneRouter.goto_main_menu()
		else:
			session.send_request("continue_without")
		return
	var leaving := waiting_for()
	var reasons := _waiting.keys()
	_waiting.clear()
	_close_disconnect_overlay()
	if _sync:
		_sync.send("waiting", "")
	for reason: String in reasons:
		if reason.begins_with("connection_"):
			session.forget_machine(reason.trim_prefix("connection_").to_int())
	for player in leaving:
		player.leave_round()


func _close_disconnect_overlay() -> void:
	_disconnect_overlay.hide()
	get_tree().paused = _pause_menu.visible


## The pause menu closed while still waiting for a player: stay paused.
func _keep_paused_while_waiting() -> void:
	if _disconnect_overlay.visible:
		get_tree().paused = true


func _create_disconnect_overlay() -> DisconnectOverlay:
	var overlay := DisconnectOverlay.new()
	overlay.name = "DisconnectOverlay"
	add_child(overlay)
	return overlay


# =============================================================================
# GAMEPLAY EVENTS
# =============================================================================

## A player's bomb (Arena.place_player_bomb) takes one of their slots -
## frenzy's don't (no bomb limit).
func _on_player_bomb_placed(grid_pos: Vector2i, player: Player) -> void:
	var bomb := _arena.place_player_bomb(player, grid_pos)
	if bomb and not player.has_blessing(Player.BlessingType.FRENZY):
		player.increment_bomb_count()


## A clone (see Arena.clone_player): it counts for its player (the round's
## over for them once every body is out), and the radar points to it.
func _on_clone_added(body: Player) -> void:
	body.died.connect(_on_player_died)
	var radar := get_node_or_null("RadarHud") as RadarHud
	if radar:
		radar.players.append(body)


func _on_player_died(dead_player: Player) -> void:
	if game_over or is_client():  # the host decides how the round ends
		return
	_death_times[dead_player.root()] = _elapsed
	var alive := _alive_players()
	if alive.size() > 1:
		return
	if alive.size() == 1 and GameSettings.draw_window > 0.0:
		# The survivor might still die in time for a draw - wait and see.
		if not _decision_scheduled:
			_decision_scheduled = true
			GameClock.timer(self, GameSettings.draw_window).timeout.connect(_decide_round)
		return
	# Decide at the end of the frame, so players killed by the same explosion
	# later in this frame still count as dying at the same time.
	_decide_round.call_deferred()


## Ends the round: the survivor wins, or (nobody left) the players who died
## last - within draw_window of the final death - share a draw. With a
## window of 0, a tie between same-frame deaths is broken at random.
func _decide_round() -> void:
	if game_over:
		return
	game_over = true

	var alive := _alive_players()
	if alive.size() == 1:
		round_winners = alive
	else:
		round_winners = _last_to_die()
		if GameSettings.draw_window <= 0.0 and round_winners.size() > 1:
			var lucky: Player = round_winners[_arena.rng.randi_range(0, round_winners.size() - 1)]
			round_winners = [lucky]
	Log.info("Game", "Round over - winners: %s" % ", ".join(round_winners.map(
		func(p: Player) -> String: return p.get_display_name())))

	Audio.stop_music()
	# Nobody else dies now: players and bombs freeze (the rest carries on).
	_arena.freeze_round()
	if _sync:
		_sync.send("freeze")
	if GameSettings.finish_death_animations and _arena.has_death_animations():
		await _finish_death_animations()
	if MatchState.active:
		_end_match_round()
	else:
		_arena.play_sound(&"round_win" if round_winners.size() == 1 else &"round_draw")
		_round_result.show_quick_result(round_winners)
		_send_round_over([] as Array[Player], [] as Array[Player])


## The round is decided (players and bombs are frozen): the death
## animations play out - bodies still lying there go off too (as their
## death and the settings say: a gore burst, or a random animation). Once
## it's all over and landed, and AFTER_ANIMATIONS_DELAY more, the results
## can show. (Bodies' hits reach clients as usual.)
func _finish_death_animations() -> void:
	_finishing = true
	var deadline := Time.get_ticks_msec() + int(MAX_ANIMATIONS_WAIT * 1000.0)
	while _arena.has_death_animations() and Time.get_ticks_msec() < deadline:
		await GameClock.next_step(self)
	await GameClock.timer(self, AFTER_ANIMATIONS_DELAY).timeout  # not while paused
	_finishing = false


## Still in the round - those coming back from a lost life too.
func _alive_players() -> Array[Player]:
	var alive: Array[Player] = []
	for player in players:
		if player.team_in_round():
			alive.append(player)
	return alive


## Players whose death was within draw_window of the most recent death.
func _last_to_die() -> Array[Player]:
	var last_death := -INF
	for time: float in _death_times.values():
		last_death = maxf(last_death, time)
	var group: Array[Player] = []
	for player in players:
		# The tiny epsilon makes same-frame deaths count as equal with a 0 window.
		if _death_times.has(player) and _death_times[player] >= last_death - GameSettings.draw_window - 0.000001:
			group.append(player)
	return group


func _end_match_round() -> void:
	var is_draw := round_winners.size() > 1
	var scorers: Array[Player] = round_winners
	if is_draw and not GameSettings.draw_awards_points:
		scorers = []

	# Everyone who reaches the target with this point takes the match (with
	# draw points, several players can get there at once and share it).
	var match_winners: Array[Player] = []
	for player in scorers:
		if MatchState.record_round_win(player.get_player_id()):
			match_winners.append(player)
	_score_hud.refresh(players)

	var match_over := not match_winners.is_empty()
	if not match_over:
		MatchState.advance_level()
	if match_over:
		_arena.play_sound(&"match_win")
	else:
		_arena.play_sound(&"round_draw" if is_draw else &"round_win")

	_round_result.show_match_result(round_winners, scorers, match_winners, players, AUTO_ADVANCE_DELAY)
	_send_round_over(scorers, match_winners)
