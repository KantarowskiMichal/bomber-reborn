extends Control
## A settings screen: the player's own settings, or the match rules (which
## one comes from SceneRouter - see SettingsCatalog for what's in each).
## Tabs at the top, sections within each tab, built from the catalog.
## Advanced options only show with "Show advanced" on.
##
## Changing the display settings (mode, resolution, aspect ratio) asks
## whether to keep them, and puts the old ones back after REVERT_SECONDS
## unless "Keep" is pressed - in case the new ones leave the screen unusable.
##
## Works with a controller: A changes the focused option, B goes back, LB/RB
## (Q/E on the keyboard) switch tabs. The row with the focused option is
## highlighted and the list scrolls to keep it in view. Moving onto the tab
## bar and left/right switches tabs too.

## The display settings, which ask before being kept.
const GRAPHICS_KEYS: Array[String] = ["window_mode", "window_resolution", "aspect_ratio"]
const REVERT_SECONDS := 10

const ROW_HIGHLIGHT := Color(1, 1, 1, 0.07)
const ROW_ACCENT := Color(1, 0.69, 0.35, 1)
## The selected tab is filled in, so it doesn't look like the focus outline.
const TAB_SELECTED := Color(1, 0.62, 0.3, 1)
const TAB_SELECTED_TEXT := Color(0.12, 0.07, 0.03, 1)

## Which settings this screen shows: SettingsCatalog.USER or MATCH.
var menu := SettingsCatalog.USER

var _tab := 0
var _tab_buttons: Array[Button] = []
var _return_to := ""
## Share sliders' value labels: group -> { setting key: Label }.
var _share_labels: Dictionary = {}
## Seconds before unconfirmed display settings are put back (a variable so
## tests can shorten it).
var revert_seconds := REVERT_SECONDS
var _row_style := StyleBoxEmpty.new()
var _row_focus_style := StyleBoxFlat.new()

@onready var _title: Label = %Title
@onready var _tab_bar: HBoxContainer = %TabBar
@onready var _advanced_toggle: CheckButton = %AdvancedToggle
@onready var _scroll: ScrollContainer = %Scroll
@onready var _sections_box: VBoxContainer = %Sections
@onready var _reset_button: Button = %ResetButton
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	var request := SceneRouter.take_settings_request()
	menu = request["menu"]
	_return_to = request["return_to"]

	_row_focus_style.bg_color = ROW_HIGHLIGHT
	_row_focus_style.border_color = ROW_ACCENT
	_row_focus_style.border_width_left = 3
	_row_focus_style.set_corner_radius_all(6)
	for style: StyleBox in [_row_style, _row_focus_style]:
		style.content_margin_left = 10
		style.content_margin_right = 10

	_title.text = SettingsCatalog.title(menu)
	_advanced_toggle.button_pressed = GameSettings.show_advanced_settings
	_advanced_toggle.toggled.connect(_on_advanced_toggled)
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_build_tab_bar()
	show_tab(0)
	_focus_first_option()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()
	elif event.is_action_pressed("ui_tab_previous") or event.is_action_pressed("ui_tab_next"):
		get_viewport().set_input_as_handled()
		var step := -1 if event.is_action_pressed("ui_tab_previous") else 1
		show_tab(wrapi(_tab + step, 0, _tab_buttons.size()))
		_focus_first_option()


## Switches to tab `index` (rebuilding its rows).
func show_tab(index: int) -> void:
	_tab = index
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == index)
	_build_rows()
	_scroll.scroll_vertical = 0


func current_tab() -> int:
	return _tab


# =============================================================================
# BUILDING
# =============================================================================

## A tab button as the settings screens have them (the selected one filled
## in), one of `group`. Also used by the level editor's Level Rules
## (LevelRulesScreen).
static func make_tab_button(text: String, group: ButtonGroup) -> Button:
	var selected := StyleBoxFlat.new()
	selected.bg_color = TAB_SELECTED
	selected.set_corner_radius_all(8)
	selected.content_margin_left = 20
	selected.content_margin_right = 20
	selected.content_margin_top = 10
	selected.content_margin_bottom = 10
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.custom_minimum_size.x = 140
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, selected)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, TAB_SELECTED_TEXT)
	return button


