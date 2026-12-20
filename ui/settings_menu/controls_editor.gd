class_name ControlsEditor
extends VBoxContainer
## Settings > Controls: the control profiles (see Controls) - pick one, make
## a new one (keyboard or controller), duplicate, rename, delete (or reset a
## built-in one) - and what each of the profile's actions is bound to.
##
## Each action has Controls.MAX_BINDINGS input slots. Pressing one waits for
## the input to put there: a key for a keyboard profile; a button, a stick
## or a trigger for a controller one (for the emote, a stick is the whole
## stick: the wheel opens by tilting it). Escape - or waiting CAPTURE_SECONDS
## - leaves it as it was. An input another action had is swapped (see
## Controls.bind). The x next to a slot clears it.
##
## On a phone or tablet only the controller profiles are shown (for
## Bluetooth controllers): there are no keyboards to play with.

## Seconds a slot waits for an input before giving up.
const CAPTURE_SECONDS := 6.0
## Inputs this soon after a slot is pressed are ignored (the press itself).
const CAPTURE_GRACE_MSEC := 200
const UNBOUND_COLOR := Color(1, 0.45, 0.4)
const WAITING_COLOR := Color(1, 0.8, 0.45)
const SLOT_WIDTH := 200

## The profile shown (kept while the screen is reopened).
static var shown_profile := "kb_wasd"

var _profile_option: OptionButton
var _name_edit: LineEdit
var _delete_button: Button
var _bindings_box: VBoxContainer
var _bindings_title: Label
var _status: Label
## Waiting for an input: [action, slot, Button], or [].
var _capture: Array = []
var _capture_started := 0
var _refresh_queued := false
## Keyboard profiles are shown (not on a phone or tablet).
var _keyboards := not Platform.is_mobile()


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	if not _can_show(shown_profile):
		shown_profile = _first_profile()
	_build()
	Controls.profiles_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	# --- Profiles ---
	var rows := _card("PROFILES")
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 10)
	rows.add_child(pick_row)
	pick_row.add_child(_label("Profile", 110))
	_profile_option = OptionButton.new()
	_profile_option.custom_minimum_size.x = 280
	_profile_option.item_selected.connect(func(item: int) -> void:
		shown_profile = _profile_option.get_item_metadata(item)
		_capture = []
		_queue_refresh())
	pick_row.add_child(_profile_option)
	pick_row.add_child(_label("Name", 60))
	_name_edit = LineEdit.new()
	_name_edit.max_length = Controls.MAX_NAME_LENGTH
	_name_edit.custom_minimum_size.x = 220
	_name_edit.text_submitted.connect(func(text: String) -> void:
		Controls.rename_profile(shown_profile, text)
		_name_edit.release_focus())
	_name_edit.focus_exited.connect(func() -> void:
		Controls.rename_profile(shown_profile, _name_edit.text)
		_name_edit.text = Controls.find(shown_profile).get("name", ""))
	pick_row.add_child(_name_edit)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 10)
	rows.add_child(button_row)
	if _keyboards:
		button_row.add_child(_button("New keyboard profile", func() -> void:
			_show(Controls.create_profile(Controls.KEYBOARD))))
	button_row.add_child(_button("New controller profile", func() -> void:
		_show(Controls.create_profile(Controls.CONTROLLER))))
	button_row.add_child(_button("Duplicate", func() -> void:
		var kind: String = Controls.find(shown_profile)["kind"]
		_show(Controls.create_profile(kind, shown_profile))))
	_delete_button = _button("Delete", _on_delete_pressed)
	button_row.add_child(_delete_button)

	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Keyboard profiles are picked as a player's device in the lobby. A controller plays with the controller profile picked next to it there. Emote on a stick: tilt it to open the wheel and point. On a key or button: hold it and point with the movement inputs." if _keyboards \
		else "A controller plays with the controller profile picked next to it in the lobby. Emote on a stick: tilt it to open the wheel and point. On a button: hold it and point with the movement inputs."
	rows.add_child(hint)

	# --- Bindings ---
	var binding_rows := _card("")
	_bindings_title = binding_rows.get_child(0)
	_bindings_box = VBoxContainer.new()
	_bindings_box.add_theme_constant_override("separation", 6)
	binding_rows.add_child(_bindings_box)
	_status = Label.new()
	_status.theme_type_variation = &"MutedLabel"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	binding_rows.add_child(_status)


