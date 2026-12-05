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
## Ending a round: once at most one player is alive, the game waits
## GameSettings.draw_window seconds. If the last players all die within that
## window of each other, it's a draw between them; otherwise the survivor wins.
##
## Which level is played:
##   test_mode          -> the Test Arena sandbox (TestLevel)
##   MatchState.active  -> the match's current level
##   otherwise          -> GameSettings.custom_level_path ("" = random arena)

## Seconds before a match automatically moves on to the next round.
const AUTO_ADVANCE_DELAY := 4.0
const PlayerScene := preload("res://game/player/player.tscn")

## Play the Test Arena sandbox instead of a real level (set in test_game.tscn).
@export var test_mode := false

var players: Array[Player] = []
## False during the countdown: players are waiting for GO.
var round_started := false
var game_over := false
## Who won the round: one player, several (a draw), or empty while running.
var round_winners: Array[Player] = []

## Game time in seconds (stops while paused). Used to time deaths.
var _elapsed := 0.0
## When each dead player died, in _elapsed time.
var _death_times: Dictionary = {}  # Player -> float
var _decision_scheduled := false

@onready var _arena: Arena = $Arena
@onready var _players_root: Node2D = $Players
@onready var _camera: Camera2D = $Camera2D
@onready var _score_hud: ScoreHud = $ScoreHud
@onready var _player_panels: PlayerPanels = $PlayerPanels
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _round_result: RoundResult = $RoundResult


func _ready() -> void:
	_arena.build(_create_level())
	if test_mode:
		TestLevel.spawn_powerups(_arena)

	var spawn_cells := _arena.get_spawn_cells(Lobby.players.size())
	for i in Lobby.players.size():
		_spawn_player(i, Lobby.players[i], spawn_cells[i])

	_fit_camera()

	_player_panels.setup(players, Vector2i(_arena.width, _arena.height), MatchState.active)
	_score_hud.visible = MatchState.active
	if MatchState.active:
		_score_hud.refresh(players)

	_pause_menu.quit_requested.connect(SceneRouter.goto_main_menu)
	_round_result.continue_requested.connect(SceneRouter.start_match_round)
	_round_result.menu_requested.connect(SceneRouter.goto_main_menu)

	Audio.stop_music()
	if test_mode or not GameSettings.round_countdown:
		_start_round()
	else:
		_start_countdown()


func _process(delta: float) -> void:
	_elapsed += delta
	# Quick Game: Space (ui_accept) restarts once the round is over.
	if game_over and not MatchState.active and Input.is_action_just_pressed("ui_accept"):
		get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	# Only reached while the game is running - this node stops when paused.
	# Escape or a controller's Start (not B: players press buttons mid-round).
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pause_menu.open()


# =============================================================================
# SETUP
# =============================================================================

func _create_level() -> LevelData:
	if test_mode:
		return TestLevel.create()

	var path := MatchState.current_level_path() if MatchState.active else GameSettings.custom_level_path
	if path != "":
		var level := LevelData.load_file(path)
		if level:
			return level
		Log.warn("Game", "Could not load level %s - using a random arena" % path)

	return ArenaGenerator.generate(
		LevelData.DEFAULT_WIDTH, LevelData.DEFAULT_HEIGHT, GameSettings.soft_block_spawn_chance,
		null, Lobby.players.size())


## slot is a Lobby entry: { "device": String, "model": int, "name": String }.
func _spawn_player(index: int, slot: Dictionary, cell: Vector2i) -> void:
	var player: Player = PlayerScene.instantiate()
	player.player_id = index + 1
	player.device = slot["device"]
	player.custom_name = slot.get("name", "")
	player.name = "Player%d" % (index + 1)
	player.arena = _arena
	_players_root.add_child(player)

	player.spawn_at(cell)
	player.set_model(slot["model"])
	player.apply_starting_stats()
	player.bomb_placed.connect(_on_player_bomb_placed.bind(player))
	player.died.connect(_on_player_died)

	_arena.register_player(player)
	players.append(player)


## Centers the camera on the arena and zooms out if the level is bigger than
## the screen (never zooms in).
func _fit_camera() -> void:
	var arena_size := _arena.get_pixel_size()
	var view_size := get_viewport_rect().size
	var zoom := minf(1.0, minf(view_size.x / arena_size.x, view_size.y / arena_size.y))
	_camera.position = arena_size * 0.5
	_camera.zoom = Vector2(zoom, zoom)


## Holds the players and counts down; GO! starts the round.
func _start_countdown() -> void:
	for player in players:
		player.controls_enabled = false
	var countdown := RoundCountdown.new()
	countdown.name = "RoundCountdown"
	add_child(countdown)
	countdown.finished.connect(_start_round)
	countdown.start()


func _start_round() -> void:
	round_started = true
	for player in players:
		player.controls_enabled = true
	Audio.play_battle_music()


# =============================================================================
# GAMEPLAY EVENTS
# =============================================================================

func _on_player_bomb_placed(grid_pos: Vector2i, player: Player) -> void:
	var bomb := _arena.place_bomb(grid_pos, player.bomb_range, player.player_color)
	if bomb:
		player.increment_bomb_count()


func _on_player_died(dead_player: Player) -> void:
	if game_over:
		return
	_death_times[dead_player] = _elapsed
	var alive := _alive_players()
	if alive.size() > 1:
		return
	if alive.size() == 1 and GameSettings.draw_window > 0.0:
		# The survivor might still die in time for a draw - wait and see.
		if not _decision_scheduled:
			_decision_scheduled = true
			get_tree().create_timer(GameSettings.draw_window, false).timeout.connect(_decide_round)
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
			var lucky: Player = round_winners.pick_random()
			round_winners = [lucky]
	Log.info("Game", "Round over - winners: %s" % ", ".join(round_winners.map(
		func(p: Player) -> String: return p.get_display_name())))

	Audio.stop_music()
	if MatchState.active:
		_end_match_round()
	else:
		Audio.play(&"round_win" if round_winners.size() == 1 else &"round_draw")
		_round_result.show_quick_result(round_winners)


func _alive_players() -> Array[Player]:
	var alive: Array[Player] = []
	for player in players:
		if player.is_alive:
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
		Audio.play(&"match_win")
	else:
		Audio.play(&"round_draw" if is_draw else &"round_win")

	get_tree().paused = true
	_round_result.show_match_result(round_winners, scorers, match_winners, players, AUTO_ADVANCE_DELAY)
