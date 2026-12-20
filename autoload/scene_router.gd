extends Node
## Central place for switching screens. Autoloaded as "SceneRouter".
##
## Keeping every scene path here means moving a scene only requires one edit,
## and screens don't need to know about each other's file locations.

const MAIN_MENU := "res://ui/main_menu/main_menu.tscn"
const SETTINGS_MENU := "res://ui/settings_menu/settings_menu.tscn"
const ABOUT := "res://ui/about/about_screen.tscn"
const MATCH_SETUP := "res://ui/match_setup/match_setup.tscn"
const LOBBY := "res://ui/lobby/lobby.tscn"
const CHARACTERS := "res://ui/characters/character_screen.tscn"
const ONLINE := "res://ui/online/online_menu.tscn"
const LEVEL_BROWSER := "res://ui/level_browser/level_browser.tscn"
const LEVEL_EDITOR := "res://ui/level_editor/level_editor.tscn"
const GAME := "res://game/game.tscn"
const SERVER_MAIN := "res://game/net/server_main.tscn"
const TEST_GAME := "res://game/test_game.tscn"
const LARGE_TEST_GAME := "res://game/test_game_large.tscn"

## A problem to show on the Online screen when it opens (e.g. a lost connection).
var _online_message := ""

## Which settings screen to open next and where it goes back to (consumed
## by the settings screen on load).
var _settings_request := {}
## The match setup screen as it was when leaving it for the match settings.
var _match_setup_draft := {}

## Where the Characters screen goes back to (see goto_characters).
var _characters_return := MAIN_MENU
## Level the editor should open next (consumed by the editor on load).
var _editor_level_path := ""
## The level the editor is playtesting ("": not playtesting) - for going
## back to the editor from the game (see back_to_editor).
var _playtest_path := ""
## When true the editor opens the level as a template: the name is left blank so
## saving creates a new file instead of overwriting the source.
var _editor_as_copy := false


func _ready() -> void:
	if ServerMain.wanted(OS.get_cmdline_user_args()):
		_become_server.call_deferred()


## A dedicated server (--server): no menus - unless it already is one (an
## export made with the "Dedicated Server" preset starts there).
func _become_server() -> void:
	if not get_tree().current_scene is ServerMain:
		_change_scene(SERVER_MAIN)


func goto_main_menu() -> void:
	Audio.play_ui(&"ui_back")
	get_tree().paused = false
	MatchState.end()
	_playtest_path = ""
	_change_scene(MAIN_MENU)


## The Characters screen (from the main menu, or the Players screen -
## `return_to` - to make a new one).
func goto_characters(return_to := MAIN_MENU) -> void:
	_characters_return = return_to
	_change_scene(CHARACTERS)


## For the Characters screen: where Back goes.
func take_characters_return() -> String:
	return _characters_return


## Back from the Characters screen.
func return_from_characters(return_to: String) -> void:
	if return_to == LOBBY:
		Audio.play_ui(&"ui_back")
		_change_scene(LOBBY)
	else:
		goto_main_menu()


## The player's own settings (from the main menu).
func goto_settings() -> void:
	_open_settings(SettingsCatalog.USER, MAIN_MENU)


## About: the version, the privacy policy and the licenses (from the main menu).
func goto_about() -> void:
	_change_scene(ABOUT)


## The match rules, from the match setup or Players screen (`return_to`).
## draft: that screen's state to restore when coming back.
func goto_match_settings(return_to: String, draft: Dictionary = {}) -> void:
	_match_setup_draft = draft
	_open_settings(SettingsCatalog.MATCH, return_to)


## Back from a settings screen.
func return_from_settings(return_to: String) -> void:
	if return_to == MAIN_MENU or return_to == "":
		goto_main_menu()
	else:
		Audio.play_ui(&"ui_back")
		_change_scene(return_to)


## Returns { "menu", "return_to" } for the settings screen and clears it.
## Defaults to the player's settings, back to the main menu.
func take_settings_request() -> Dictionary:
	var request := { "menu": SettingsCatalog.USER, "return_to": MAIN_MENU }
	request.merge(_settings_request, true)
	_settings_request = {}
	return request


