class_name LevelRulesScreen
extends Control
## The level editor's Level Rules screen: match rules the level brings along
## (LevelData.settings) - e.g. everyone starts with kick on a gimmick level.
## It covers the editor (the level stays open underneath) and looks like the
## Match Settings screen (SettingsCatalog.MATCH): its tabs along the top, a
## card per section, advanced rules only with "Show advanced" on (the same
## switch - but rules the level sets always show). Ticking a rule makes the
## level set it, to the value beside it (at first the player's own Match
## Settings value); unticked rules stay whatever the match is played with.
## Changes go into the level as they're made. Done, or B / Esc, goes back to
## the editor; LB / RB (Q / E) switch tabs.

## The level's rules are about to change (the first change since the
## screen opened - for one undo step per visit).
signal about_to_change
## The level's rules changed.
signal changed
## Done: back to the editor.
signal closed

## For its tab buttons and background (the same as the settings screens').
const SettingsMenuScript := preload("res://ui/settings_menu/settings_menu.gd")
const MenuBackgroundScript := preload("res://ui/components/menu_background.gd")

const HELP := "Ticked rules are used whenever this level is played - in a match too, unless the match setup turns levels' own rules off. The rest are the match's own."

var _level: LevelData
var _recorded := false
var _tab := 0
var _tab_buttons: Array[Button] = []
## The shown tab's rules: setting key -> [its tick box, its value control].
var _rows: Dictionary = {}
var _scroll: ScrollContainer
var _sections: VBoxContainer
var _advanced_toggle: CheckButton
var _done_button: Button


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing reaches the editor under it
	var background := Control.new()
	background.set_script(MenuBackgroundScript)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "Level Rules"
	title.theme_type_variation = &"HeaderLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)
	var help := Label.new()
	help.text = HELP
	help.theme_type_variation = &"MutedLabel"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(help)

	# The tabs, as on the Match Settings screen.
	var tab_row := HBoxContainer.new()
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.add_theme_constant_override("separation", 12)
	layout.add_child(tab_row)
	tab_row.add_child(_hint("LB / Q"))
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	tab_row.add_child(tab_bar)
	tab_row.add_child(_hint("RB / E"))
	var group := ButtonGroup.new()
	var tabs := SettingsCatalog.tabs(SettingsCatalog.MATCH)
	for i in tabs.size():
		var button: Button = SettingsMenuScript.make_tab_button(tabs[i]["tab"], group)
		button.pressed.connect(show_tab.bind(i))
		tab_bar.add_child(button)
		_tab_buttons.append(button)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(center)
	_sections = VBoxContainer.new()
	_sections.custom_minimum_size = Vector2(780, 0)
	_sections.add_theme_constant_override("separation", 16)
	center.add_child(_sections)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	layout.add_child(footer)
	_advanced_toggle = CheckButton.new()
	_advanced_toggle.text = "Show advanced"
	_advanced_toggle.button_pressed = GameSettings.show_advanced_settings
	_advanced_toggle.toggled.connect(func(on: bool) -> void:
		GameSettings.show_advanced_settings = on
		GameSettings.save_settings()
		show_tab(_tab))
	footer.add_child(_advanced_toggle)
	var clear_button := Button.new()
	clear_button.text = "Clear All"
	clear_button.theme_type_variation = &"DangerButton"
	clear_button.custom_minimum_size.x = 240
	clear_button.pressed.connect(_clear_all)
	footer.add_child(clear_button)
	_done_button = Button.new()
	_done_button.text = "Done"
	_done_button.theme_type_variation = &"PrimaryButton"
	_done_button.custom_minimum_size.x = 240
	_done_button.pressed.connect(close)
	footer.add_child(_done_button)
	layout.add_child(_hint("A / Enter: change    B / Esc: done    LB RB / Q E: switch tabs"))


func _hint(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"MutedLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## While open: B / Esc is Done, LB / RB switch tabs.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("ui_tab_previous") or event.is_action_pressed("ui_tab_next"):
		get_viewport().set_input_as_handled()
		var step := -1 if event.is_action_pressed("ui_tab_previous") else 1
		show_tab(wrapi(_tab + step, 0, _tab_buttons.size()))


## Opens the screen on the level's rules.
func open(level: LevelData) -> void:
	_level = level
	_recorded = false
	_advanced_toggle.set_pressed_no_signal(GameSettings.show_advanced_settings)
	show_tab(0)
	show()
	_done_button.grab_focus()


## Back to the editor.
func close() -> void:
	hide()
	closed.emit()


## Switches to tab `index` (rebuilding its cards).
func show_tab(index: int) -> void:
	_tab = index
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == index)
	_rows.clear()
	for child in _sections.get_children():
		_sections.remove_child(child)
		child.queue_free()
	var tab: Dictionary = SettingsCatalog.tabs(SettingsCatalog.MATCH)[index]
	for section: Dictionary in SettingsCatalog.visible_sections(tab, GameSettings.show_advanced_settings,
			func(item: Dictionary) -> bool: return _level.settings.has(item["key"])):  # (those always show)
		var items: Array = section["items"]
		var card := PanelContainer.new()
		card.theme_type_variation = &"Card"
		_sections.add_child(card)
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 4)
		card.add_child(rows)
		var title_label := Label.new()
		title_label.theme_type_variation = &"SectionLabel"
		title_label.text = tr(section["title"]).to_upper()
		rows.add_child(title_label)
		for item: Dictionary in items:
			rows.add_child(_make_heading(item["heading"]) if SettingsCatalog.is_heading(item) else _make_row(item))
	_scroll.scroll_vertical = 0


