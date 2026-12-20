extends Control
## Characters screen (from the main menu, or the Players screen): make the
## characters players pick in the lobby - each a name, a shape and an outfit
## (a hat, something for the eyes, the body and the hand - see Cosmetics).
## Everything is saved as it's changed (see Characters).
##
## Left: the characters, and New / Delete. Right: the one picked - a big
## preview (in any player color: the color is picked in the lobby) and a
## row per slot to flip through its items. Works with a controller: every
## control is a button; B / Esc goes back.

const PREVIEW_SIZE := Vector2(220, 220)

## Where Back goes (SceneRouter.MAIN_MENU or SceneRouter.LOBBY).
var return_to := SceneRouter.MAIN_MENU

var _selected := ""
## The preview's color (only for looking - see PlayerModels).
var _preview_color := 0
var _list: VBoxContainer
var _editor: VBoxContainer
var _empty_hint: Label
var _preview: ModelPreview
var _name_edit: LineEdit
var _color_label: Label
var _delete_button: Button
var _back_button: Button
## Each slot's item name label (see _build_slot_row).
var _item_labels := {}


func _ready() -> void:
	return_to = SceneRouter.take_characters_return()
	_build()
	Characters.changed.connect(_refresh_list)
	if not Characters.characters.is_empty():
		_select(Characters.characters[0]["id"])
	_refresh_list()
	_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _name_edit.has_focus():
		get_viewport().set_input_as_handled()
		_go_back()


func _go_back() -> void:
	SceneRouter.return_from_characters(return_to)


# =============================================================================
# BUILDING THE SCREEN
# =============================================================================

func _build() -> void:
	# (on a phone everything's drawn bigger - see Platform.ui_scale - so
	# there's less room)
	var phone := Platform.is_phone()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20 if phone else 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12 if phone else 28)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10 if phone else 18)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "Characters"
	title.theme_type_variation = &"HeaderLabel"
	layout.add_child(title)
	var hint := Label.new()
	hint.text = "Make the characters you play as - pick one for each player in the lobby (the color is picked there)."
	hint.theme_type_variation = &"MutedLabel"
	layout.add_child(hint)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 24)
	layout.add_child(columns)
	columns.add_child(_build_list_column())
	columns.add_child(_build_editor_column())

	var footer := HBoxContainer.new()
	_back_button = Button.new()
	_back_button.text = "Back to Players" if return_to == SceneRouter.LOBBY else "Back"
	_back_button.custom_minimum_size.x = 160
	_back_button.pressed.connect(_go_back)
	footer.add_child(_back_button)
	layout.add_child(footer)


func _build_list_column() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.custom_minimum_size.x = 280
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var new_button := Button.new()
	new_button.name = "NewButton"
	new_button.text = "+  New Character"
	new_button.theme_type_variation = &"PrimaryButton"
	new_button.pressed.connect(_on_new_pressed)
	column.add_child(new_button)
	_delete_button = Button.new()
	_delete_button.text = "Delete"
	_delete_button.theme_type_variation = &"DangerButton"
	_delete_button.pressed.connect(_on_delete_pressed)
	column.add_child(_delete_button)
	return card


func _build_editor_column() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# (scrolls where the screen's short - a phone's)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_empty_hint = Label.new()
	_empty_hint.text = "No characters yet - press New Character to make one."
	_empty_hint.theme_type_variation = &"MutedLabel"
	_empty_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stack.add_child(_empty_hint)

	var phone := Platform.is_phone()  # (tighter - see _build)
	_editor = VBoxContainer.new()
	_editor.add_theme_constant_override("separation", 6 if phone else 10)
	stack.add_child(_editor)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	_editor.add_child(top)

	var preview_column := VBoxContainer.new()
	top.add_child(preview_column)
	_preview = ModelPreview.new()
	_preview.custom_minimum_size = PREVIEW_SIZE
	preview_column.add_child(_preview)
	var colors := HBoxContainer.new()
	colors.alignment = BoxContainer.ALIGNMENT_CENTER
	colors.add_child(_arrow("<", func() -> void: _cycle_preview_color(-1), "color_prev"))
	_color_label = Label.new()
	_color_label.custom_minimum_size.x = 110
	_color_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colors.add_child(_color_label)
	colors.add_child(_arrow(">", func() -> void: _cycle_preview_color(1), "color_next"))
	preview_column.add_child(colors)

	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 5 if phone else 10)
	top.add_child(fields)
	var name_label := Label.new()
	name_label.text = "Name"
	name_label.theme_type_variation = &"SectionLabel"
	fields.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.max_length = Lobby.MAX_NAME_LENGTH
	_name_edit.text_submitted.connect(func(_text: String) -> void: _name_edit.release_focus())
	_name_edit.focus_exited.connect(func() -> void: Characters.rename(_selected, _name_edit.text))
	fields.add_child(_name_edit)
	var look_label := Label.new()
	look_label.text = "Look"
	look_label.theme_type_variation = &"SectionLabel"
	fields.add_child(look_label)
	for slot in Cosmetics.MENU_ORDER:
		fields.add_child(_build_slot_row(slot))
	return card


