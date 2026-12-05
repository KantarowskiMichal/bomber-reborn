extends Control
## Title screen. The layout lives in main_menu.tscn; this script only wires
## up the buttons.

@onready var _play_match_button: Button = %PlayMatchButton
@onready var _quick_game_button: Button = %QuickGameButton
@onready var _play_online_button: Button = %PlayOnlineButton
@onready var _players_button: Button = %PlayersButton
@onready var _levels_button: Button = %LevelsButton
@onready var _settings_button: Button = %SettingsButton
@onready var _test_arena_button: Button = %TestArenaButton
@onready var _quit_button: Button = %QuitButton
@onready var _level_row: Control = %LevelRow
@onready var _level_label: Label = %LevelLabel
@onready var _clear_level_button: Button = %ClearLevelButton


func _ready() -> void:
	_play_match_button.pressed.connect(SceneRouter.goto_match_setup)
	_quick_game_button.pressed.connect(SceneRouter.start_quick_game)
	_play_online_button.pressed.connect(SceneRouter.goto_online.bind(""))
	_players_button.pressed.connect(SceneRouter.goto_lobby)
	_levels_button.pressed.connect(SceneRouter.goto_level_browser)
	_settings_button.pressed.connect(SceneRouter.goto_settings)
	_test_arena_button.pressed.connect(SceneRouter.start_test_arena)
	_quit_button.pressed.connect(Audio.quit_game)
	_clear_level_button.pressed.connect(_on_clear_level_pressed)

	# The sandbox is a development tool - hide it in exported release builds.
	_test_arena_button.visible = OS.is_debug_build()
	# Quitting is the window manager's job on the web.
	_quit_button.visible = OS.get_name() != "Web"

	_players_button.text = "Players  (%d)" % Lobby.player_count()
	_refresh_level_info()
	_play_match_button.grab_focus()
	Audio.play_music(&"menu")  # the game starts here, without SceneRouter


func _refresh_level_info() -> void:
	var path := GameSettings.custom_level_path
	_level_row.visible = path != ""
	_level_label.text = "Quick Game level:  %s" % LevelLibrary.display_name(path)


func _on_clear_level_pressed() -> void:
	GameSettings.custom_level_path = ""
	GameSettings.save_settings()
	_refresh_level_info()
	_quick_game_button.grab_focus()