func _build_tab_bar() -> void:
	var group := ButtonGroup.new()
	for i in SettingsCatalog.tabs(menu).size():
		var button := make_tab_button(SettingsCatalog.tabs(menu)[i]["tab"], group)
		# Clicking a tab, or moving onto it with a controller, shows it.
		button.pressed.connect(show_tab.bind(i))
		button.focus_entered.connect(func() -> void:
			if _tab != i:
				show_tab(i))
		_tab_bar.add_child(button)
		_tab_buttons.append(button)


func _build_rows() -> void:
	for child in _sections_box.get_children():
		_sections_box.remove_child(child)
		child.queue_free()
	_share_labels.clear()

	var tab: Dictionary = SettingsCatalog.tabs(menu)[_tab]
	for section in SettingsCatalog.visible_sections(tab, GameSettings.show_advanced_settings):
		var card := PanelContainer.new()
		card.theme_type_variation = &"Card"
		_sections_box.add_child(card)

		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 4)
		card.add_child(rows)

		var title := Label.new()
		title.theme_type_variation = &"SectionLabel"
		title.text = section["title"].to_upper()
		rows.add_child(title)

		for item: Dictionary in section["items"]:
			rows.add_child(_make_row(item))
	for group: String in _share_labels:
		_refresh_shares(group)


