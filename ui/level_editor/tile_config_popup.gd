class_name TileConfigPopup
extends PopupPanel
## The level editor's settings for the configurable tiles in one cell (see
## LevelData.is_configurable) - every one in it, a section each: a teleporter
## pad's id and color, a launcher's id, a power-up's type. Changes go into the level as
## they're made (`changed` says so).
##
## One solid panel: the settings on the left and, for a teleporter, its
## color picker built in on the right (not a second popup of its own). It's
## kept on the screen, next to the cell that was clicked.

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
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 16)
	add_child(_columns)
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
	reset_size()


## The cell being set up.
func cell() -> Vector2i:
	return _cell


## Pops up beside `point` (screen pixels), moved over if it would go off
## the screen.
func show_at(point: Vector2i) -> void:
	reset_size()
	var screen := Rect2i(Vector2i.ZERO, Vector2i(get_parent().get_viewport().get_visible_rect().size))
	var panel_size := get_contents_minimum_size()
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


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _change(layer: int, changes: Dictionary) -> void:
	_level.set_config(_cell, layer, changes)
	changed.emit(layer, _level.get_config(_cell, layer))
