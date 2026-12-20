extends CanvasLayer
## Hidden debug menu: the console key (` / ~, left of 1) opens and closes it,
## anywhere (menus or a game) - except while typing in a text box. On a
## touchscreen, a third finger down at once does (TOGGLE_TOUCHES).
## Autoloaded as "DebugMenu". Its options are GameSettings debug_* values,
## remembered like any setting:
## - debug_bomb_cells: each bomb tints the tile it counts as being on - the
##   tile it would go off on right now (see Bomb).
## - debug_invincible: players can't die - not in fire, not in holes (see
##   Arena, Player). Online it's the host's that counts.
## - debug_show_fps: a frames-per-second counter in the top right corner,
##   shown with the menu closed too.
## - debug_show_net: what goes over the network (Net.stats - see NetStats;
##   hosting, the server's), under it: bytes and messages a second by kind,
##   ENet's totals, each connection's round trip time and packet loss.
##   Measured only while shown.
## And, during a round: start sudden death now, with the scenario picked
## (see Game.debug_start_sudden_death).

## Matched by position on the keyboard, so it is the same key on any layout.
const TOGGLE_KEY := KEY_QUOTELEFT
## Fingers on a touchscreen at once that open and close it.
const TOGGLE_TOUCHES := 3
## How often the fps counter changes (seconds): steady enough to read.
const FPS_REFRESH := 0.5
## How often the network stats' text is put up again (each measurement
## lasts NetStats.WINDOW).
const NET_REFRESH := 0.25

var _panel: PanelContainer
var _bomb_cells: CheckBox
var _invincible: CheckBox
var _show_fps: CheckBox
var _fps_label: Label
var _fps_wait := 0.0
var _show_net: CheckBox
var _net_box: PanelContainer
var _net_label: Label
var _net_wait := 0.0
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
	_show_fps = CheckBox.new()
	_show_fps.text = "Show frames per second"
	_show_fps.toggled.connect(func(on: bool) -> void:
		GameSettings.debug_show_fps = on
		GameSettings.save_settings()
		_update_fps(true))
	content.add_child(_show_fps)
	_show_net = CheckBox.new()
	_show_net.text = "Show network stats"
	_show_net.toggled.connect(func(on: bool) -> void:
		GameSettings.debug_show_net = on
		GameSettings.save_settings()
		_update_net(true))
	content.add_child(_show_net)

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
	_build_fps_label()
	_build_net_label()


## The fps counter: top right, over everything, never in the mouse's way.
func _build_fps_label() -> void:
	_fps_label = Label.new()
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps_label.offset_left = -96
	_fps_label.offset_right = -8
	_fps_label.offset_top = 6
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.6))
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_fps_label.add_theme_constant_override("outline_size", 4)
	add_child(_fps_label)
	_update_fps(true)


## The network stats: under the fps counter, on a dark box, in a
## fixed-width font so the columns line up.
func _build_net_label() -> void:
	_net_box = PanelContainer.new()
	_net_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_net_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_net_box.offset_top = 30
	_net_box.offset_right = -8
	_net_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.6)
	back.set_content_margin_all(6)
	_net_box.add_theme_stylebox_override("panel", back)
	add_child(_net_box)
	_net_label = Label.new()
	_net_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "Consolas", "Menlo", "monospace"])
	_net_label.add_theme_font_override("font", mono)
	_net_label.add_theme_font_size_override("font_size", 13)
	_net_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.6))
	_net_box.add_child(_net_label)
	_update_net(true)


func _process(delta: float) -> void:
	_fps_wait -= delta
	_update_fps(_fps_wait <= 0.0)
	if GameSettings.debug_show_net:
		_measured().update_stats(delta)
	_net_wait -= delta
	_update_net(_net_wait <= 0.0)


## Shows or hides the network stats as the setting says (measuring only
## while they show) - and, `refresh`, puts the latest up.
func _update_net(refresh: bool) -> void:
	_net_box.visible = GameSettings.debug_show_net
	_measured().stats.enabled = _net_box.visible
	if refresh and _net_box.visible:
		_net_wait = NET_REFRESH
		_net_label.text = _measured().stats.report(_net_title())


## The session measured: hosting, the server's (what goes to and from every
## machine - not just ours to it, which stays on this machine); else ours.
func _measured() -> NetSession:
	return Net.local_server.session if Net.local_server else Net


## What the game's session is doing, for the stats' first line.
func _net_title() -> String:
	if Net.local_server:
		return "hosting (the server here), %d machine(s)" % Net.local_server.session.connected_machines().size()
	match Net.state:
		NetSession.State.HOSTING:
			return "hosting, %d other machine(s)" % (Net.machines().size() - 1)
		NetSession.State.JOINED:
			return "joined, as machine %d" % Net.local_peer_id()
		NetSession.State.CONNECTING:
			return "connecting"
		NetSession.State.RECONNECTING:
			return "reconnecting"
	return "offline"


## The network stats' text ("" while they're hidden).
func net_text() -> String:
	return _net_label.text if _net_box.visible else ""


## Shows or hides the counter as the setting says - and, `refresh`, puts
## the latest count up.
func _update_fps(refresh: bool) -> void:
	_fps_label.visible = GameSettings.debug_show_fps
	if refresh and _fps_label.visible:
		_fps_wait = FPS_REFRESH
		_fps_label.text = "%d FPS" % roundi(Engine.get_frames_per_second())


## The fps counter's text ("" while it's hidden).
func fps_text() -> String:
	return _fps_label.text if _fps_label.visible else ""


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == TOGGLE_KEY and not _typing():
		get_viewport().set_input_as_handled()
		toggle()
	var touch := event as InputEventScreenTouch
	if touch:
		if touch.pressed:
			if touch.index == 0:
				_touches.clear()  # (the first finger down: any we missed lifting are up)
			_touches[touch.index] = true
			if _touches.size() == TOGGLE_TOUCHES:
				toggle()
		else:
			_touches.erase(touch.index)


## The fingers on the touchscreen now (index -> true).
var _touches := {}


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
	_show_fps.set_pressed_no_signal(GameSettings.debug_show_fps)
	_show_net.set_pressed_no_signal(GameSettings.debug_show_net)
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