func current_tab() -> int:
	return _tab


## Shows the tab with the rule (e.g. to change it from code).
func show_tab_of(key: String) -> void:
	var tabs := SettingsCatalog.tabs(SettingsCatalog.MATCH)
	for i in tabs.size():
		for section: Dictionary in tabs[i]["sections"]:
			for item: Dictionary in SettingsCatalog.settings_in(section["items"]):
				if item["key"] == key:
					if not _rows.has(key):
						if item.get("advanced", false) and not GameSettings.show_advanced_settings \
								and not _level.settings.has(key):  # (those always show)
							_advanced_toggle.button_pressed = true
						show_tab(i)
					return


## Is the rule ticked (the level sets it)?
func is_set(key: String) -> bool:
	return _level.settings.has(key)


## Ticks or unticks a rule (as clicking its box does).
func set_rule(key: String, on: bool) -> void:
	show_tab_of(key)
	(_rows[key][0] as CheckBox).button_pressed = on


## A subsection's heading.
func _make_heading(text: String) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 8)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(1, 0.8, 0.55, 1))
	margin.add_child(label)
	return margin


func _make_row(item: Dictionary) -> Control:
	var key: String = item["key"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var tick := CheckBox.new()
	tick.text = item["label"]
	tick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tick.button_pressed = _level.settings.has(key)
	row.add_child(tick)
	var value: Variant = _level.settings.get(key, GameSettings.get(key))
	var control: Control
	if item.has("options") or item.has("options_from"):
		var dropdown := OptionButton.new()
		var choices := SettingsCatalog.choices_for(item)
		for choice in choices:
			dropdown.add_item(choice[1])
		dropdown.selected = maxi(choices.map(func(choice: Array) -> Variant: return choice[0]).find(value), 0)
		dropdown.custom_minimum_size.x = 220
		dropdown.item_selected.connect(func(index: int) -> void: _set_value(key, choices[index][0]))
		control = dropdown
		row.add_child(dropdown)
	elif item.has("step"):
		var step: float = item["step"]
		var slider := HSlider.new()
		slider.min_value = item["min"]
		slider.max_value = item["max"]
		slider.step = step
		slider.value = SettingsCatalog.to_shown(item, float(value))
		slider.custom_minimum_size.x = 180
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# The value, typed in (Enter, or moving on, takes it).
		var field := LineEdit.new()
		field.custom_minimum_size.x = 72
		field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		field.select_all_on_focus = true
		field.text = SettingsCatalog.field_text(item, SettingsCatalog.to_shown(item, float(value)))
		var take_typed := func() -> void:
			var typed: Variant = SettingsCatalog.parse_typed(item, field.text)
			if typed != null and is_set(key):
				slider.set_value_no_signal(typed)
				_set_value(key, SettingsCatalog.from_shown(item, typed))
			var now: Variant = _level.settings.get(key, GameSettings.get(key))
			field.text = SettingsCatalog.field_text(item, SettingsCatalog.to_shown(item, float(now)))
		field.text_submitted.connect(func(_text: String) -> void: take_typed.call())
		field.focus_exited.connect(take_typed)
		slider.value_changed.connect(func(new_value: float) -> void:
			field.text = SettingsCatalog.field_text(item, new_value)
			_set_value(key, SettingsCatalog.from_shown(item, new_value)))
		control = slider
		row.add_child(slider)
		row.add_child(field)
		slider.set_meta(&"field", field)
	else:
		var toggle := CheckButton.new()
		toggle.button_pressed = bool(value)
		toggle.toggled.connect(func(on: bool) -> void: _set_value(key, on))
		control = toggle
		row.add_child(toggle)
	_set_enabled(control, tick.button_pressed)
	tick.toggled.connect(func(on: bool) -> void:
		_set_enabled(control, on)
		_change()
		if on:
			_level.settings[key] = _control_value(item, control)
		else:
			_level.settings.erase(key)
		changed.emit())
	_rows[key] = [tick, control]
	return row


## The value a rule's control shows.
static func _control_value(item: Dictionary, control: Control) -> Variant:
	if control is OptionButton:
		return SettingsCatalog.choices_for(item)[maxi((control as OptionButton).selected, 0)][0]
	if control is HSlider:
		return SettingsCatalog.from_shown(item, (control as HSlider).value)
	return (control as CheckButton).button_pressed


func _set_value(key: String, value: Variant) -> void:
	if not is_set(key):
		return
	_change()
	_level.settings[key] = value
	changed.emit()


func _clear_all() -> void:
	if _level.settings.is_empty():
		return
	_change()
	_level.settings.clear()
	show_tab(_tab)
	changed.emit()


func _change() -> void:
	if not _recorded:
		_recorded = true
		about_to_change.emit()


static func _set_enabled(control: Control, on: bool) -> void:
	if control is BaseButton:
		(control as BaseButton).disabled = not on
	elif control is Range:
		(control as Range).editable = on
		if control.has_meta(&"field"):
			(control.get_meta(&"field") as LineEdit).editable = on
			(control.get_meta(&"field") as LineEdit).modulate.a = 1.0 if on else 0.4
	control.modulate.a = 1.0 if on else 0.4