## "Hat   <  Top hat  >"
func _build_slot_row(slot: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = Cosmetics.SLOT_NAMES[slot]
	label.custom_minimum_size.x = 80
	row.add_child(label)
	row.add_child(_arrow("<", func() -> void: _cycle_item(slot, -1), "%s_prev" % slot))
	var item_label := Label.new()
	item_label.custom_minimum_size.x = 150
	item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(item_label)
	_item_labels[slot] = item_label
	row.add_child(_arrow(">", func() -> void: _cycle_item(slot, 1), "%s_next" % slot))
	return row


func _arrow(text: String, on_pressed: Callable, key: String) -> Button:
	var button := Button.new()
	button.name = key
	button.text = text
	button.custom_minimum_size = Vector2(44, 36)
	button.pressed.connect(on_pressed)
	return button


# =============================================================================
# ACTIONS
# =============================================================================

func _on_new_pressed() -> void:
	var character := Characters.create()
	if character.is_empty():
		Audio.play_ui(&"ui_error")
		return
	Audio.play_ui(&"ui_join")
	_select(character["id"])
	_refresh_list()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _on_delete_pressed() -> void:
	if _selected == "" or get_node_or_null("DeleteDialog"):
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "DeleteDialog"
	dialog.title = "Delete Character"
	dialog.dialog_text = tr("Delete %s?") % Characters.find(_selected).get("name", "")
	dialog.ok_button_text = "Delete"
	dialog.cancel_button_text = "Keep"
	dialog.confirmed.connect(func() -> void:
		Characters.delete(_selected)
		Audio.play_ui(&"ui_leave")
		_select(Characters.characters[0]["id"] if not Characters.characters.is_empty() else "")
		_refresh_list())
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()


## The next (step 1) or previous (-1) item in a slot, round and round.
func _cycle_item(slot: String, step: int) -> void:
	var character := Characters.find(_selected)
	if character.is_empty():
		return
	var choices := Cosmetics.choices(slot)
	var at := choices.find(character["outfit"][slot])
	Characters.dress(_selected, slot, choices[posmod(at + step, choices.size())])
	Audio.play_ui(&"ui_toggle")
	_show_selected()


func _cycle_preview_color(step: int) -> void:
	_preview_color = posmod(_preview_color + step, PlayerModels.count())
	_show_selected()


func _select(id: String) -> void:
	if _selected != "" and _name_edit.text != "":
		Characters.rename(_selected, _name_edit.text)  # (a name being typed)
	_selected = id
	_show_selected()


# =============================================================================
# SHOWING IT
# =============================================================================

func _refresh_list() -> void:
	if Characters.find(_selected).is_empty():
		_selected = Characters.characters[0]["id"] if not Characters.characters.is_empty() else ""
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	for character in Characters.characters:
		var button := Button.new()
		button.text = character["name"]
		button.toggle_mode = true
		button.button_group = group
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.set_pressed_no_signal(character["id"] == _selected)
		var id: String = character["id"]
		button.pressed.connect(func() -> void: _select(id))
		_list.add_child(button)
	_show_selected()


func _show_selected() -> void:
	var character := Characters.find(_selected)
	var has := not character.is_empty()
	_editor.visible = has
	_empty_hint.visible = not has
	_delete_button.disabled = not has
	if not has:
		return
	if not _name_edit.has_focus():
		_name_edit.text = character["name"]
	_preview.model = _preview_color
	_preview.outfit = character["outfit"]
	_color_label.text = PlayerModels.get_model_name(_preview_color)
	for slot: String in _item_labels:
		(_item_labels[slot] as Label).text = Cosmetics.item_name(slot, character["outfit"][slot])
