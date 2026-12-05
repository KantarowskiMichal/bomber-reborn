extends Control
## Match setup: tick the levels to play, choose the win target and order,
## then start the match.

## Level path ("" = procedural) -> its CheckBox.
var _checks: Dictionary = {}

@onready var _level_list: VBoxContainer = %LevelList
@onready var _select_all_button: Button = %SelectAllButton
@onready var _select_none_button: Button = %SelectNoneButton
@onready var _shuffle_check: CheckButton = %ShuffleCheck
@onready var _wins_spin: SpinBox = %WinsSpin
@onready var _start_button: Button = %StartButton
@onready var _back_button: Button = %BackButton
@onready var _match_settings_button: Button = %MatchSettingsButton


func _ready() -> void:
	_shuffle_check.button_pressed = MatchState.shuffle
	_wins_spin.value = MatchState.wins_needed

	_add_level_group("Random", [{ "name": "Procedural  (new random arena each round)", "path": "" }])
	_add_level_group("Presets", LevelLibrary.PRESETS)
	_add_level_group("My Levels", LevelLibrary.list_user_levels())

	_select_all_button.pressed.connect(_set_all_checked.bind(true))
	_select_none_button.pressed.connect(_set_all_checked.bind(false))
	_start_button.pressed.connect(_on_start_pressed)
	_back_button.pressed.connect(_go_back)
	_match_settings_button.pressed.connect(_on_match_settings_pressed)
	_restore_draft(SceneRouter.take_match_setup_draft())
	_update_start_button()
	_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


## Back to the party screen when hosting online, else to the main menu.
func _go_back() -> void:
	if Net.is_online():
		SceneRouter.goto_lobby()
	else:
		SceneRouter.goto_main_menu()


func _add_level_group(title: String, entries: Array) -> void:
	if entries.is_empty():
		return
	var header := Label.new()
	header.theme_type_variation = &"SectionLabel"
	header.text = title.to_upper()
	_level_list.add_child(header)

	for entry: Dictionary in entries:
		var check := CheckBox.new()
		check.text = entry["name"]
		check.toggled.connect(func(_pressed: bool) -> void: _update_start_button())
		_level_list.add_child(check)
		_checks[entry["path"]] = check


func get_selected_paths() -> Array[String]:
	var paths: Array[String] = []
	for path: String in _checks:
		if _checks[path].button_pressed:
			paths.append(path)
	return paths


func _set_all_checked(checked: bool) -> void:
	for check: CheckBox in _checks.values():
		check.button_pressed = checked


func _update_start_button() -> void:
	var count := get_selected_paths().size()
	_start_button.disabled = count == 0
	_start_button.text = "Select a level" if count == 0 else "Start Match  (%d level%s)" % [count, "" if count == 1 else "s"]


## Opens the match rules; this screen is kept as it is for when we're back.
func _on_match_settings_pressed() -> void:
	SceneRouter.goto_match_settings(SceneRouter.MATCH_SETUP, {
		"paths": get_selected_paths(), "wins": int(_wins_spin.value), "shuffle": _shuffle_check.button_pressed,
	})


func _restore_draft(draft: Dictionary) -> void:
	if draft.is_empty():
		return
	_wins_spin.value = draft["wins"]
	_shuffle_check.button_pressed = draft["shuffle"]
	for path: String in _checks:
		_checks[path].button_pressed = path in draft["paths"]


func _on_start_pressed() -> void:
	var selected := get_selected_paths()
	if selected.is_empty():
		return
	if not Lobby.can_start():
		SceneRouter.goto_lobby()
		return
	MatchState.start(selected, int(_wins_spin.value), _shuffle_check.button_pressed)
	SceneRouter.start_match_round()
