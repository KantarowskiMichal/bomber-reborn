extends Control
## In-game level editor. The level being edited is a LevelData; LevelCanvas
## draws it and reports clicks. Levels are saved as JSON in user://levels.
## Levels can be up to MAX_SIZE tiles each way; the canvas zooms out to show
## the whole level (and the game zooms its camera out the same way).
##
## A cell holds a floor, something solid on it and a mist over it (see
## LevelData.Layer): painting a tile only replaces what it overlaps (its own
## layer - and for a hole the whole cell, for a belt what stands on it too),
## and erasing clears only the selected tile's layer (with Empty selected,
## the whole cell).

const DEFAULT_TILE := LevelData.Tile.HARD_BLOCK
const PAINT_HELP := "Left-click: paint   ·   Right-click: erase that layer (Empty: the whole cell)"
## Biggest level width and height, in tiles.
const MAX_SIZE := 99

var _level := LevelData.new()
var _selected_tile: int = DEFAULT_TILE
## Palette tile -> its button.
var _palette_buttons: Dictionary = {}

@onready var _canvas: LevelCanvas = %Canvas
@onready var _palette: GridContainer = %Palette
@onready var _width_spin: SpinBox = %WidthSpin
@onready var _height_spin: SpinBox = %HeightSpin
@onready var _name_edit: LineEdit = %NameEdit
@onready var _status: Label = %Status
@onready var _canvas_scroll: ScrollContainer = %Scroll


func _ready() -> void:
	_build_palette()
	_width_spin.max_value = MAX_SIZE
	_height_spin.max_value = MAX_SIZE
	_canvas.cell_painted.connect(_on_cell_painted)
	# Zoom the canvas to fit whenever the space for it changes.
	_canvas_scroll.resized.connect(_fit_canvas)
	%ApplySizeButton.pressed.connect(_on_apply_size)
	%ClearButton.pressed.connect(_on_clear)
	%SaveButton.pressed.connect(_on_save)
	%LoadButton.pressed.connect(_show_load_dialog)
	%PlayButton.pressed.connect(_on_play)
	%BackButton.pressed.connect(SceneRouter.goto_level_browser)

	var request := SceneRouter.take_editor_request()
	if request["path"] != "":
		_open_level(request["path"], request["as_copy"])
	else:
		_set_level(LevelData.new())
		_set_status(PAINT_HELP)


# =============================================================================
# LEVEL
# =============================================================================

func _set_level(level: LevelData) -> void:
	_level = level
	_canvas.level = level
	_fit_canvas()
	_width_spin.value = level.width
	_height_spin.value = level.height


## Loads path into the editor. A copy (or a preset) starts unnamed, so saving
## creates a new file instead of overwriting the original.
func _open_level(path: String, as_copy: bool) -> void:
	var level := LevelData.load_file(path)
	if level == null:
		_set_level(LevelData.new())
		_set_status("Could not open %s" % path)
		return
	_set_level(level)
	var source_name := LevelLibrary.display_name(path)
	if as_copy or not LevelLibrary.is_user_level(path):
		_name_edit.text = ""
		_name_edit.placeholder_text = "Copy of %s" % source_name
		_set_status("Copied \"%s\" - enter a new name, then save." % source_name)
	else:
		_name_edit.text = source_name
		_set_status("Editing \"%s\"" % source_name)


## Fits the canvas into the space it has (see LevelCanvas.fit_size).
func _fit_canvas() -> void:
	_canvas.fit_size = _canvas_scroll.size


func _on_cell_painted(cell: Vector2i, erase: bool, is_drag: bool) -> void:
	# Spawns are unique, so dragging with a spawn tile selected would just move it around.
	if is_drag and not erase and LevelData.is_spawn(_selected_tile):
		return
	if not erase:
		_level.paint(cell, _selected_tile)
	elif _selected_tile == LevelData.Tile.EMPTY:
		_level.set_tile(cell, LevelData.Tile.EMPTY)
	else:
		_level.clear_layer(cell, LevelData.layer_of(_selected_tile))
	_canvas.queue_redraw()
	Audio.play(&"editor_paint")


