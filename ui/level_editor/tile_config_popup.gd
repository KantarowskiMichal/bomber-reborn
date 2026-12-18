class_name TileConfigPopup
extends PopupPanel
## The level editor's settings for the configurable tiles in one cell (see
## LevelData.is_configurable) - every one in it, a section each: a teleporter
## pad's id and color, a launcher's id, a power-up's type, a bridge's own
## timing (or the match's). Changes go into the level as they're made
## (`changed` says so).
##
## One solid panel: the settings on the left and, for a teleporter, its
## color picker built in on the right (not a second popup of its own). It's
## kept on the screen, next to the cell that was clicked - scrolling if
## it's taller than the screen.

## A tile's settings changed: the tile in `layer`, its settings now.
signal changed(layer: int, config: Dictionary)

const BACKGROUND := Color("1a1e2c")
const BORDER := Color("ff9f45")
## Gap between the clicked point and the panel, and the screen's edge.
const OFFSET := Vector2i(16, 16)
const SCREEN_MARGIN := 8

var _level: LevelData
var _cell := Vector2i.ZERO
## Settings on the left, the color picker (if any) on the right.
var _columns: HBoxContainer
var _box: VBoxContainer
var _scroll: ScrollContainer


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.border_color = BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 8
	add_theme_stylebox_override("panel", style)
	transparent_bg = true  # (only round the corners: the panel itself is solid)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 16)
	_scroll.add_child(_columns)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_box.custom_minimum_size = Vector2(200, 0)
	_columns.add_child(_box)


## True if the cell has anything to set up.
static func has_settings(level: LevelData, cell: Vector2i) -> bool:
	for layer in LevelData.Layer.size():
		if LevelData.is_configurable(level.get_tile(cell, layer)):
			return true
	return false


## Fills in the settings of the cell's configurable tiles (then show_at).
func edit(level: LevelData, cell: Vector2i) -> void:
	_level = level
	_cell = cell
	for column in _columns.get_children():
		if column != _box:
			_columns.remove_child(column)
			column.queue_free()
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var title := Label.new()
	title.theme_type_variation = &"SectionLabel"
	title.text = tr("TILE SETTINGS  (%d, %d)") % [cell.x, cell.y]
	_box.add_child(title)
	for layer: int in [LevelData.Layer.FLOOR, LevelData.Layer.SOLID, LevelData.Layer.EFFECT]:
		match level.get_tile(cell, layer):
			LevelData.Tile.TELEPORTER:
				_add_teleporter(layer, level.get_config(cell, layer))
			LevelData.Tile.POWERUP:
				_add_powerup(layer, level.get_config(cell, layer))
			LevelData.Tile.LAUNCHER:
				_add_launcher(layer, level.get_config(cell, layer))
			LevelData.Tile.PLAYER_LAUNCHER:
				_add_launcher(layer, level.get_config(cell, layer), true)
			LevelData.Tile.BRITTLE_BRIDGE, LevelData.Tile.TIMED_BRIDGE:
				_add_bridge(layer, level.get_tile(cell, layer), level.get_config(cell, layer))
			LevelData.Tile.BOMB_SPAWNER:
				_add_spawner(layer, level.get_config(cell, layer))
			LevelData.Tile.GAS_VENT:
				_add_vent(layer, level.get_config(cell, layer))
			LevelData.Tile.BUTTON:
				_add_button(layer, level.get_config(cell, layer))
		var tile := level.get_tile(cell, layer)
		if LevelData.is_wireable(tile):
			_add_wiring(layer, tile, level.get_config(cell, layer))
	reset_size()


## The cell being set up.
func cell() -> Vector2i:
	return _cell


