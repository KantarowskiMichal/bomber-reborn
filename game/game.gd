class_name Game
extends Node2D
## Runs one round: builds the arena, spawns the players, watches for a winner
## and shows the result. Match bookkeeping lives in the MatchState autoload.
##
## Which level is played:
##   test_mode          -> the Test Arena sandbox (TestLevel)
##   MatchState.active  -> the match's current level
##   otherwise          -> GameSettings.custom_level_path ("" = random arena)

## Seconds before a match automatically moves on to the next round.
const AUTO_ADVANCE_DELAY := 4.0
const PLAYER_COUNT := 2
const PlayerScene := preload("res://game/player/player.tscn")

## Play the Test Arena sandbox instead of a real level (set in test_game.tscn).
@export var test_mode := false

var players: Array[Player] = []
var game_over := false
var _winner: Player = null

@onready var _arena: Arena = $Arena
@onready var _players_root: Node2D = $Players
@onready var _camera: Camera2D = $Camera2D
@onready var _score_hud: ScoreHud = $ScoreHud
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _round_result: RoundResult = $RoundResult


func _ready() -> void:
	_arena.build(_create_level())
	if test_mode:
		TestLevel.spawn_powerups(_arena)

	for i in range(PLAYER_COUNT):
		_spawn_player(i)

	_fit_camera()

	_score_hud.visible = MatchState.active
	if MatchState.active:
		_score_hud.refresh(players)

	_pause_menu.quit_requested.connect(SceneRouter.goto_main_menu)
	_round_result.continue_requested.connect(SceneRouter.start_match_round)
	_round_result.menu_requested.connect(SceneRouter.goto_main_menu)


func _process(_delta: float) -> void:
	# Quick Game: Space (ui_accept) restarts once the round is over.
	if game_over and not MatchState.active and Input.is_action_just_pressed("ui_accept"):
		get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	# Only reached while the game is running - this node stops when paused.
	if event.is_action_pressed("ui_cancel"):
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
		LevelData.DEFAULT_WIDTH, LevelData.DEFAULT_HEIGHT, GameSettings.soft_block_spawn_chance)


func _spawn_player(index: int) -> void:
	var player: Player = PlayerScene.instantiate()
	player.player_number = index as Player.PlayerNumber
	player.name = "Player%d" % (index + 1)
	player.arena = _arena
	_players_root.add_child(player)

	player.spawn_at(_arena.get_player_spawn_cell(index))
	player.set_color(Player.COLORS.get(player.get_player_id(), Color.WHITE))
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


# =============================================================================
# GAMEPLAY EVENTS
# =============================================================================

func _on_player_bomb_placed(grid_pos: Vector2i, player: Player) -> void:
	var bomb := _arena.place_bomb(grid_pos, player.bomb_range, player.player_color)
	if bomb:
		player.increment_bomb_count()
		bomb.exploded.connect(func(_pos: Vector2i, _range: int) -> void:
			if is_instance_valid(player):
				player.on_bomb_exploded()
		)


func _on_player_died(dead_player: Player) -> void:
	if game_over:
		return
	game_over = true
	_winner = _find_survivor(dead_player)
	Log.info("Game", "Round over - winner: %s" % (_winner.get_color_name() if _winner else "none"))

	if MatchState.active:
		_end_match_round()
	else:
		_round_result.show_quick_result(_winner)


func _find_survivor(dead_player: Player) -> Player:
	for player in players:
		if player != dead_player and player.is_alive:
			return player
	return null


func _end_match_round() -> void:
	var match_over := false
	if _winner:
		match_over = MatchState.record_round_win(_winner.get_player_id())
		_score_hud.refresh(players)
	if not match_over:
		MatchState.advance_level()

	get_tree().paused = true
	_round_result.show_match_result(_winner, players, match_over, AUTO_ADVANCE_DELAY)
