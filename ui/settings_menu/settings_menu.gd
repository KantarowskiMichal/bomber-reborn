extends Control
## A settings screen: the player's own settings, or the match rules (which
## one comes from SceneRouter - see SettingsCatalog for what's in each).
## Tabs at the top, sections within each tab, built from the catalog.
## Advanced options only show with "Show advanced" on.
##
## Number settings have a slider and a box to type the value in. Linked
## percentages (SettingsCatalog "linked" - what crates drop) add up to 100:
## moving one's slider rebalances the rest of its group in proportion;
## typing one in doesn't, and the group's total shows whether it's right.
## Going back with a group that doesn't add up asks to fix it - or puts it
## back as it was when the screen opened.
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
const HEADING_COLOR := Color(1, 0.8, 0.55, 1)
const TOTAL_OK_COLOR := Color(0.6, 0.9, 0.6, 1)
const TOTAL_BAD_COLOR := Color(1, 0.4, 0.35, 1)

## Which settings this screen shows: SettingsCatalog.USER or MATCH.
var menu := SettingsCatalog.USER

var _tab := 0
var _tab_buttons: Array[Button] = []
var _return_to := ""
## Share sliders' value labels: group -> { setting key: Label }.
var _share_labels: Dictionary = {}
## Number settings in the tab shown: key -> [item, HSlider, LineEdit].
var _numbers: Dictionary = {}
## Linked groups' totals in the tab shown: group -> Label.
var _linked_totals: Dictionary = {}
## Each linked setting's value when the screen opened (what a group that
## doesn't add up is put back to).
var _linked_start: Dictionary = {}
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
	if Platform.is_mobile():  # (the keys and buttons hints - tapped here)
		for hint: String in ["Margin/Layout/TabRow/PreviousHint", "Margin/Layout/TabRow/NextHint", "Margin/Layout/ControlsHint"]:
			(get_node(hint) as Control).hide()

	_row_focus_style.bg_color = ROW_HIGHLIGHT
	_row_focus_style.border_color = ROW_ACCENT
	_row_focus_style.border_width_left = 3
	_row_focus_style.set_corner_radius_all(6)
	for style: StyleBox in [_row_style, _row_focus_style]:
		style.content_margin_left = 10
		style.content_margin_right = 10

	for keys: Array in SettingsCatalog.linked_groups(menu).values():
		for key: String in keys:
			_linked_start[key] = GameSettings.get(key)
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
	_numbers.clear()
	_linked_totals.clear()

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
		title.text = tr(section["title"]).to_upper()
		rows.add_child(title)

		var items: Array = section["items"]
		for i in items.size():
			var item: Dictionary = items[i]
			if SettingsCatalog.is_heading(item):
				var next: Dictionary = items[i + 1] if i + 1 < items.size() else {}
				rows.add_child(_make_heading(item["heading"], next.get("linked", "")))
			else:
				rows.add_child(_make_row(item))
	# A tab with more than settings: Controls has the control profiles.
	if tab.get("custom", "") == "controls":
		var editor := ControlsEditor.new()
		editor.name = "ControlsEditor"
		_sections_box.add_child(editor)
	for group: String in _share_labels:
		_refresh_shares(group)
	for group: String in _linked_totals:
		_refresh_total(group)