## The match setup screen's saved state ({} if none), and clears it.
func take_match_setup_draft() -> Dictionary:
	var draft := _match_setup_draft
	_match_setup_draft = {}
	return draft


func _open_settings(menu: String, return_to: String) -> void:
	_settings_request = { "menu": menu, "return_to": return_to }
	_change_scene(SETTINGS_MENU)


func goto_match_setup() -> void:
	_change_scene(MATCH_SETUP)


## Host or join an online party. message: a problem to show (e.g. why the
## connection was lost).
func goto_online(message := "") -> void:
	_online_message = message
	_change_scene(ONLINE)


## The Online screen's message ("" if none), and clears it.
func take_online_message() -> String:
	var message := _online_message
	_online_message = ""
	return message


## Local Play: the remembered players first, then the match setup.
func goto_local_play() -> void:
	Lobby.use_local_players()
	_change_scene(LOBBY)


## Online Play: host or join first, then this machine's players (set up
## fresh, on the party screen).
func goto_online_play() -> void:
	Lobby.use_online_players()
	goto_online()


## The Players screen as it is (local or online players, or the party).
func goto_lobby() -> void:
	_change_scene(LOBBY)


func goto_level_browser() -> void:
	_change_scene(LEVEL_BROWSER)


## Online, on a client: the round the host started (Net holds it).
func goto_online_round() -> void:
	get_tree().paused = false
	_change_scene(GAME)


## The level editor's playtest: one round on `path` with the local players
## (the Players screen instead if they aren't ready).
func playtest_level(path: String) -> void:
	MatchState.end()
	_playtest_path = path
	GameSettings.custom_level_path = path
	Lobby.use_local_players()
	if not Lobby.can_start():
		_change_scene(LOBBY)
		return
	_change_scene(GAME)


## Starts (or continues) a match. Call MatchState.start() first.
func start_match_round() -> void:
	get_tree().paused = false
	_playtest_path = ""
	_change_scene(GAME)


## The sandbox. Opens the Players screen instead if a player still has their
## controls or color "not selected".
func start_test_arena() -> void:
	MatchState.end()
	_playtest_path = ""
	if not Lobby.unassigned_players().is_empty():
		goto_lobby()
		return
	_change_scene(TEST_GAME)


## The extra large sandbox, solo (see Game.large_test): only the first
## player needs their controls and color.
func start_large_test_arena() -> void:
	MatchState.end()
	_playtest_path = ""
	if 0 in Lobby.unassigned_players() or Lobby.players.is_empty():
		goto_lobby()
		return
	_change_scene(LARGE_TEST_GAME)


## The game is the level editor's playtest (see playtest_level).
func is_playtesting() -> bool:
	return _playtest_path != ""


## From a playtest back to the level editor, on the level it was playing.
func back_to_editor() -> void:
	var path := _playtest_path
	Audio.play_ui(&"ui_back")
	get_tree().paused = false
	MatchState.end()
	_playtest_path = ""
	open_level_editor(path)


func open_level_editor(level_path: String = "", as_copy: bool = false) -> void:
	_editor_level_path = level_path
	_editor_as_copy = as_copy
	_change_scene(LEVEL_EDITOR)


## Returns { "path": String, "as_copy": bool } and clears the request so a
## reload of the editor starts blank.
func take_editor_request() -> Dictionary:
	var request := { "path": _editor_level_path, "as_copy": _editor_as_copy }
	_editor_level_path = ""
	_editor_as_copy = false
	return request


func _change_scene(path: String) -> void:
	# A pause never carries over to another screen: e.g. a client paused by
	# the host, sent back to the party screen from the pause menu, would
	# have a frozen screen there - no button would work.
	get_tree().paused = false
	# Menus share one track; a Game starts its own music when the round does.
	if path == SERVER_MAIN:
		Audio.stop_music()  # (nobody listens)
	elif path != GAME and path != TEST_GAME and path != LARGE_TEST_GAME:
		Audio.play_music(&"menu")
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		Log.error("SceneRouter", "Could not open %s (error %d)" % [path, err])