## Pops up beside `point` (screen pixels), moved over if it would go off
## the screen.
func show_at(point: Vector2i) -> void:
	var screen := Rect2i(Vector2i.ZERO, Vector2i(get_parent().get_viewport().get_visible_rect().size))
	# As tall as it needs - at most the screen (then it scrolls).
	var frame := get_theme_stylebox("panel").get_minimum_size()
	var room := float(screen.size.y - SCREEN_MARGIN * 2) - frame.y
	var tall := _columns.get_combined_minimum_size().y
	_scroll.custom_minimum_size = Vector2(0, minf(tall, room))
	_scroll.scroll_vertical = 0
	reset_size()
	var panel_size := get_contents_minimum_size()
	if tall > room:
		panel_size.x += _scroll.get_v_scroll_bar().get_combined_minimum_size().x + 4
	var at := point + OFFSET
	if at.x + panel_size.x > screen.end.x - SCREEN_MARGIN:
		at.x = point.x - OFFSET.x - int(panel_size.x)  # no room on the right: on the left
	at.x = clampi(at.x, SCREEN_MARGIN, maxi(screen.end.x - int(panel_size.x) - SCREEN_MARGIN, SCREEN_MARGIN))
	at.y = clampi(at.y, SCREEN_MARGIN, maxi(screen.end.y - int(panel_size.y) - SCREEN_MARGIN, SCREEN_MARGIN))
	popup(Rect2i(at, Vector2i(panel_size)))


func _add_teleporter(layer: int, config: Dictionary) -> void:
	_box.add_child(_heading("Teleporter"))
	var id := SpinBox.new()
	id.name = "TeleporterId"
	id.min_value = 0
	id.max_value = LevelData.MAX_TELEPORTER_ID
	id.value = int(config["id"])
	id.prefix = "ID"
	id.tooltip_text = "Pads with the same ID lead to each other (more than two: to a random one)"
	id.value_changed.connect(func(value: float) -> void: _change(layer, { "id": int(value) }))
	_box.add_child(id)
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = "Pads with the same ID\nlead to each other."
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)

	# The color, picked right here on the right - or one of the usual ones in
	# a click, under the id.
	var picker := ColorPicker.new()
	picker.name = "TeleporterColor"
	picker.color = Color(config["color"])
	picker.edit_alpha = false
	picker.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
	picker.sampler_visible = false
	picker.color_modes_visible = false
	picker.sliders_visible = false
	picker.can_add_swatches = false
	picker.presets_visible = false
	picker.color_changed.connect(func(value: Color) -> void: _change(layer, { "color": value.to_html(false) }))
	_box.add_child(_heading("Quick colors"))
	var swatches := HBoxContainer.new()
	swatches.add_theme_constant_override("separation", 6)
	for preset in LevelData.TELEPORTER_COLORS:
		swatches.add_child(_swatch(preset, func() -> void:
			picker.color = preset
			picker.color_changed.emit(preset)))
	_box.add_child(swatches)
	var column := VBoxContainer.new()
	column.add_child(_heading("Pad color"))
	column.add_child(picker)
	_columns.add_child(column)


## A button that is just a patch of `color`.
func _swatch(color: Color, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(36, 28)
	button.tooltip_text = "#" + color.to_html(false)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color.lightened(0.15) if state == "hover" else color
		style.set_corner_radius_all(5)
		style.set_border_width_all(2 if state in ["hover", "focus"] else 0)
		style.border_color = Color.WHITE
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(on_pressed)
	return button


func _add_launcher(layer: int, config: Dictionary, players := false) -> void:
	_box.add_child(_heading("Player launch pad" if players else "Bomb launcher"))
	var id := SpinBox.new()
	id.name = "LauncherId"
	id.min_value = 0
	id.max_value = LevelData.MAX_TELEPORTER_ID
	id.value = int(config.get("id", 1))
	id.prefix = "ID"
	id.tooltip_text = tr("Players land in the landing zone with this ID (none painted: anywhere)") if players \
		else tr("Bombs land in the landing zone with this ID (none painted: anywhere)")
	id.value_changed.connect(func(value: float) -> void: _change(layer, { "id": int(value) }))
	_box.add_child(id)
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = tr("Players land in the landing zone\nwith this ID - none: anywhere.") if players \
		else tr("Bombs land in the landing zone\nwith this ID - none: anywhere.")
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)


