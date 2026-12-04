extends Node
## Central place for switching screens. Autoloaded as "SceneRouter".
##
## Keeping every scene path here means moving a scene only requires one edit,
## and screens don't need to know about each other's file locations.

const MAIN_MENU := "res://ui/main_menu/main_menu.tscn"
const SETTINGS_MENU := "res://ui/settings_menu/settings_menu.tscn"
const MATCH_SETUP := "res://ui/match_setup/match_setup.tscn"
const LOBBY := "res://ui/lobby/lobby.tscn"
const LEVEL_BROWSER := "res://ui/level_browser/level_browser.tscn"
const LEVEL_EDITOR := "res://ui/level_editor/level_editor.tscn"
const GAME := "res://game/game.tscn"
const TEST_GAME := "res://game/test_game.tscn"

## Level the editor should open next (consumed by the editor on load).
var _editor_level_path := ""
## When true the editor opens the level as a template: the name is left blank so
## saving creates a new file instead of overwriting the source.
var _editor_as_copy := false


func goto_main_menu() -> void:
	Audio.play_ui(&"ui_back")
	get_tree().paused = false
	MatchState.end()
	_change_scene(MAIN_MENU)


func goto_settings() -> void:
	_change_scene(SETTINGS_MENU)


func goto_match_setup() -> void:
	_change_scene(MATCH_SETUP)


func goto_lobby() -> void:
	_change_scene(LOBBY)


func goto_level_browser() -> void:
	_change_scene(LEVEL_BROWSER)


## Plays a single round on GameSettings.custom_level_path (no match scoring).
## Opens the Players screen instead if the lobby isn't ready.
func start_quick_game() -> void:
	MatchState.end()
	if not Lobby.can_start():
		goto_lobby()
		return
	_change_scene(GAME)


## Starts (or continues) a match. Call MatchState.start() first.
func start_match_round() -> void:
	get_tree().paused = false
	_change_scene(GAME)


func start_test_arena() -> void:
	MatchState.end()
	_change_scene(TEST_GAME)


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
	# Menus share one track; a Game starts its own music when the round does.
	if path != GAME and path != TEST_GAME:
		Audio.play_music(&"menu")
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		Log.error("SceneRouter", "Could not open %s (error %d)" % [path, err])
