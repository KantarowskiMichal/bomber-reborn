extends CanvasLayer
## Hidden debug menu: F3 opens and closes it, anywhere (menus or a game).
## Autoloaded as "DebugMenu". Its options are GameSettings debug_* values,
## remembered like any setting:
## - debug_bomb_cells: each bomb tints the tile it counts as being on - the
##   tile it would go off on right now (see Bomb).
## - debug_invincible: players can't die - not in fire, not in holes (see
##   Arena, Player). Online it's the host's that counts.

const TOGGLE_KEY := KEY_F3

var _panel: PanelContainer
var _bomb_cells: CheckBox
var _invincible: CheckBox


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
	title.text = "DEBUG  (F3)"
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
	_panel.hide()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == TOGGLE_KEY:
		get_viewport().set_input_as_handled()
		toggle()


func toggle() -> void:
	if _panel.visible:
		_panel.hide()
		return
	_bomb_cells.set_pressed_no_signal(GameSettings.debug_bomb_cells)
	_invincible.set_pressed_no_signal(GameSettings.debug_invincible)
	_panel.show()
	_bomb_cells.grab_focus()


func is_open() -> bool:
	return _panel.visible