## A subsection's heading - over a linked group, with the group's total.
func _make_heading(text: String, linked: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 34
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(margin)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", HEADING_COLOR)
	margin.add_child(label)
	if linked != "":
		var total := Label.new()
		total.name = "Total"
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		total.custom_minimum_size.x = 200
		row.add_child(total)
		_linked_totals[linked] = total
	return row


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
			if key == "language":  # (what's put together from pieces: again, in the new language)
				show_tab.call_deferred(_tab)
			if key in GRAPHICS_KEYS and before != choices[index][0]:
				_confirm_graphics({ key: before }))
		control = dropdown
		row.add_child(dropdown)
	elif item.has("step"):
		var step: float = item["step"]
		var slider := HSlider.new()
		slider.min_value = item["min"]
		slider.max_value = item["max"]
		slider.step = step
		slider.value = SettingsCatalog.to_shown(item, float(current))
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

		# The value, typed in (Enter, or moving on, takes it).
		var field := LineEdit.new()
		field.custom_minimum_size.x = 72
		field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		field.select_all_on_focus = true
		field.text = SettingsCatalog.field_text(item, SettingsCatalog.to_shown(item, float(current)))
		field.text_submitted.connect(func(_text: String) -> void: _take_typed(key))
		field.focus_exited.connect(_take_typed.bind(key))
		field.set_meta(&"field_of", key)
		row.add_child(field)
		_numbers[key] = [item, slider, field]
		_highlight_row_on_focus(field, panel)

		var share: String = item.get("share", "")
		if share != "":
			var value_label := Label.new()
			value_label.custom_minimum_size.x = 56
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(value_label)
			if not _share_labels.has(share):
				_share_labels[share] = {}
			_share_labels[share][key] = value_label

		slider.value_changed.connect(func(value: float) -> void:
			GameSettings.set(key, SettingsCatalog.from_shown(item, value))
			field.text = SettingsCatalog.field_text(item, value)
			if share != "":
				_refresh_shares(share)
			if item.has("linked"):
				_rebalance(item["linked"], key)
		)
	else:
		var toggle := CheckButton.new()
		toggle.button_pressed = bool(current)
		toggle.toggled.connect(func(pressed: bool) -> void: GameSettings.set(key, pressed))
		control = toggle
		row.add_child(toggle)

	control.set_meta(&"setting_key", key)
	_highlight_row_on_focus(control, panel)
	return panel


## The whole row lights up while one of its controls has the focus.
func _highlight_row_on_focus(control: Control, panel: PanelContainer) -> void:
	control.focus_entered.connect(func() -> void:
		panel.add_theme_stylebox_override("panel", _row_focus_style)
		_keep_card_in_view.call_deferred(panel))
	control.focus_exited.connect(func() -> void: panel.add_theme_stylebox_override("panel", _row_style))


## A number typed into a setting's box: taken if it's a number (kept within
## the slider's range, whole for a whole-number setting) - else the box
## shows the value again. A linked one leaves the rest of its group alone.
func _take_typed(key: String) -> void:
	if not _numbers.has(key):
		return
	var item: Dictionary = _numbers[key][0]
	var slider: HSlider = _numbers[key][1]
	var field: LineEdit = _numbers[key][2]
	if not is_instance_valid(field):
		return
	var typed: Variant = SettingsCatalog.parse_typed(item, field.text)
	if typed != null:
		var shown: float = typed
		GameSettings.set(key, SettingsCatalog.from_shown(item, shown))
		slider.set_value_no_signal(shown)
		if item.has("share"):
			_refresh_shares(item["share"])
		if item.has("linked"):
			_refresh_total(item["linked"])
	field.text = SettingsCatalog.field_text(item, SettingsCatalog.to_shown(item, float(GameSettings.get(key))))


## Linked: `key` was moved - the rest of its group takes what's left of 100,
## in proportion to what they had (evenly, if they had nothing).
func _rebalance(group: String, key: String) -> void:
	var others: Array = SettingsCatalog.linked_groups(menu)[group].filter(func(other: String) -> bool:
		return other != key)
	var left := maxi(100 - int(GameSettings.get(key)), 0)
	var shares := GameSettings.to_percentages(others.map(func(other: String) -> float:
		return float(GameSettings.get(other))), left)
	for i in others.size():
		GameSettings.set(others[i], shares[i])
		if _numbers.has(others[i]):
			var item: Dictionary = _numbers[others[i]][0]
			(_numbers[others[i]][1] as HSlider).set_value_no_signal(shares[i])
			(_numbers[others[i]][2] as LineEdit).text = SettingsCatalog.field_text(item, shares[i])
	_refresh_total(group)


