extends Control
## Players screen: the first step of Local Play (see the main menu), and
## the party screen once online.
##
## - Local Play: the remembered players; Continue -> the match setup.
## - In a party (Online Play: after hosting or joining): everyone's
##   players, ours editable. Every machine says it's Ready; then the host
##   can Create Match (which locks the party - see NetSession.locked -
##   and opens the match setup).
##
## One row per player: their color, input device and character (made on
## the Characters screen - its name, shape and outfit; or a guest). Colors
## and devices are exclusive - ones taken by another player are greyed out
## in the dropdowns; so are characters another player here is. Color and
## device also have "Not selected", which any number of players can pick,
## so two players can swap without shuffling everyone. Leaving the screen
## with someone still "not selected" asks first, and removes them.
##
## In an online party it shows everyone's players: this machine's can be
## edited as usual, other machines' are shown (labelled with their machine).
## Only the host sets the match rules and starts the match; leaving asks
## first - and the host leaving ends the party for everyone.
##
## The player list itself lives in the Lobby autoload; this screen only shows
## and edits it. Rows are rebuilt whenever the Lobby or the connected
## controllers change.

@onready var _player_list: VBoxContainer = %PlayerList
@onready var _scroll: ScrollContainer = %Scroll
@onready var _devices_label: Label = %DevicesLabel
@onready var _problem_label: Label = %ProblemLabel
@onready var _add_button: Button = %AddButton
@onready var _title: Label = %Title
@onready var _back_button: Button = %BackButton
@onready var _match_settings_button: Button = %MatchSettingsButton
@onready var _continue_button: Button = %ContinueButton
@onready var _ready_button: Button = %ReadyButton

const NOT_SELECTED := "Not selected"
## The character dropdown's "make a new one" item.
const NEW_CHARACTER := "<new>"
const READY_COLOR := Color(0.45, 0.9, 0.5)
const NOT_READY_COLOR := Color(1, 0.6, 0.45)
## The player list's height: as tall as this, less if the screen is short
## (it scrolls) - never less than LIST_MIN_HEIGHT.
const LIST_HEIGHT := 420.0
const LIST_MIN_HEIGHT := 150.0

var _rebuild_queued := false
## Who was ready, and whether the party was locked, when the rows were built.
var _shown_ready: Array[int] = []
var _shown_locked := false


