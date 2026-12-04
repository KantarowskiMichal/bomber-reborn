extends Control
## Players screen: who plays local games. One row per player with an optional
## name, their model (shape + color) and input device. Models and devices are exclusive - ones
## taken by another player are greyed out in the dropdowns.
##
## The player list itself lives in the Lobby autoload; this screen only shows
## and edits it. Rows are rebuilt whenever the Lobby or the connected
## controllers change.

@onready var _player_list: VBoxContainer = %PlayerList
@onready var _devices_label: Label = %DevicesLabel
@onready var _problem_label: Label = %ProblemLabel
@onready var _add_button: Button = %AddButton
@onready var _done_button: Button = %DoneButton

var _rebuild_queued := false


func _ready() -> void:
	Lobby.changed.connect(_queue_rebuild)
	Controls.devices_changed.connect(_queue_rebuild)
	_add_button.pressed.connect(_on_add_pressed)
	_done_button.pressed.connect(_on_done_pressed)
	_rebuild()
	_done_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_done_pressed()


## Rebuilds at the end of the frame: the change may come from a dropdown in a
## row we are about to free, so it must finish handling its signal first.
func _queue_rebuild() -> void:
	if not _rebuild_queued:
		_rebuild_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	var focus_key := _focused_key()

	for child in _player_list.get_children():
		_player_list.remove_child(child)
		child.queue_free()
	for index in Lobby.players.size():
		_player_list.add_child(_build_row(index))

	_update_devices_label()
	_update_footer()
	_restore_focus(focus_key)


func _build_row(index: int) -> Control:
	var slot: Dictionary = Lobby.players[index]
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"RowPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	var preview := ModelPreview.new()
	preview.model = slot["model"]
	row.add_child(preview)

	row.add_child(_build_name_edit(index, slot))

	row.add_child(_build_model_option(index, slot["model"]))
	row.add_child(_build_device_option(index, slot["device"]))

	var remove_button := Button.new()
	remove_button.text = "Remove"
	remove_button.theme_type_variation = &"DangerButton"
	remove_button.disabled = Lobby.player_count() <= Lobby.MIN_PLAYERS
	remove_button.pressed.connect(func() -> void:
		Audio.play_ui(&"ui_leave")
		Lobby.remove_player(index))
	remove_button.set_meta("focus_key", "remove_%d" % index)
	row.add_child(remove_button)
	return panel


## Optional name. The placeholder shows the color name used when it's empty.
func _build_name_edit(index: int, slot: Dictionary) -> LineEdit:
	var edit := LineEdit.new()
	edit.custom_minimum_size.x = 150
	edit.max_length = Lobby.MAX_NAME_LENGTH
	edit.text = slot.get("name", "")
	edit.placeholder_text = PlayerModels.get_model_name(slot["model"])
	edit.tooltip_text = "Player %d's name (leave empty to use the color)" % (index + 1)
	edit.add_theme_color_override("font_color", PlayerModels.get_color(slot["model"]).lightened(0.3))
	edit.text_changed.connect(func(text: String) -> void: Lobby.set_player_name(index, text))
	edit.set_meta("focus_key", "name_%d" % index)
	return edit


func _build_model_option(index: int, current: int) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size.x = 200
	for model in PlayerModels.count():
		option.add_item(PlayerModels.display_name(model), model)
		option.set_item_disabled(model, Lobby.is_model_taken(model, index))
	option.select(current)
	option.item_selected.connect(func(item: int) -> void:
		Lobby.set_model(index, option.get_item_id(item)))
	option.set_meta("focus_key", "model_%d" % index)
	return option


func _build_device_option(index: int, current: String) -> OptionButton:
	var devices := Controls.available_devices()
	if current not in devices:
		devices.append(current)  # an unplugged controller - keep showing it
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in devices.size():
		var device := devices[i]
		var label := Controls.device_name(device)
		if not Controls.is_available(device):
			label += "   (not connected)"
		option.add_item(label)
		option.set_item_metadata(i, device)
		option.set_item_disabled(i, Lobby.is_device_taken(device, index))
	option.select(devices.find(current))
	option.item_selected.connect(func(item: int) -> void:
		Lobby.set_device(index, option.get_item_metadata(item)))
	option.set_meta("focus_key", "device_%d" % index)
	return option


func _update_devices_label() -> void:
	var joypads := Controls.connected_joypads()
	if joypads.is_empty():
		_devices_label.text = "No controllers connected  -  plug one in to add a controller player."
		return
	var names: Array[String] = []
	for index in joypads:
		names.append(Controls.device_name(Controls.joypad_device(index)))
	_devices_label.text = "%d controller%s connected:  %s" % [
		joypads.size(), "" if joypads.size() == 1 else "s", ",  ".join(names)]


func _update_footer() -> void:
	var full := Lobby.player_count() >= Lobby.MAX_PLAYERS
	_add_button.disabled = full
	_add_button.text = "Lobby full  (%d players)" % Lobby.MAX_PLAYERS if full \
		else "+  Add Player  (%d / %d)" % [Lobby.player_count(), Lobby.MAX_PLAYERS]

	var missing := Lobby.players_without_device()
	if Lobby.player_count() < Lobby.MIN_PLAYERS:
		_problem_label.text = "At least %d players are needed to play." % Lobby.MIN_PLAYERS
	elif not missing.is_empty():
		_problem_label.text = "Player %d's controller is not connected - plug it in or pick another device." % (missing[0] + 1)
	else:
		_problem_label.text = ""
	_problem_label.visible = _problem_label.text != ""


func _on_add_pressed() -> void:
	if Lobby.add_player():
		Audio.play_ui(&"ui_join")
	else:
		Audio.play_ui(&"ui_error")
		_problem_label.text = "No free input device - plug in another controller."
		_problem_label.show()


func _on_done_pressed() -> void:
	Lobby.save_lobby()
	SceneRouter.goto_main_menu()


func _focused_key() -> String:
	var focused := get_viewport().gui_get_focus_owner()
	if focused and focused.has_meta("focus_key"):
		return focused.get_meta("focus_key")
	return ""


func _restore_focus(key: String) -> void:
	if key == "":
		return
	for control in _player_list.find_children("*", "Control", true, false):
		if control.get_meta("focus_key", "") == key and control is Control:
			(control as Control).grab_focus()
			return
	_add_button.grab_focus()