func _make_row(item: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _row_style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.custom_minimum_size.y = 40
	panel.add_child(row)

	var label := Label.new()
	label.text = item["label"]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)

	var key: String = item["key"]
	var current: Variant = GameSettings.get(key)
	var control: Control

	if item.has("options") or item.has("options_from"):
		var dropdown := OptionButton.new()
		var choices := SettingsCatalog.choices_for(item)
		for choice in choices:
			dropdown.add_item(choice[1])
		dropdown.selected = choices.map(func(choice: Array) -> Variant: return choice[0]).find(current)
		dropdown.custom_minimum_size.x = 300
		dropdown.item_selected.connect(func(index: int) -> void:
			var before: Variant = GameSettings.get(key)
			GameSettings.set(key, choices[index][0])
			if key in GRAPHICS_KEYS and before != choices[index][0]:
				_confirm_graphics({ key: before }))
		control = dropdown
		row.add_child(dropdown)
	elif item.has("step"):
		var step: float = item["step"]
		var is_int := step >= 1.0
		var slider := HSlider.new()
		slider.min_value = item["min"]
		slider.max_value = item["max"]
		slider.step = step
		slider.value = current
		slider.custom_minimum_size.x = 240
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# The wheel over a slider moves the slider - and only the slider: the
		# event is used up here so the list doesn't scroll as well.
		slider.scrollable = false
		slider.gui_input.connect(func(event: InputEvent) -> void:
			var wheel := event as InputEventMouseButton
			if wheel and wheel.pressed and (wheel.button_index == MOUSE_BUTTON_WHEEL_UP \
					or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				slider.value += step if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -step
				slider.accept_event())
		control = slider
		row.add_child(slider)

		var value_label := Label.new()
		value_label.custom_minimum_size.x = 56
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.text = _format_value(slider.value, step)
		row.add_child(value_label)

		var share: String = item.get("share", "")
		if share != "":
			if not _share_labels.has(share):
				_share_labels[share] = {}
			_share_labels[share][key] = value_label

		slider.value_changed.connect(func(value: float) -> void:
			GameSettings.set(key, int(value) if is_int else value)
			if share != "":
				_refresh_shares(share)
			else:
				value_label.text = _format_value(value, step)
		)
	else:
		var toggle := CheckButton.new()
		toggle.button_pressed = bool(current)
		toggle.toggled.connect(func(pressed: bool) -> void: GameSettings.set(key, pressed))
		control = toggle
		row.add_child(toggle)

	control.set_meta(&"setting_key", key)
	# The whole row lights up while its option has the focus.
	control.focus_entered.connect(func() -> void:
		panel.add_theme_stylebox_override("panel", _row_focus_style)
		_keep_card_in_view.call_deferred(panel))
	control.focus_exited.connect(func() -> void: panel.add_theme_stylebox_override("panel", _row_style))
	return panel


## Scrolls so the card (section) holding the focused row shows whole if it
## fits - so the last option doesn't leave its card cut off at the bottom,
## nor the first one its title at the top. A card taller than the view: its
## bottom edge shows on its last row, its top on its first. Runs after the
## ScrollContainer's own follow-focus scrolling.
func _keep_card_in_view(row_ref: Variant) -> void:
	# Untyped: the row may have been freed by now (the tab was rebuilt).
	if not is_instance_valid(row_ref) or not (row_ref as Control).is_inside_tree():
		return
	var row: Control = row_ref
	var rows := row.get_parent()
	var card: Control = rows.get_parent()
	var view := _scroll.get_global_rect()
	var card_rect := card.get_global_rect()
	var fits := card_rect.size.y <= view.size.y
	var is_last := row.get_index() == rows.get_child_count() - 1
	var is_first := row.get_index() == 1  # after the section title
	var scroll := float(_scroll.scroll_vertical)
	if (fits or is_last) and card_rect.end.y > view.end.y:
		scroll += card_rect.end.y - view.end.y
	if (fits or is_first) and card_rect.position.y < view.position.y:
		scroll -= view.position.y - card_rect.position.y
	_scroll.scroll_vertical = roundi(scroll)


## The option for a setting in the current tab (null if not shown).
func get_option(key: String) -> Control:
	for control in _sections_box.find_children("*", "Control", true, false):
		if control.get_meta(&"setting_key", "") == key:
			return control
	return null


func _focus_first_option() -> void:
	for control in _sections_box.find_children("*", "Control", true, false):
		if control.has_meta(&"setting_key"):
			(control as Control).grab_focus()
			return
	_back_button.grab_focus()


## Shows each slider in a share group as its percentage of the group's total
## (all at 0: shown as 0%).
func _refresh_shares(group: String) -> void:
	var labels: Dictionary = _share_labels[group]
	var total := 0.0
	for key: String in labels:
		total += float(GameSettings.get(key))
	for key: String in labels:
		var percent := 100.0 * float(GameSettings.get(key)) / total if total > 0.0 else 0.0
		(labels[key] as Label).text = "%d%%" % roundi(percent)


static func _format_value(value: float, step: float) -> String:
	if step >= 1.0:
		return str(int(value))
	if step >= 0.1:
		return "%.1f" % value
	return "%.2f" % value


# =============================================================================
# BUTTONS
# =============================================================================

func _on_advanced_toggled(on: bool) -> void:
	GameSettings.show_advanced_settings = on
	_build_rows()


## Resets only this screen's settings.
func _on_reset_pressed() -> void:
	var before := _graphics_values()
	GameSettings.reset_keys(SettingsCatalog.keys(menu))
	GameSettings.save_settings()
	_build_rows()
	if _graphics_values() != before:
		_confirm_graphics(before)


func _graphics_values() -> Dictionary:
	var values := {}
	for key in GRAPHICS_KEYS:
		values[key] = GameSettings.get(key)
	return values


## Asks whether to keep the new display settings; `previous` (setting ->
## old value) is put back on "Revert", on closing the box, or after
## revert_seconds with no answer.
func _confirm_graphics(previous: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "KeepGraphicsDialog"
	dialog.title = "Display Settings"
	dialog.ok_button_text = "Keep"
	dialog.cancel_button_text = "Revert"
	var seconds_left := [revert_seconds]
	var update_text := func() -> void:
		dialog.dialog_text = "Keep these display settings?\nGoing back to the old ones in %d second%s." % [
			seconds_left[0], "" if seconds_left[0] == 1 else "s"]
	update_text.call()

	var decided := [false]
	var revert := func() -> void:
		if decided[0]:
			return
		decided[0] = true
		for key: String in previous:
			GameSettings.set(key, previous[key])
		GameSettings.save_settings()
		_build_rows()
		dialog.hide()
	dialog.confirmed.connect(func() -> void:
		decided[0] = true
		GameSettings.save_settings())
	dialog.canceled.connect(revert)

	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.timeout.connect(func() -> void:
		seconds_left[0] -= 1
		if seconds_left[0] <= 0:
			revert.call()
		else:
			update_text.call())
	dialog.add_child(timer)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	timer.start()
	dialog.get_ok_button().grab_focus()


func _on_back_pressed() -> void:
	GameSettings.save_settings()
	SceneRouter.return_from_settings(_return_to)