func _on_apply_size() -> void:
	_set_level(_level.resized(int(_width_spin.value), int(_height_spin.value)))
	_set_status("Resized to %d × %d" % [_level.width, _level.height])


func _on_clear() -> void:
	_set_level(LevelData.new(_level.width, _level.height))
	_set_status("Grid cleared")


# =============================================================================
# SAVE / LOAD / PLAY
# =============================================================================

## Returns the saved path, or "" on failure.
func _save() -> String:
	var level_name := _name_edit.text.strip_edges()
	if level_name == "":
		_set_status("Enter a level name first.")
		_name_edit.grab_focus()
		return ""
	LevelLibrary.ensure_user_dir()
	var path := LevelLibrary.user_level_path(level_name)
	var err := _level.save_file(path)
	if err != OK:
		_set_status("Could not save %s (error %d)" % [path, err])
		return ""
	_set_status("Saved \"%s\"" % LevelLibrary.display_name(path))
	return path


func _on_save() -> void:
	_save()


func _on_play() -> void:
	var path := _save()
	if path == "":
		return
	SceneRouter.playtest_level(path)


func _show_load_dialog() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Load Level"
	dialog.ok_button_text = "Cancel"

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var groups := { "PRESETS (OPENED AS COPY)": LevelLibrary.PRESETS, "MY LEVELS": LevelLibrary.list_user_levels() }
	for title: String in groups:
		if groups[title].is_empty():
			continue
		var header := Label.new()
		header.theme_type_variation = &"SectionLabel"
		header.text = title
		box.add_child(header)
		for entry: Dictionary in groups[title]:
			var button := Button.new()
			button.text = entry["name"]
			button.pressed.connect(func() -> void:
				dialog.hide()
				_open_level(entry["path"], false)
			)
			box.add_child(button)

	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered()


# =============================================================================
# PALETTE
# =============================================================================

func _build_palette() -> void:
	for tile: int in LevelCanvas.TILE_INFO:
		var info: Dictionary = LevelCanvas.TILE_INFO[tile]
		var button := Button.new()
		button.text = info["label"]
		button.add_theme_font_size_override("font_size", 13)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_color_override("font_color", LevelCanvas.contrast_color(info["color"]))
		button.add_theme_color_override("font_hover_color", LevelCanvas.contrast_color(info["color"]))
		button.add_theme_stylebox_override("hover", _tile_style(info["color"], true))
		button.add_theme_stylebox_override("pressed", _tile_style(info["color"], true))
		button.tooltip_text = _layer_hint(tile)
		button.pressed.connect(_select_tile.bind(tile))
		_palette.add_child(button)
		_palette_buttons[tile] = button
	_select_tile(_selected_tile)


## Which layer a palette tile goes in, for its tooltip.
static func _layer_hint(tile: int) -> String:
	if tile == LevelData.Tile.EMPTY:
		return "Clears the whole cell"
	if tile == LevelData.Tile.HOLE:
		return "Takes the whole cell - nothing can stand on it or hang over it"
	if LevelData.is_conveyor(tile):
		return "Floor nothing can stand on - a mist can hang over it"
	match LevelData.layer_of(tile):
		LevelData.Layer.SOLID:
			return "Stands on the floor - can go on ice, goo, pads, ..."
		LevelData.Layer.EFFECT:
			return "Hangs over the cell - can go over any floor and anything on it"
	return "Floor - something solid and a mist can go on top"


func _select_tile(tile: int) -> void:
	_selected_tile = tile
	for t: int in _palette_buttons:
		var color: Color = LevelCanvas.TILE_INFO[t]["color"]
		_palette_buttons[t].add_theme_stylebox_override("normal", _tile_style(color, t == tile))


func _tile_style(color: Color, selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color.lightened(0.25) if selected else color
	style.set_corner_radius_all(6)
	style.set_border_width_all(3 if selected else 1)
	style.border_color = Color(1, 0.69, 0.35) if selected else color.darkened(0.3)
	style.set_content_margin_all(4)
	return style


func _set_status(message: String) -> void:
	_status.text = message
