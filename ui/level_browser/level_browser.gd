extends Control
## Level browser: copy preset levels; edit, copy or delete your own levels;
## create new ones in the editor. (Levels are played by picking them in the
## match setup.)
##
## With a controller: LB/RB (Q/E on the keyboard) switch between the Presets
## and My Levels tabs and focus the tab's first button; A selects, B goes back.

@onready var _preset_list: VBoxContainer = %PresetList
@onready var _user_list: VBoxContainer = %UserList
@onready var _new_level_button: Button = %NewLevelButton
@onready var _back_button: Button = %BackButton
@onready var _tabs: TabContainer = %Tabs


func _ready() -> void:
	_new_level_button.pressed.connect(_show_new_level_dialog)
	_back_button.pressed.connect(SceneRouter.goto_main_menu)
	_populate()
	focus_first_button()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		SceneRouter.goto_main_menu()
	elif event.is_action_pressed("ui_tab_previous") or event.is_action_pressed("ui_tab_next"):
		get_viewport().set_input_as_handled()
		var step := -1 if event.is_action_pressed("ui_tab_previous") else 1
		_tabs.current_tab = wrapi(_tabs.current_tab + step, 0, _tabs.get_tab_count())
		focus_first_button()


## Focuses the first button in the open tab (the Back button if it has none).
func focus_first_button() -> void:
	for control in _tabs.get_current_tab_control().find_children("*", "Button", true, false):
		if control.is_visible_in_tree() and not control.is_queued_for_deletion():
			(control as Button).grab_focus()
			return
	_back_button.grab_focus()


func _populate() -> void:
	for list in [_preset_list, _user_list]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()

	for entry in LevelLibrary.PRESETS:
		_preset_list.add_child(_make_row(entry["name"], entry["path"], true))

	var user_levels := LevelLibrary.list_user_levels()
	if user_levels.is_empty():
		var empty := Label.new()
		empty.theme_type_variation = &"MutedLabel"
		empty.text = "No levels yet - press \"New Level\" to build one."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_user_list.add_child(empty)
	for entry in user_levels:
		_user_list.add_child(_make_row(entry["name"], entry["path"], false))


func _make_row(level_name: String, path: String, is_preset: bool) -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"RowPanel"

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)

	var name_label := Label.new()
	name_label.text = level_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	if not is_preset:
		row.add_child(_make_button("Edit", SceneRouter.open_level_editor.bind(path, false)))
	row.add_child(_make_button("Copy", SceneRouter.open_level_editor.bind(path, true)))
	if not is_preset:
		var delete := _make_button("Delete", _confirm_delete.bind(path, level_name))
		delete.theme_type_variation = &"DangerButton"
		row.add_child(delete)
	return panel


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(on_pressed)
	return button


func _confirm_delete(path: String, level_name: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Delete Level"
	dialog.dialog_text = tr("Delete \"%s\"? This cannot be undone.") % level_name
	dialog.ok_button_text = "Delete"
	dialog.confirmed.connect(_delete_level.bind(path))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered()


func _delete_level(path: String) -> void:
	LevelLibrary.delete_level(path)
	if GameSettings.custom_level_path == path:
		GameSettings.custom_level_path = ""
		GameSettings.save_settings()
	_populate()
	focus_first_button()  # the focused Delete button is gone


## How much of the screen's height the list of levels to copy may take.
const NEW_LEVEL_LIST_SHARE := 0.55


## Start blank, or from a copy of any level - presets and your own, in two
## columns, scrolling when there are more than fit on the screen.
func _show_new_level_dialog() -> AcceptDialog:
	var dialog := AcceptDialog.new()
	dialog.title = "New Level"
	dialog.ok_button_text = "Cancel"

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	dialog.add_child(box)

	var blank := _make_button(tr("Start blank  (%d × %d)") % [LevelData.DEFAULT_WIDTH, LevelData.DEFAULT_HEIGHT],
			SceneRouter.open_level_editor.bind("", false))
	blank.theme_type_variation = &"PrimaryButton"
	box.add_child(blank)

	var header := Label.new()
	header.theme_type_variation = &"SectionLabel"
	header.text = "OR START FROM A COPY OF"
	box.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.name = "CopyList"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # a controller scrolls along as it moves down the list
	scroll.custom_minimum_size = Vector2(520, get_viewport_rect().size.y * NEW_LEVEL_LIST_SHARE)
	box.add_child(scroll)
	var groups := VBoxContainer.new()
	groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", 6)
	scroll.add_child(groups)
	for group: Array in [["PRESETS", LevelLibrary.PRESETS], ["MY LEVELS", LevelLibrary.list_user_levels()]]:
		if (group[1] as Array).is_empty():
			continue
		var title := Label.new()
		title.theme_type_variation = &"MutedLabel"
		title.text = group[0]
		groups.add_child(title)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		groups.add_child(grid)
		for entry: Dictionary in group[1]:
			var button := _make_button(entry["name"], SceneRouter.open_level_editor.bind(entry["path"], true))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.clip_text = true
			grid.add_child(button)

	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered()
	blank.grab_focus()
	return dialog