func _card(title_text: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	card.add_child(rows)
	var title := Label.new()
	title.theme_type_variation = &"SectionLabel"
	title.text = title_text
	rows.add_child(title)
	return rows


func _label(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	return label


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_pressed)
	return button


func _show(id: String) -> void:
	shown_profile = id
	_status.text = ""
	_queue_refresh()


## Rebuilds at the end of the frame: the change may come from a button in a
## row about to be freed, which must finish handling its signal first.
func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _on_delete_pressed() -> void:
	var profile := Controls.find(shown_profile)
	if Controls.is_builtin(shown_profile):
		Controls.reset_profile(shown_profile)
		_status.text = tr("%s is back as it came.") % tr(profile["name"])
		return
	Controls.delete_profile(shown_profile)
	_show("kb_wasd" if profile["kind"] == Controls.KEYBOARD else Controls.DEFAULT_PAD_PROFILE)


## Whether profile `id` is there to show (see _keyboards).
func _can_show(id: String) -> bool:
	var profile := Controls.find(id)
	return not profile.is_empty() and (_keyboards or profile["kind"] != Controls.KEYBOARD)


## The profile shown when the one picked isn't there.
func _first_profile() -> String:
	return "kb_wasd" if _keyboards else Controls.DEFAULT_PAD_PROFILE


## Shows the profiles, and the bindings of the one picked.
func _refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	if not _can_show(shown_profile):
		shown_profile = _first_profile()
	var profile := Controls.find(shown_profile)
	_profile_option.clear()
	for each in Controls.profiles:
		if not _can_show(each["id"]):
			continue
		var kind_name := tr("Keyboard") if each["kind"] == Controls.KEYBOARD else tr("Controller")
		_profile_option.add_item("%s:  %s" % [kind_name, tr(each["name"])])
		_profile_option.set_item_metadata(_profile_option.item_count - 1, each["id"])
		if each["id"] == shown_profile:
			_profile_option.select(_profile_option.item_count - 1)
	if not _name_edit.has_focus():
		_name_edit.text = profile["name"]
	var builtin := Controls.is_builtin(shown_profile)
	_delete_button.text = "Reset to default" if builtin else "Delete"
	_delete_button.theme_type_variation = &"" if builtin else &"DangerButton"
	_bindings_title.text = (tr("KEYBOARD BINDINGS - %s") if profile["kind"] == Controls.KEYBOARD
		else tr("CONTROLLER BINDINGS - %s")) % tr(profile["name"]).to_upper()

	var focused := get_viewport().gui_get_focus_owner() if get_viewport() else null
	var focus_key: String = focused.get_meta(&"binding_slot", "") if focused else ""
	for child in _bindings_box.get_children():
		_bindings_box.remove_child(child)
		child.queue_free()
	for action_name: String in Controls.ACTIONS:
		_bindings_box.add_child(_action_row(profile, action_name))
	if focus_key != "":
		for control in _bindings_box.find_children("*", "Button", true, false):
			if control.get_meta(&"binding_slot", "") == focus_key:
				(control as Control).grab_focus()


func _action_row(profile: Dictionary, action_name: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_label(Controls.ACTION_NAMES[action_name], 150))
	var bindings: Array = profile["bindings"].get(action_name, [])
	for slot in Controls.MAX_BINDINGS:
		var slot_button := Button.new()
		slot_button.custom_minimum_size.x = SLOT_WIDTH
		slot_button.set_meta(&"binding_slot", "%s_%d" % [action_name, slot])
		if slot < bindings.size():
			slot_button.text = Controls.binding_name(bindings[slot])
		else:
			slot_button.text = "Not bound" if slot == 0 else "+"
			if slot == 0:
				slot_button.add_theme_color_override("font_color", UNBOUND_COLOR)
		slot_button.pressed.connect(_start_capture.bind(action_name, mini(slot, bindings.size()), slot_button))
		row.add_child(slot_button)
		var clear := Button.new()
		clear.text = "x"
		clear.tooltip_text = "Clear"
		clear.disabled = slot >= bindings.size()
		clear.set_meta(&"binding_slot", "%s_%d_clear" % [action_name, slot])
		clear.pressed.connect(func() -> void:
			_cancel_capture()
			Controls.unbind(shown_profile, action_name, slot))
		row.add_child(clear)
	return row


# =============================================================================
# WAITING FOR AN INPUT
# =============================================================================

func _start_capture(action_name: String, slot: int, button: Button) -> void:
	_cancel_capture()
	_capture = [action_name, slot, button]
	_capture_started = Time.get_ticks_msec()
	var keyboard: bool = Controls.find(shown_profile)["kind"] == Controls.KEYBOARD
	button.text = "Press a key... (Esc: cancel)" if keyboard else "Press or tilt... (Esc: cancel)"
	button.add_theme_color_override("font_color", WAITING_COLOR)
	button.add_theme_color_override("font_focus_color", WAITING_COLOR)
	_status.text = ""


func is_capturing() -> bool:
	return not _capture.is_empty()


func _cancel_capture() -> void:
	if _capture.is_empty():
		return
	_capture = []
	_queue_refresh()


func _process(_delta: float) -> void:
	if is_capturing() and Time.get_ticks_msec() - _capture_started > CAPTURE_SECONDS * 1000:
		_cancel_capture()


## While waiting, every input is the slot's (nothing else in the menu sees
## it - arrows don't move the focus, B doesn't go back).
func _input(event: InputEvent) -> void:
	if not is_capturing():
		return
	if event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseButton:
		if event.pressed:
			_cancel_capture()
		return
	if event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_cancel_capture()
		return
	if Time.get_ticks_msec() - _capture_started < CAPTURE_GRACE_MSEC:
		return
	var action_name: String = _capture[0]
	var kind: String = Controls.find(shown_profile)["kind"]
	var binding := Controls.binding_from_event(event, kind, action_name == "emote")
	if binding.is_empty():
		return
	put_input(action_name, _capture[1], binding)


## Binds the input waited for (and says what moved, if anything did).
func put_input(action_name: String, slot: int, binding: Dictionary) -> void:
	var profile := Controls.find(shown_profile)
	var before := (profile["bindings"] as Dictionary).duplicate(true)
	_capture = []
	if not Controls.bind(shown_profile, action_name, slot, binding):
		_status.text = tr("%s can't go there.") % Controls.binding_name(binding)
		_queue_refresh()
		return
	_status.text = ""
	for other: String in Controls.ACTIONS:
		if other == action_name:
			continue
		var had: bool = before.get(other, []).any(func(b: Dictionary) -> bool: return Controls.same_input(b, binding))
		if had:
			_status.text = tr("%s was %s's - %s has %s now.") % [Controls.binding_name(binding),
				tr(Controls.ACTION_NAMES[other]), tr(Controls.ACTION_NAMES[other]),
				_names(profile["bindings"].get(other, [])) if not profile["bindings"].get(other, []).is_empty() else tr("nothing")]
	Audio.play_ui(&"ui_confirm")


static func _names(bindings: Array) -> String:
	return ", ".join(bindings.map(func(b: Dictionary) -> String: return Controls.binding_name(b)))