## A linked group's settings added up.
func linked_total(group: String) -> int:
	var total := 0
	for key: String in SettingsCatalog.linked_groups(menu)[group]:
		total += int(GameSettings.get(key))
	return total


## The linked groups that don't add up to 100.
func unbalanced_groups() -> Array[String]:
	var result: Array[String] = []
	for group: String in SettingsCatalog.linked_groups(menu):
		if linked_total(group) != 100:
			result.append(group)
	return result


func _refresh_total(group: String) -> void:
	if not _linked_totals.has(group):
		return
	var label: Label = _linked_totals[group]
	var total := linked_total(group)
	label.text = tr("Total %d%%") % total if total == 100 else tr("Total %d%% - must be 100%%") % total
	label.add_theme_color_override("font_color", TOTAL_OK_COLOR if total == 100 else TOTAL_BAD_COLOR)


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
	var controls := _sections_box.find_children("*", "Control", true, false)
	for control: Control in controls:
		if control.has_meta(&"setting_key"):
			control.grab_focus()
			return
	for control: Control in controls:  # (a tab with no settings, e.g. Controls: its first button)
		if control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree():
			control.grab_focus()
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
		dialog.dialog_text = tr_n("Keep these display settings?\nGoing back to the old ones in %d second.",
			"Keep these display settings?\nGoing back to the old ones in %d seconds.", seconds_left[0]) % seconds_left[0]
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


## Saves and goes back - unless a linked group doesn't add up to 100: then
## asks to fix it, or to put it back as it was (see _confirm_unbalanced).
func _on_back_pressed() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused and focused.has_meta(&"field_of"):
		_take_typed(focused.get_meta(&"field_of"))  # (what's typed there counts)
	var unbalanced := unbalanced_groups()
	if not unbalanced.is_empty():
		_confirm_unbalanced(unbalanced)
		return
	_leave()


## Linked groups back as they were when the screen opened.
func put_back(groups: Array[String]) -> void:
	for group in groups:
		for key: String in SettingsCatalog.linked_groups(menu)[group]:
			GameSettings.set(key, _linked_start[key])
	_build_rows()


## Shows the tab with setting `key`, its box focused.
func _show_setting(key: String) -> void:
	if not _numbers.has(key):
		var tabs := SettingsCatalog.tabs(menu)
		for i in tabs.size():
			if key in SettingsCatalog.keys_in_tab(tabs[i]):
				show_tab(i)
				break
	if _numbers.has(key):
		(_numbers[key][2] as LineEdit).grab_focus()


func _leave() -> void:
	GameSettings.save_settings()
	SceneRouter.return_from_settings(_return_to)


## Linked groups that don't add up to 100: "Fix them" (or closing the box)
## stays, showing the first; "Put them back" restores them as they were
## when the screen opened, and goes back.
func _confirm_unbalanced(groups: Array[String]) -> void:
	var lines: Array[String] = []
	for group in groups:
		lines.append("  %s: %d%%" % [tr(SettingsCatalog.linked_group_title(group)), linked_total(group)])
	var dialog := ConfirmationDialog.new()
	dialog.name = "UnbalancedDialog"
	dialog.title = "Chances Don't Add Up"
	dialog.dialog_text = tr("These chances must add up to 100%%:\n%s\n\nFix them, or they will be put back to what they were.") \
		% "\n".join(lines)
	dialog.ok_button_text = "Fix them"
	dialog.cancel_button_text = "Put them back"
	dialog.get_cancel_button().pressed.connect(func() -> void:
		put_back(groups)
		_leave())
	dialog.confirmed.connect(_show_setting.bind(SettingsCatalog.linked_groups(menu)[groups[0]][0]))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	dialog.get_ok_button().grab_focus()