func _add_powerup(layer: int, config: Dictionary) -> void:
	_box.add_child(_heading("Power-up / curse / blessing"))
	var types := OptionButton.new()
	types.name = "PowerupType"
	types.add_theme_constant_override("icon_max_width", 20)
	for type: int in Powerup.INFO:
		var info: Dictionary = Powerup.INFO[type]
		types.add_icon_item(info["icon"], info["name"], type)
		types.get_popup().set_item_icon_max_width(types.item_count - 1, 20)
	types.select(types.get_item_index(int(config["type"])))
	types.item_selected.connect(func(index: int) -> void: _change(layer, { "type": types.get_item_id(index) }))
	_box.add_child(types)


## A bridge's look (LevelData.BRIDGE_STYLES) - shown to players as these.
const BRIDGE_STYLE_NAMES := {
	"hover": "Hover pad", "slab": "Stone slab", "glass": "Glass pane",
	"shutter": "Shutter", "light": "Hard light",
}


## A bridge: its look, and the match's timing (the Tiles tab's), or - "Own
## timing" ticked - its own. Unticked, the boxes show the match's, greyed
## out; ticking it starts its own from those. A timed bridge's start in its
## cycle is always its own.
func _add_bridge(layer: int, tile: int, config: Dictionary) -> void:
	var brittle := tile == LevelData.Tile.BRITTLE_BRIDGE
	_box.add_child(_heading(tr("Brittle bridge") if brittle else tr("Timed bridge")))
	var style_row := HBoxContainer.new()
	var style_label := Label.new()
	style_label.text = tr("Look")
	style_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style_row.add_child(style_label)
	var styles := OptionButton.new()
	styles.name = "BridgeStyle"
	for style: String in LevelData.BRIDGE_STYLES[tile]:
		styles.add_item(tr(BRIDGE_STYLE_NAMES[style]))
		styles.set_item_metadata(styles.item_count - 1, style)
		if style == config.get("style", ""):
			styles.select(styles.item_count - 1)
	styles.item_selected.connect(func(index: int) -> void: _change(layer, { "style": styles.get_item_metadata(index) }))
	style_row.add_child(styles)
	_box.add_child(style_row)
	var custom := CheckBox.new()
	custom.name = "BridgeCustom"
	custom.text = tr("Own timing (not the match's)")
	custom.button_pressed = config.get("custom", false)
	_box.add_child(custom)
	# key -> [label, the match's setting, min, max, step]; "regrows" is a tick box.
	var fields := {
		"delay": ["Gives way after (s)", "brittle_bridge_delay", 0.0, 5.0, 0.05],
		"regrows": ["Grows back", "brittle_bridge_regrows"],
		"regrow_time": ["Grows back after (s)", "brittle_bridge_regrow_time", 0.5, 60.0, 0.5],
	} if brittle else {
		"up_time": ["Stays up for (s)", "timed_bridge_up_time", LevelData.MIN_BRIDGE_PHASE, 30.0, 0.25],
		"down_time": ["Stays gone for (s)", "timed_bridge_down_time", LevelData.MIN_BRIDGE_PHASE, 30.0, 0.25],
	}
	var controls := {}
	for key: String in fields:
		var field: Array = fields[key]
		if field.size() == 2:
			var tick := CheckBox.new()
			tick.name = "Bridge_" + key
			tick.text = tr(field[0])
			tick.toggled.connect(func(on: bool) -> void:
				if custom.button_pressed:
					_change(layer, { key: on }))
			_box.add_child(tick)
			controls[key] = tick
			continue
		var spin := _labeled_spin("Bridge_" + key, tr(field[0]), field[2], field[3], field[4])
		spin.value_changed.connect(func(value: float) -> void:
			if custom.button_pressed:
				_change(layer, { key: value }))
		controls[key] = spin
	# Shows the tile's own values, or the match's (greyed out).
	var show := func(own: bool) -> void:
		var values := _level.get_config(_cell, layer)
		for key: String in controls:
			var value: Variant = values[key] if own else GameSettings.get(fields[key][1])
			if controls[key] is CheckBox:
				(controls[key] as CheckBox).set_pressed_no_signal(bool(value))
				(controls[key] as CheckBox).disabled = not own
			else:
				(controls[key] as SpinBox).set_value_no_signal(float(value))
				(controls[key] as SpinBox).editable = own
	show.call(custom.button_pressed)
	custom.toggled.connect(func(on: bool) -> void:
		var changes := { "custom": on }
		if on:  # its own, starting from the match's
			for key: String in controls:
				changes[key] = GameSettings.get(fields[key][1])
		_change(layer, changes)
		show.call(on))
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = tr("Not ticked: it goes by the match\nsettings (the Tiles tab).")
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)
	if not brittle:
		var offset := _labeled_spin("Bridge_offset", tr("Starts into its cycle (s)"), 0.0, LevelData.MAX_BRIDGE_TIME, 0.25)
		offset.value = float(config.get("offset", 0.0))
		offset.tooltip_text = tr("How far into its cycle (up, then gone) it is when the round starts - to set bridges going one after another")
		offset.value_changed.connect(func(value: float) -> void: _change(layer, { "offset": value }))