func _ready() -> void:
	Lobby.changed.connect(_queue_rebuild)
	Net.state_changed.connect(_queue_rebuild)
	Net.party_changed.connect(_on_party_changed)
	Controls.devices_changed.connect(_queue_rebuild)
	Controls.profiles_changed.connect(_queue_rebuild)
	_add_button.pressed.connect(_on_add_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_continue_button.pressed.connect(_on_continue_pressed)
	_ready_button.toggled.connect(func(on: bool) -> void:
		Audio.play_ui(&"ui_confirm" if on else &"ui_back")
		Net.set_ready(on))
	_match_settings_button.pressed.connect(func() -> void:
		Lobby.save_lobby()
		SceneRouter.goto_match_settings(SceneRouter.LOBBY))
	get_viewport().size_changed.connect(_fit_list)
	_rebuild()
	if _continue_button.visible and not _continue_button.disabled and not Net.is_online():
		_continue_button.grab_focus()
	else:
		_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


## On to the match setup. Hosting: Create Match - once everyone is ready;
## nobody new can join while the match is on.
func _on_continue_pressed() -> void:
	if not Lobby.can_start() or (Net.is_online() and not Net.all_ready()):
		Audio.play_ui(&"ui_error")
		return
	Lobby.save_lobby()
	if Net.is_online():
		Net.lock(true)
	SceneRouter.goto_match_setup()


## Our own players can't be changed while the host creates the match.
static func _editable(index: int) -> bool:
	return Lobby.is_local(index) and not Net.locked


## Someone got ready (or not), or the host locked the party: the rows show
## it. (Not rebuilt for other party news - a name being typed would lose
## focus; the Lobby redraws those.)
func _on_party_changed() -> void:
	if Net.ready_machines != _shown_ready or Net.locked != _shown_locked:
		_queue_rebuild()
	elif is_inside_tree():
		_update_devices_label()
		_update_footer()


## Rebuilds at the end of the frame: the change may come from a dropdown in a
## row we are about to free, so it must finish handling its signal first.
func _queue_rebuild() -> void:
	if not _rebuild_queued:
		_rebuild_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	# Leaving the screen can queue a rebuild (e.g. "Remove & Leave" removes
	# players) that only runs once the screen is gone.
	if not is_inside_tree():
		return
	var focus_key := _focused_key()

	for child in _player_list.get_children():
		_player_list.remove_child(child)
		child.queue_free()
	for index in Lobby.players.size():
		_player_list.add_child(_build_row(index) if _editable(index) else _build_remote_row(index))

	_shown_ready = Net.ready_machines.duplicate()
	_shown_locked = Net.locked
	_update_devices_label()
	_update_footer()
	_fit_list()
	_fit_list.call_deferred()  # once the labels' new sizes are in
	_restore_focus(focus_key)


## Shrinks the player list so the whole screen - the buttons at the bottom
## too - fits (the status line and a problem message take room as well).
func _fit_list() -> void:
	if not is_inside_tree():
		return
	var margin: Control = get_node("Margin")
	var others: float = margin.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	var room: float = get_viewport_rect().size.y - others
	_scroll.custom_minimum_size.y = clampf(room, LIST_MIN_HEIGHT, LIST_HEIGHT)


func _build_row(index: int) -> Control:
	var slot: Dictionary = Lobby.players[index]
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"RowPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	row.add_child(_build_preview(slot))
	row.add_child(_build_model_option(index, slot["model"]))
	row.add_child(_build_device_option(index, slot["device"]))
	if Controls.is_joypad(slot["device"]):
		row.add_child(_build_pad_profile_option(index, slot["device"]))
	row.add_child(_build_character_option(index, slot.get("character", Characters.GUEST)))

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


## Another machine's player: shown, not edited here.
func _build_remote_row(index: int) -> Control:
	var slot: Dictionary = Lobby.players[index]
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"RowPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size.y = 44
	panel.add_child(row)

	row.add_child(_build_preview(slot))

	var name_label := Label.new()
	name_label.text = Lobby.display_name(index)
	name_label.custom_minimum_size.x = 150
	var model: int = slot["model"]
	if model != Lobby.NO_MODEL:
		name_label.add_theme_color_override("font_color", PlayerModels.get_color(model).lightened(0.3))
	row.add_child(name_label)

	var model_label := Label.new()
	model_label.text = PlayerModels.display_name(model) if model != Lobby.NO_MODEL else NOT_SELECTED
	model_label.custom_minimum_size.x = 200
	row.add_child(model_label)

	var machine := Label.new()
	machine.theme_type_variation = &"MutedLabel"
	machine.text = _machine_name(slot["peer"])
	machine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(machine)

	var ready_label := Label.new()
	ready_label.text = "Ready" if Net.is_ready(slot["peer"]) else "Not ready"
	ready_label.add_theme_color_override("font_color", READY_COLOR if Net.is_ready(slot["peer"]) else NOT_READY_COLOR)
	row.add_child(ready_label)
	return panel


## "Host" or "Friend 2" - machines numbered in the order they joined.
static func _machine_name(peer: int) -> String:
	if peer == Net.local_peer_id():
		return "On this machine"
	if peer == NetSession.HOST_PEER:
		return "On the host's machine"
	var index := Net.machines().find(peer)
	return TranslationServer.translate("On friend %d's machine") % maxi(index, 1)


## The player as they'll look: color and outfit.
static func _build_preview(slot: Dictionary) -> ModelPreview:
	var preview := ModelPreview.new()
	preview.custom_minimum_size = Vector2(52, 52)
	preview.model = slot["model"]
	preview.outfit = slot.get("outfit", Cosmetics.default_outfit())
	return preview


## Who they are: one of this machine's characters (others taken by another
## player here are greyed out), or a guest. The last item makes a new one.
func _build_character_option(index: int, current: String) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size.x = 190
	var ids: Array[String] = [Characters.GUEST]
	option.add_item("Guest  (called by color)")
	for character in Characters.characters:
		ids.append(character["id"])
		option.add_item(character["name"])
		option.set_item_disabled(ids.size() - 1, Lobby.is_character_taken(character["id"], index))
	for i in ids.size():
		option.set_item_metadata(i, ids[i])
	option.add_item("Make characters...")
	option.set_item_metadata(ids.size(), NEW_CHARACTER)
	option.select(maxi(ids.find(current), 0))
	option.item_selected.connect(func(item: int) -> void:
		var id: String = option.get_item_metadata(item)
		if id == NEW_CHARACTER:
			Lobby.save_lobby()
			SceneRouter.goto_characters(SceneRouter.LOBBY)
			return
		Lobby.set_character(index, id))
	option.tooltip_text = "Make characters - a name, a shape and an outfit - on the Characters screen."
	option.set_meta("focus_key", "character_%d" % index)
	return option


func _build_model_option(index: int, current: int) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size.x = 150
	# The model is kept in each item's metadata (an item id of -1 would mean
	# "pick one automatically").
	var models: Array[int] = [Lobby.NO_MODEL]
	for model in PlayerModels.count():
		models.append(model)
	for i in models.size():
		var model := models[i]
		option.add_item(NOT_SELECTED if model == Lobby.NO_MODEL else PlayerModels.display_name(model))
		option.set_item_metadata(i, model)
		option.set_item_disabled(i, Lobby.is_model_taken(model, index))
	option.select(models.find(current))
	option.item_selected.connect(func(item: int) -> void:
		Lobby.set_model(index, option.get_item_metadata(item)))
	option.set_meta("focus_key", "model_%d" % index)
	return option


func _build_device_option(index: int, current: String) -> OptionButton:
	var devices: Array[String] = [Lobby.NO_DEVICE]
	devices.append_array(Controls.available_devices())
	if current not in devices:
		devices.append(current)  # an unplugged controller - keep showing it
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in devices.size():
		var device := devices[i]
		var label := NOT_SELECTED if device == Lobby.NO_DEVICE else Controls.device_name(device)
		if device != Lobby.NO_DEVICE and not Controls.is_available(device):
			label += "   (not connected)"
		option.add_item(label)
		option.set_item_metadata(i, device)
		option.set_item_disabled(i, Lobby.is_device_taken(device, index))
	option.select(devices.find(current))
	option.item_selected.connect(func(item: int) -> void:
		Lobby.set_device(index, option.get_item_metadata(item)))
	option.set_meta("focus_key", "device_%d" % index)
	return option


## A controller player's controller profile (Controls.set_pad_profile -
## it goes with the controller).
func _build_pad_profile_option(index: int, device: String) -> OptionButton:
	var option := OptionButton.new()
	option.tooltip_text = "Controller profile (make your own in Settings > Controls)"
	var current := Controls.pad_profile(device)
	for profile in Controls.profiles_of_kind(Controls.CONTROLLER):
		option.add_item(profile["name"])
		option.set_item_metadata(option.item_count - 1, profile["id"])
		if profile["id"] == current:
			option.select(option.item_count - 1)
	option.item_selected.connect(func(item: int) -> void:
		Controls.set_pad_profile(device, option.get_item_metadata(item)))
	option.set_meta("focus_key", "pad_profile_%d" % index)
	return option


func _update_devices_label() -> void:
	var party := _party_status()
	if party != "":
		_devices_label.text = party
		return
	var joypads := Controls.connected_joypads()
	if joypads.is_empty():
		_devices_label.text = "No controllers connected  -  plug one in to add a controller player."
		return
	var names: Array[String] = []
	for index in joypads:
		names.append(Controls.device_name(Controls.joypad_device(index)))
	_devices_label.text = tr_n("%d controller connected:  %s", "%d controllers connected:  %s", joypads.size()) % [
		joypads.size(), ",  ".join(names)]


## Online: "Hosting on port 25565 - 2 machines - ..." or "Joined ... - ..."
func _party_status() -> String:
	var machines := Net.machines().size()
	var count := tr_n("%d machine", "%d machines", machines) % machines
	var ready := Net.machines().filter(Net.is_ready).size()
	var progress := tr("the host is creating the match") if Net.locked \
		else tr("everyone is ready") if ready == machines else tr("%d / %d ready") % [ready, machines]
	match Net.state:
		NetSession.State.HOSTING:
			return tr("Online lobby  -  hosting on port %d (UDP)  -  %s  -  %s") % [Net.hosted_port, count, progress]
		NetSession.State.JOINED:
			return tr("Online lobby  -  joined %s  -  %s  -  %s") % [Net.joined_address, count, progress]
	return ""


func _update_footer() -> void:
	_title.text = "Online Lobby" if Net.is_online() else "Local Play  -  Players"
	_back_button.text = "Close Lobby" if Net.state == NetSession.State.HOSTING \
		else "Leave Lobby" if Net.state == NetSession.State.JOINED else "Back"
	var online := Net.is_online()
	# Online every machine says it's ready (once its own players are set up).
	var me_ready := Net.is_ready(Net.local_peer_id())
	_ready_button.visible = online
	_ready_button.set_pressed_no_signal(me_ready)
	_ready_button.text = "Ready!" if me_ready else "Ready"
	_ready_button.disabled = Net.locked or (not me_ready and not _own_players_set_up())
	_ready_button.add_theme_color_override("font_color", READY_COLOR) if me_ready \
		else _ready_button.remove_theme_color_override("font_color")
	# In a party only the host goes on (to the match setup); the others wait.
	_continue_button.visible = not online or Net.state == NetSession.State.HOSTING
	_continue_button.disabled = not Lobby.can_start() or (online and not Net.all_ready())
	if not online:
		_continue_button.text = "Continue"
	elif Net.all_ready():
		_continue_button.text = "Create Match..."
	else:
		var waiting := Net.machines().filter(func(peer: int) -> bool: return not Net.is_ready(peer)).size()
		_continue_button.text = tr("Waiting for %d not ready") % waiting
	_match_settings_button.disabled = not Net.is_host()
	_match_settings_button.tooltip_text = "" if Net.is_host() else "Only the host sets the match rules."
	var full := Lobby.player_count() >= Lobby.MAX_PLAYERS
	_add_button.disabled = full or Net.locked
	_add_button.text = tr("Lobby full  (%d players)") % Lobby.MAX_PLAYERS if full \
		else tr("+  Add Player  (%d / %d)") % [Lobby.player_count(), Lobby.MAX_PLAYERS]

	var missing := Lobby.players_without_device()
	var unassigned := Lobby.unassigned_players()
	if Lobby.player_count() < Lobby.MIN_PLAYERS:
		_problem_label.text = tr("At least %d players are needed to play.") % Lobby.MIN_PLAYERS
	elif not unassigned.is_empty():
		_problem_label.text = tr("%s selected - pick one, or remove the player.") % _missing_choices(unassigned[0])
	elif not missing.is_empty():
		_problem_label.text = tr("Player %d's controller is not connected - plug it in or pick another device.") % (missing[0] + 1)
	elif not Lobby.keyboard_clashes().is_empty():
		# (not stopping anyone - just so they know)
		var clash: Array = Lobby.keyboard_clashes()[0]
		var keys: Array = clash[2]
		_problem_label.text = tr_n("Heads up: %s and %s share the key %s - change one in Settings > Controls.",
			"Heads up: %s and %s share keys %s - change one in Settings > Controls.", keys.size()) % [
			Lobby.display_name(clash[0]), Lobby.display_name(clash[1]),
			", ".join(keys.slice(0, 4)) + (" ..." if keys.size() > 4 else "")]
	else:
		_problem_label.text = ""
	_problem_label.visible = _problem_label.text != ""


## Our players all have a color and working controls.
static func _own_players_set_up() -> bool:
	for i in Lobby.player_count():
		if Lobby.is_local(i) and (Lobby.players[i]["model"] == Lobby.NO_MODEL
				or Lobby.players[i]["device"] == Lobby.NO_DEVICE):
			return false
	return Lobby.players_without_device().is_empty()


## "Player 3 has no color", "... no controls", or "... no color or controls".
func _missing_choices(index: int) -> String:
	var slot: Dictionary = Lobby.players[index]
	var no_color: bool = slot["model"] == Lobby.NO_MODEL
	var no_controls: bool = slot["device"] == Lobby.NO_DEVICE
	if no_color and no_controls:
		return tr("Player %d has no color or controls") % (index + 1)
	return (tr("Player %d has no color") if no_color else tr("Player %d has no controls")) % (index + 1)


func _on_add_pressed() -> void:
	if Lobby.add_player():
		Audio.play_ui(&"ui_join")
	else:
		Audio.play_ui(&"ui_error")


## Back to the main menu - after asking, if someone is "not selected"
## (they'll be removed). In an online party: asks, then leaves the party.
func _on_back_pressed() -> void:
	if Net.is_online():
		_confirm_leave_party()
		return
	var unassigned := Lobby.unassigned_players()
	if unassigned.is_empty():
		_leave()
		return
	if get_node_or_null("LeaveDialog"):
		return
	var names: Array[String] = []
	for index in unassigned:
		names.append(tr("Player %d") % (index + 1))
	var dialog := ConfirmationDialog.new()
	dialog.name = "LeaveDialog"
	dialog.title = "Leave Players"
	dialog.dialog_text = tr_n("%s has no color or controls selected and will be removed.",
		"%s have no color or controls selected and will be removed.", names.size()) % ", ".join(names)
	if Lobby.player_count() - unassigned.size() < Lobby.MIN_PLAYERS:
		dialog.dialog_text += "\n" + tr("That leaves fewer than %d players.") % Lobby.MIN_PLAYERS
	dialog.ok_button_text = "Remove & Leave"
	dialog.cancel_button_text = "Stay"
	dialog.confirmed.connect(func() -> void:
		Lobby.remove_unassigned_players()
		_leave())
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()  # staying is the safe choice
	Audio.play_ui(&"ui_error")


func _leave() -> void:
	Lobby.save_lobby()
	SceneRouter.goto_main_menu()


func _confirm_leave_party() -> void:
	if get_node_or_null("LeaveDialog"):
		return
	var hosting := Net.state == NetSession.State.HOSTING
	var dialog := ConfirmationDialog.new()
	dialog.name = "LeaveDialog"
	dialog.title = "Close Lobby" if hosting else "Leave Lobby"
	dialog.dialog_text = "Close the lobby? Everyone else will be disconnected." if hosting \
		else "Leave the lobby?"
	dialog.ok_button_text = "Close Lobby" if hosting else "Leave"
	dialog.cancel_button_text = "Stay"
	dialog.confirmed.connect(func() -> void:
		Lobby.save_lobby()
		Net.leave()
		SceneRouter.goto_main_menu())
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()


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
