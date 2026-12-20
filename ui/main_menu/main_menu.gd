extends Control
## Title screen. The layout lives in main_menu.tscn; this script only wires
## up the buttons.
##
## Local Play and Online Play both start on the Players screen: local with
## the remembered players, online with this machine's players for the party.
## On a phone or tablet there's only online play, and no level editor (the
## Levels screen is for making levels) - see Platform.

@onready var _local_play_button: Button = %LocalPlayButton
@onready var _online_play_button: Button = %OnlinePlayButton
@onready var _characters_button: Button = %CharactersButton
@onready var _levels_button: Button = %LevelsButton
@onready var _settings_button: Button = %SettingsButton
@onready var _about_button: Button = %AboutButton
@onready var _test_arena_button: Button = %TestArenaButton
@onready var _large_test_arena_button: Button = %LargeTestArenaButton
@onready var _quit_button: Button = %QuitButton


func _ready() -> void:
	# Back from online play: the local players again (e.g. for the Test Arena).
	if Lobby.online_setup and not Net.is_online():
		Lobby.use_local_players()

	_local_play_button.pressed.connect(SceneRouter.goto_local_play)
	_online_play_button.pressed.connect(SceneRouter.goto_online_play)
	_characters_button.pressed.connect(SceneRouter.goto_characters.bind(SceneRouter.MAIN_MENU))
	_levels_button.pressed.connect(SceneRouter.goto_level_browser)
	_settings_button.pressed.connect(SceneRouter.goto_settings)
	_about_button.pressed.connect(SceneRouter.goto_about)
	_test_arena_button.pressed.connect(SceneRouter.start_test_arena)
	_large_test_arena_button.pressed.connect(SceneRouter.start_large_test_arena)
	_quit_button.pressed.connect(Audio.quit_game)

	# The sandbox is a development tool - hide it in exported release builds.
	_test_arena_button.visible = OS.is_debug_build()
	_large_test_arena_button.visible = OS.is_debug_build()
	# Quitting is the window manager's job on the web.
	_quit_button.visible = OS.get_name() != "Web"
	_local_play_button.visible = not Platform.is_mobile()
	_levels_button.visible = not Platform.is_mobile()

	(_local_play_button if _local_play_button.visible else _online_play_button).grab_focus()
	Audio.play_music(&"menu")  # the game starts here, without SceneRouter