## A bomb spawner: its sequence (as blocks and as text, see
## SpawnerSequenceEditor), and its bombs - the match's (the Tiles tab's), or
## - "Own bombs" ticked - its own fire range and fuse.
func _add_spawner(layer: int, config: Dictionary) -> void:
	_box.add_child(_heading(tr("Bomb spawner")))
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = tr("Goes through these steps over and over, once the round is on.")
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)
	var sequence := SpawnerSequenceEditor.new()
	sequence.name = "SpawnerSequence"
	_box.add_child(sequence)
	sequence.set_text(str(config.get("sequence", "")))
	sequence.changed.connect(func(text: String) -> void: _change(layer, { "sequence": text }))

	# Its bombs, in a row: the match's, or its own fire range and fuse.
	var bombs := HBoxContainer.new()
	bombs.add_theme_constant_override("separation", 8)
	_box.add_child(bombs)
	var custom := CheckBox.new()
	custom.name = "SpawnerCustom"
	custom.text = tr("Own bombs (not the match's)")
	custom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom.button_pressed = config.get("custom", false)
	bombs.add_child(custom)
	var fields := {
		"range": ["Fire range (tiles)", "bomb_spawner_range", 1.0, float(LevelData.MAX_SPAWNER_RANGE), 1.0, "", " " + tr("tiles")],
		"fuse": ["Fuse (s)", "bomb_spawner_fuse", LevelData.MIN_SPAWNER_FUSE, LevelData.MAX_SPAWNER_FUSE, 0.25, tr("fuse"), "s"],
	}
	var spins := {}
	for key: String in fields:
		var field: Array = fields[key]
		var spin := SpinBox.new()
		spin.name = "Spawner_" + key
		spin.min_value = field[2]
		spin.max_value = field[3]
		spin.step = field[4]
		spin.prefix = field[5]
		spin.suffix = field[6]
		spin.custom_minimum_size.x = 130
		spin.tooltip_text = tr(field[0])
		bombs.add_child(spin)
		spin.value_changed.connect(func(value: float) -> void:
			if custom.button_pressed:
				_change(layer, { key: value }))
		spins[key] = spin
	var show := func(own: bool) -> void:
		var values := _level.get_config(_cell, layer)
		for key: String in spins:
			(spins[key] as SpinBox).set_value_no_signal(float(values[key] if own else GameSettings.get(fields[key][1])))
			(spins[key] as SpinBox).editable = own
	show.call(custom.button_pressed)
	custom.toggled.connect(func(on: bool) -> void:
		var changes := { "custom": on }
		if on:
			for key: String in spins:
				changes[key] = GameSettings.get(fields[key][1])
		_change(layer, changes)
		show.call(on))


