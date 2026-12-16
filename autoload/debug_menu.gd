extends CanvasLayer
## Hidden debug menu: the console key (` / ~, left of 1) opens and closes it,
## anywhere (menus or a game) - except while typing in a text box.
## Autoloaded as "DebugMenu". Its options are GameSettings debug_* values,
## remembered like any setting:
## - debug_bomb_cells: each bomb tints the tile it counts as being on - the
##   tile it would go off on right now (see Bomb).
## - debug_invincible: players can't die - not in fire, not in holes (see
##   Arena, Player). Online it's the host's that counts.
## And, during a round: start sudden death now, with the scenario picked
## (see Game.debug_start_sudden_death).

## Matched by position on the keyboard, so it is the same key on any layout.
const TOGGLE_KEY := KEY_QUOTELEFT

var _panel: PanelContainer
var _bomb_cells: CheckBox
var _invincible: CheckBox
var _scenario: OptionButton
var _start_button: Button
var _status: Label


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"Card"
	_panel.position = Vector2(16, 16)
	add_child(_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	_panel.add_child(content)
	var title := Label.new()
	title.theme_type_variation = &"SectionLabel"
	title.text = "DEBUG  (~)"
	content.add_child(title)
	_bomb_cells = CheckBox.new()
	_bomb_cells.text = "Show the tile each bomb counts as being on"
	_bomb_cells.toggled.connect(func(on: bool) -> void:
		GameSettings.debug_bomb_cells = on
		GameSettings.save_settings())
	content.add_child(_bomb_cells)
	_invincible = CheckBox.new()
	_invincible.text = "Invincible players (no death by fire or holes)"
	_invincible.toggled.connect(func(on: bool) -> void:
		GameSettings.debug_invincible = on
		GameSettings.save_settings())
	content.add_child(_invincible)

	var sudden_title := Label.new()
	sudden_title.theme_type_variation = &"SectionLabel"
	sudden_title.text = "Sudden death"
	content.add_child(sudden_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)
	_scenario = OptionButton.new()
	for scenario: SuddenDeath.Scenario in SuddenDeath.TITLES:
		_scenario.add_item(SuddenDeath.TITLES[scenario], scenario)
	row.add_child(_scenario)
	_start_button = Button.new()
	_start_button.text = "Start now"
	_start_button.pressed.connect(_start_sudden_death)
	row.add_child(_start_button)
	_status = Label.new()
	_status.theme_type_variation = &"MutedLabel"
	content.add_child(_status)
	_panel.hide()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == TOGGLE_KEY and not _typing():
		get_viewport().set_input_as_handled()
		toggle()


## True while a text box has the keyboard (the key types a character there).
func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func toggle() -> void:
	if _panel.visible:
		_panel.hide()
		return
	_bomb_cells.set_pressed_no_signal(GameSettings.debug_bomb_cells)
	_invincible.set_pressed_no_signal(GameSettings.debug_invincible)
	var in_game := _game() != null
	_scenario.disabled = not in_game
	_start_button.disabled = not in_game
	_status.text = "" if in_game else "(during a round)"
	_panel.show()
	_bomb_cells.grab_focus()


func is_open() -> bool:
	return _panel.visible


## The round being played, or null (in the menus).
func _game() -> Game:
	return get_tree().current_scene as Game


## Starts the scenario picked, in the round being played.
func _start_sudden_death() -> void:
	var game := _game()
	if not game:
		_status.text = "(during a round)"
		return
	var problem := game.debug_start_sudden_death(_scenario.get_selected_id() as SuddenDeath.Scenario)
	_status.text = problem if problem != "" else tr("Started: %s") % tr(_scenario.get_item_text(_scenario.selected))
	if problem == "":
		toggle()  # (out of the way)