func _add_vent(layer: int, config: Dictionary) -> void:
	_box.add_child(_heading("Gas vent"))
	var interval := _labeled_spin("VentInterval", "Puffs every (s)", LevelData.MIN_VENT_INTERVAL,
		LevelData.MAX_VENT_INTERVAL, 0.1)
	interval.value = float(config["interval"])
	interval.value_changed.connect(func(value: float) -> void: _change(layer, { "interval": value }))
	var amount := _labeled_spin("VentAmount", "Tiles per puff", 1, LevelData.MAX_VENT_AMOUNT, 1)
	amount.value = int(config["amount"])
	amount.tooltip_text = "Each puff fills this many more tiles, nearest first (1: one at a time)"
	amount.value_changed.connect(func(value: float) -> void: _change(layer, { "amount": int(value) }))
	var zone := _labeled_spin("VentZone", "Fills zone (0 = round it)", 0, LevelData.MAX_TELEPORTER_ID, 1)
	zone.value = int(config["zone"])
	zone.tooltip_text = "Paint a zone with the zone brush (as for launchers) to fill that instead"
	var radius := _labeled_spin("VentRadius", "Round it, within (tiles)", LevelData.MIN_VENT_RADIUS,
		LevelData.MAX_VENT_RADIUS, 0.5)
	radius.value = float(config["radius"])
	radius.editable = int(config["zone"]) == 0
	radius.value_changed.connect(func(value: float) -> void: _change(layer, { "radius": value }))
	zone.value_changed.connect(func(value: float) -> void:
		radius.editable = int(value) == 0
		_change(layer, { "zone": int(value) }))
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = tr("Gas doesn't go through walls.\nIts own tile is always filled.")
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)


## What a button's modes are called (LevelData.BUTTON_MODES).
const BUTTON_MODE_NAMES := {
	"hold": "On while held down",
	"toggle": "Each press: on / off",
	"once": "First press: on for good",
	"timer": "On for a while after a press",
}


func _add_button(layer: int, config: Dictionary) -> void:
	_box.add_child(_heading("Button"))
	_add_style_row(layer, LevelData.Tile.BUTTON, config, "ButtonStyle")
	var channel := _labeled_spin("ButtonChannel", "Channel", 1, LevelData.MAX_CHANNEL, 1)
	channel.value = int(config["channel"])
	channel.tooltip_text = "Switches whatever's wired to this channel (any button on it does)"
	channel.value_changed.connect(func(value: float) -> void: _change(layer, { "channel": int(value) }))
	var modes := OptionButton.new()
	modes.name = "ButtonMode"
	for mode: String in LevelData.BUTTON_MODES:
		modes.add_item(BUTTON_MODE_NAMES[mode])
	modes.select(LevelData.BUTTON_MODES.find(String(config["mode"])))
	_box.add_child(modes)
	var time := _labeled_spin("ButtonTime", "On for (s)", 0.1, LevelData.MAX_BUTTON_TIME, 0.1)
	time.value = float(config["time"])
	time.get_parent().visible = config["mode"] == "timer"
	time.value_changed.connect(func(value: float) -> void: _change(layer, { "time": value }))
	modes.item_selected.connect(func(index: int) -> void:
		time.get_parent().visible = LevelData.BUTTON_MODES[index] == "timer"
		_change(layer, { "mode": LevelData.BUTTON_MODES[index] })
		reset_size())
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = tr("Pressed by players and bombs\n(a sliding one, while it's over it).")
	hint.add_theme_font_size_override("font_size", 13)
	_box.add_child(hint)


## What wired tiles do (LevelData.WIRE_MODES).
const WIRE_MODE_NAMES := {
	"up": "Up while on",
	"down": "Down while on",
	"cycle": "Its timer runs while on",
	"run": "Runs while on",
	"round": "Once through its sequence per switch-on",
}


## Wiring to a button's channel (LevelData.is_wireable) - also done by
## dragging with the wire brush.
func _add_wiring(layer: int, tile: int, config: Dictionary) -> void:
	var gate := tile == LevelData.Tile.GATE
	_box.add_child(_heading("Gate" if gate else "Wiring"))
	if gate:
		_add_style_row(layer, tile, config, "GateStyle")
	var channel := _labeled_spin("WireChannel", "Channel" if gate else "Channel (0 = not wired)",
		0, LevelData.MAX_CHANNEL, 1)
	channel.value = int(config["channel"])
	channel.tooltip_text = "Switched by the buttons on this channel"
	var invert := CheckBox.new()
	invert.name = "WireInvert"
	invert.text = "Shut while on (open while off)" if gate else "The other way round (while off)"
	invert.button_pressed = bool(config["invert"])
	invert.toggled.connect(func(on: bool) -> void: _change(layer, { "invert": on }))
	var mode_list: Array = LevelData.WIRE_MODES.get(tile, [])
	var modes: OptionButton = null
	if not mode_list.is_empty():
		modes = OptionButton.new()
		modes.name = "WireMode"
		for mode: String in mode_list:
			modes.add_item(WIRE_MODE_NAMES[mode])
		modes.select(mode_list.find(String(config["wire_mode"])))
		modes.item_selected.connect(func(index: int) -> void: _change(layer, { "wire_mode": mode_list[index] }))
		_box.add_child(modes)
	_box.add_child(invert)
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = tr("Open while its channel is on.") if gate \
		else tr("Wired: works only while its\nchannel is on.") if mode_list.is_empty() else ""
	hint.add_theme_font_size_override("font_size", 13)
	hint.visible = hint.text != ""
	_box.add_child(hint)
	var wired := func(value: int) -> void:
		if modes:
			modes.disabled = value == 0 and not gate
		invert.disabled = value == 0 and not gate
	wired.call(int(config["channel"]))
	channel.value_changed.connect(func(value: float) -> void:
		wired.call(int(value))
		_change(layer, { "channel": int(value) }))


## What the gates' and buttons' looks are called (LevelData.GATE_STYLES,
## BUTTON_STYLES).
const STYLE_NAMES := {
	"portcullis": "Portcullis", "doors": "Sliding doors", "shutter": "Roller shutter", "field": "Force field",
	"arcade": "Arcade button", "mushroom": "Mushroom button", "rune": "Rune stone",
}


## A "Look" row: which of the tile's looks (LevelData.styles_of) it has.
func _add_style_row(layer: int, tile: int, config: Dictionary, node_name: String) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = tr("Look")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var styles := OptionButton.new()
	styles.name = node_name
	for style: String in LevelData.styles_of(tile):
		styles.add_item(tr(STYLE_NAMES[style]))
		styles.set_item_metadata(styles.item_count - 1, style)
		if style == config.get("style", ""):
			styles.select(styles.item_count - 1)
	styles.item_selected.connect(func(index: int) -> void: _change(layer, { "style": styles.get_item_metadata(index) }))
	row.add_child(styles)
	_box.add_child(row)


## A label and a number box beside it, in the settings; returns the box.
func _labeled_spin(node_name: String, text: String, from: float, to: float, step: float) -> SpinBox:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var spin := SpinBox.new()
	spin.name = node_name
	spin.min_value = from
	spin.max_value = to
	spin.step = step
	row.add_child(spin)
	_box.add_child(row)
	return spin


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _change(layer: int, changes: Dictionary) -> void:
	_level.set_config(_cell, layer, changes)
	changed.emit(layer, _level.get_config(_cell, layer))
