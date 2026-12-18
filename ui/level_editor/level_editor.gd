extends Control
## In-game level editor. The level being edited is a LevelData; LevelCanvas
## draws it (with the game's own tile pictures, TileLooks) and reports the
## mouse. Levels are saved as JSON in user://levels, and can be exported to
## and imported from anywhere.
## Levels can be up to MAX_SIZE tiles each way; the canvas zooms out to show
## the whole level (and the game zooms its camera out the same way).
##
## A cell holds a floor, something solid on it and a mist over it (see
## LevelData.Layer): painting a tile only replaces what it overlaps (its own
## layer - and for a hole the whole cell, for a belt what stands on it too).
##
## The level's own match rules (LevelData.settings) are set under Level
## Rules (LevelRulesScreen, which covers the editor while it's open).
##
## Painted floor (LevelData.paints, FloorPaint): the Paint page's brush
## colors plain floor - a floor color, a pattern in its own color and an
## icon in its own, all at once. Only a look: it plays like any floor.
##
## Mouse:   left paints (Shift+drag selects), middle deletes the top tile
##          (Shift: the whole cell), right sets up a tile (teleporter,
##          power-up). Pasting: left pastes, right cancels.
## Keys:    see SHORTCUTS.

const DEFAULT_TILE := LevelData.Tile.HARD_BLOCK
## Biggest level width and height, in tiles.
const MAX_SIZE := 99
## How many steps Undo goes back.
const HISTORY_LIMIT := 100

const PAINT_HELP := "Left: paint · Shift+drag: select · Middle: delete · Right: tile settings · R: rotate"
const PASTE_HELP := "Pasting - left-click: paste here · R / Shift+R: rotate · right-click or Esc: done"
## The shortcuts panel (? or F4): [section, [[keys, what, note], ...]].
## keys: the alternatives, each a list of key caps; note: a muted second line.
const SHORTCUTS := [
	["Mouse", [
		[[["Left click"]], "Paint the selected tile - drag to paint more", ""],
		[[["Middle click"]], "Delete the top tile in a cell, then its paint, then landing zones - drag to delete more",
			"With a landing zone brush: takes the cell out of that zone"],
		[[["Shift", "Middle click"]], "Clear whole cells", ""],
		[[["Right click"]], "Tile settings: a teleporter's ID and color, a launcher's ID, a power-up's type",
			"Painting: picks up the tile's paint"],
	]],
	["Selecting & clipboard", [
		[[["Shift", "Drag"]], "Select an area", ""],
		[[["Ctrl", "A"]], "Select everything", ""],
		[[["Ctrl", "C"], ["Ctrl", "X"]], "Copy / cut the selection - or the cell under the mouse", "Then left-click to paste"],
		[[["Ctrl", "V"]], "Paste again", ""],
		[[["Delete"]], "Clear the selection", ""],
		[[["Esc"]], "Stop pasting / clear the selection", ""],
	]],
	["Editing", [
		[[["R"], ["Shift", "R"]], "Rotate clockwise / anticlockwise",
			"What you're pasting, the selection, belts and arrows under the mouse, or the selected tile"],
		[[["Ctrl", "Z"], ["Ctrl", "Y"]], "Undo / redo", ""],
	]],
	["Sidebar & files", [
		[[["F1"], ["F2"], ["F3"]], "Sidebar: Tiles / Paint / Level", ""],
		[[["Ctrl", "F"]], "Search the tiles - or, painting, the icons", ""],
		[[["Ctrl", "S"]], "Save", ""],
		[[["F4"], ["?"]], "Show or hide these shortcuts", ""],
	]],
]
## Key caps that are words, not key labels - these are translated.
const MOUSE_CAPS := ["Left click", "Middle click", "Right click", "Drag"]


## Power-up types by kind, for the Tiles page's sections.
const POWERUPS: Array[int] = [Powerup.Type.EXTRA_BOMB, Powerup.Type.FIRE_RANGE, Powerup.Type.SPEED,
	Powerup.Type.KICK, Powerup.Type.THROW, Powerup.Type.RADAR, Powerup.Type.PIERCE, Powerup.Type.SUPERBOMB,
	Powerup.Type.MAX_FIRE, Powerup.Type.LIFE, Powerup.Type.CLONE]
const CURSES: Array[int] = [Powerup.Type.CURSE_SPEED, Powerup.Type.CURSE_INVERT, Powerup.Type.CURSE_BOMBS,
	Powerup.Type.CURSE_BLIND, Powerup.Type.CURSE_EMP, Powerup.Type.CURSE_SLUGGISH, Powerup.Type.CURSE_SLIPPERY,
	Powerup.Type.CURSE_AUTORUN, Powerup.Type.CURSE_SLOW_RELOAD, Powerup.Type.CURSE_LEAKY, Powerup.Type.CURSE_PARANOIA]
const BLESSINGS: Array[int] = [Powerup.Type.BLESS_CHOMP, Powerup.Type.BLESS_GHOST, Powerup.Type.BLESS_MAX_FIRE,
	Powerup.Type.BLESS_FRENZY, Powerup.Type.BLESS_PIERCE, Powerup.Type.BLESS_LUCKY, Powerup.Type.BLESS_JUGGERNAUT,
	Powerup.Type.BLESS_TIME_STOP, Powerup.Type.BLESS_BLINK, Powerup.Type.BLESS_MAGNET, Powerup.Type.BLESS_SAPPER,
	Powerup.Type.BLESS_SUPERBOMB, Powerup.Type.BLESS_FORCE_FIELD]
const ITEMS: Array[int] = [Powerup.Type.ITEM_MEGA_BOMB, Powerup.Type.ITEM_LASER, Powerup.Type.ITEM_ORBITAL,
	Powerup.Type.ITEM_PANIC, Powerup.Type.ITEM_TELEPORT, Powerup.Type.ITEM_REMOTE_BOMB, Powerup.Type.ITEM_MINE,
	Powerup.Type.ITEM_SWAP, Powerup.Type.ITEM_SHOCKWAVE, Powerup.Type.ITEM_CURSE_GRENADE, Powerup.Type.ITEM_DECOY,
	Powerup.Type.ITEM_PORTAL, Powerup.Type.ITEM_SMOKE, Powerup.Type.ITEM_VOID_BOMB, Powerup.Type.ITEM_SUPPLY_DROP,
	Powerup.Type.ITEM_GAS_VENT]
## The Tiles page, top to bottom: a section of tile buttons each
## ([tile] or [tile, config]).
static var PALETTE: Array = [
	{ "title": "Blocks", "tiles": [[LevelData.Tile.HARD_BLOCK], [LevelData.Tile.SOFT_BLOCK], [LevelData.Tile.WARP]] },
	{ "title": "Floor", "tiles": [[LevelData.Tile.ICE], [LevelData.Tile.STICKY], [LevelData.Tile.HOLE],
		[LevelData.Tile.BRITTLE_BRIDGE], [LevelData.Tile.TIMED_BRIDGE]] },
	{ "title": "Movers · R turns them", "tiles": [[LevelData.Tile.CONVEYOR_RIGHT], [LevelData.Tile.ARROW_RIGHT]] },
	{ "title": "Devices · right-click one to set it up", "tiles": [[LevelData.Tile.TELEPORTER], [LevelData.Tile.LAUNCHER],
		[LevelData.Tile.PLAYER_LAUNCHER], [LAUNCH_ZONE, { "id": 1 }], [LevelData.Tile.BOMB_SPAWNER],
		[LevelData.Tile.GAS_VENT]] },
	{ "title": "Wiring · drag from a button to what it switches", "tiles": [[LevelData.Tile.BUTTON],
		[LevelData.Tile.GATE], [WIRE_BRUSH]] },
	{ "title": "Mists · over the cell", "tiles": [[LevelData.Tile.SPEED_MIST], [LevelData.Tile.POISON_MIST],
		[LevelData.Tile.DAZE_MIST], [LevelData.Tile.GAS_MIST], [LevelData.Tile.STORM_MIST]] },
	{ "title": "Spawns", "tiles": range(LevelData.Tile.SPAWN_1, LevelData.Tile.SPAWN_8 + 1).map(
		func(tile: int) -> Array: return [tile]) },
	{ "title": "Power-ups", "tiles": POWERUPS.map(func(type: int) -> Array:
		return [LevelData.Tile.POWERUP, { "type": type }]) },
	{ "title": "Curses", "tiles": CURSES.map(func(type: int) -> Array:
		return [LevelData.Tile.POWERUP, { "type": type }]) },
	{ "title": "Blessings", "tiles": BLESSINGS.map(func(type: int) -> Array:
		return [LevelData.Tile.POWERUP, { "type": type }]) },
	{ "title": "Items", "tiles": ITEMS.map(func(type: int) -> Array:
		return [LevelData.Tile.POWERUP, { "type": type }]) },
]
## The sidebar's pages (the Palette's children in this order).
const PAGES: Array[String] = ["Tiles", "Paint", "Level"]

## Brushes that aren't tiles: painting the floor, and taking paint off.
const PAINT_BRUSH := -100
const PAINT_ERASER := -101
## Brush marking where launcher `id`'s bombs land (LevelData.launch_zones).
const LAUNCH_ZONE := -102
## Brush wiring things to buttons: drag from a button to what it switches
## (or back); middle-click unwires.
const WIRE_BRUSH := -103

var _level := LevelData.new()
## The brush: the tile painted, and its settings.
var _brush_tile: int = DEFAULT_TILE
var _brush_config: Dictionary = {}
## Palette buttons: [button, tile, config] (a belt or arrow button's tile
## turns with the brush).
var _palette_buttons: Array[Array] = []
var _brush_group := ButtonGroup.new()

## The selected area (no area: none) and, while Shift-dragging, where it began.
var _selection := Rect2i()
var _select_from := Vector2i(-1, -1)
var _selecting := false
## What a mouse button is doing while held: "paint", "erase", "clear" or "".
var _stroke := ""
## Copied cells: a block of `size` cells, row by row (LevelData.get_cell).
var _clipboard := { "size": Vector2i.ZERO, "cells": [] }
var _pasting := false
## Undo / redo: the level before each change, and after undone ones.
var _history: Array[Dictionary] = []
var _future: Array[Dictionary] = []

## What the paint brush paints (see FloorPaint) - and the Paint tab's controls.
var _paint_brush := { "color": "f2c12e", "pattern": "stripes", "pattern_color": "141414" }
var _paint_controls := {}
## The Custom... color picker, and which brush color it's setting.
var _color_popup: PopupPanel
var _color_popup_key := ""
## The tile brush to go back to when leaving the Paint page.
var _last_tile_brush: Array = [DEFAULT_TILE, {}]
## Sidebar page buttons; the tile search; tile sections: [title, grid, swatches].
var _page_buttons: Array[Button] = []
var _tile_search := LineEdit.new()
var _tile_sections: Array[Array] = []
var _eraser := Button.new()
## The brush strip: its picture and its words.
var _brush_swatch := PaletteSwatch.new(56)
var _brush_label := Label.new()
## The launcher / landing zone brush's id.
var _brush_id_spin := SpinBox.new()

var _looks := TileLooks.new()
var _config_popup := TileConfigPopup.new()
var _rules_screen := LevelRulesScreen.new()
## The shortcuts panel, right of the canvas (hidden until ? or F4).
var _shortcuts_panel: PanelContainer

@onready var _canvas: LevelCanvas = %Canvas
@onready var _palette: TabContainer = %Palette
@onready var _pages: HBoxContainer = %Pages
@onready var _brush: HBoxContainer = %Brush
@onready var _width_spin: SpinBox = %WidthSpin
@onready var _height_spin: SpinBox = %HeightSpin
@onready var _name_edit: LineEdit = %NameEdit
@onready var _status: Label = %Status
@onready var _canvas_scroll: ScrollContainer = %Scroll
@onready var _rules_button: Button = %RulesButton
@onready var _extra_large_check: CheckBox = %ExtraLargeCheck


func _ready() -> void:
	add_child(_looks)
	add_child(_config_popup)
	_config_popup.changed.connect(_on_tile_config_changed)
	_config_popup.popup_hide.connect(_update_zone_view)
	add_child(_rules_screen)  # last: drawn over the whole editor
	_rules_screen.about_to_change.connect(_record)
	_rules_screen.changed.connect(_update_rules_button)
	_rules_screen.closed.connect(_rules_button.grab_focus)
	_rules_button.pressed.connect(_show_rules)
	_extra_large_check.toggled.connect(_on_extra_large_toggled)
	_canvas.looks = _looks
	_build_palette()
	_width_spin.max_value = MAX_SIZE
	_height_spin.max_value = MAX_SIZE
	_canvas.cell_pressed.connect(_on_cell_pressed)
	_canvas.cell_dragged.connect(_on_cell_dragged)
	_canvas.released.connect(_on_released)
	_canvas.hovered.connect(_on_hovered)
	# Zoom the canvas to fit whenever the space for it changes.
	_canvas_scroll.resized.connect(_fit_canvas)
	%ApplySizeButton.pressed.connect(_on_apply_size)
	%ClearButton.pressed.connect(_on_clear)
	%SaveButton.pressed.connect(_on_save)
	%LoadButton.pressed.connect(_show_load_dialog)
	%ImportButton.pressed.connect(_show_file_dialog.bind(false))
	%ExportButton.pressed.connect(_show_file_dialog.bind(true))
	_build_shortcuts_panel()
	%HelpButton.toggle_mode = true
	%HelpButton.toggled.connect(set_shortcuts_visible)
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
	_set_selection(Rect2i())
	_fit_canvas()
	_width_spin.value = level.width
	_height_spin.value = level.height
	_extra_large_check.set_pressed_no_signal(level.extra_large)
	_update_rules_button()


## Loads path into the editor. A copy (or a preset) starts unnamed, so saving
## creates a new file instead of overwriting the original.
func _open_level(path: String, as_copy: bool) -> void:
	var level := LevelData.load_file(path)
	if level == null:
		_set_level(LevelData.new())
		_set_status(tr("Could not open %s") % path)
		return
	_set_level(level)
	var source_name := LevelLibrary.display_name(path)
	if as_copy or not LevelLibrary.is_user_level(path):
		_name_edit.text = ""
		_name_edit.placeholder_text = tr("Copy of %s") % source_name
		_set_status(tr("Copied \"%s\" - enter a new name, then save.") % source_name)
	else:
		_name_edit.text = source_name
		_set_status(tr("Editing \"%s\"") % source_name)


## Fits the canvas into the space it has (see LevelCanvas.fit_size).
func _fit_canvas() -> void:
	_canvas.fit_size = _canvas_scroll.size


func _on_apply_size() -> void:
	_record()
	_set_level(_level.resized(int(_width_spin.value), int(_height_spin.value)))
	_set_status(tr("Resized to %d × %d") % [_level.width, _level.height])


func _on_clear() -> void:
	_record()
	var cleared := LevelData.new(_level.width, _level.height)
	cleared.settings = _level.settings  # the grid goes, the level's rules stay
	cleared.extra_large = _level.extra_large
	_set_level(cleared)
	_set_status("Grid cleared")


func _on_extra_large_toggled(on: bool) -> void:
	_record()
	_level.extra_large = on
	_set_status("Extra large: the camera follows each player - played only when everyone has a machine of their own"
		if on else "Not extra large: the whole level shows, zoomed out if need be")


## The Level Rules screen for the level.
func _show_rules() -> void:
	_rules_screen.open(_level)


## The button says how many rules the level sets.
func _update_rules_button() -> void:
	var count := _level.settings.size()
	_rules_button.text = tr("Level Rules (%d)...") % count if count > 0 else "Level Rules..."


## Something changed in the level: show it.
func _changed() -> void:
	_canvas.queue_redraw()


# =============================================================================
# UNDO
# =============================================================================

## Remembers the level as it is, before a change (call once per change: a
## whole stroke of painting is one).
func _record() -> void:
	_history.append(_level.to_dict())
	if _history.size() > HISTORY_LIMIT:
		_history.pop_front()
	_future.clear()


func undo() -> void:
	if _history.is_empty():
		_set_status("Nothing to undo")
		return
	_future.append(_level.to_dict())
	_restore(_history.pop_back())
	_set_status("Undone")


func redo() -> void:
	if _future.is_empty():
		_set_status("Nothing to redo")
		return
	_history.append(_level.to_dict())
	_restore(_future.pop_back())
	_set_status("Redone")


func _restore(data: Dictionary) -> void:
	var selection := _selection
	_set_level(LevelData.from_dict(data))
	_set_selection(selection.intersection(Rect2i(0, 0, _level.width, _level.height)))


# =============================================================================
# MOUSE
# =============================================================================

func _on_cell_pressed(cell: Vector2i, button: MouseButton, shift: bool) -> void:
	if _pasting:
		if button == MOUSE_BUTTON_LEFT:
			_paste_at(_paste_origin(cell))
		elif button == MOUSE_BUTTON_RIGHT:
			_stop_pasting()
		return
	match button:
		MOUSE_BUTTON_LEFT:
			if shift:
				_selecting = true
				_select_from = cell
				_set_selection(_rect_between(cell, cell))
				return
			_set_selection(Rect2i())
			if _brush_tile == WIRE_BRUSH:
				_start_wire(cell)
				return
			_record()
			_stroke = "paint"
			_paint(cell)
		MOUSE_BUTTON_MIDDLE:
			if _brush_tile == WIRE_BRUSH and not shift:
				_unwire(cell)
				return
			_record()
			_stroke = "clear" if shift else "erase"
			_erase(cell, shift)
		MOUSE_BUTTON_RIGHT:
			configure(cell)


func _on_cell_dragged(cell: Vector2i, button: MouseButton) -> void:
	if _selecting and button == MOUSE_BUTTON_LEFT:
		_set_selection(_rect_between(_select_from, cell))
	elif _stroke == "paint" and button == MOUSE_BUTTON_LEFT:
		# Spawns are unique: dragging one would only move it along.
		if not LevelData.is_spawn(_brush_tile):
			_paint(cell)
	elif _stroke != "" and button == MOUSE_BUTTON_MIDDLE:
		_erase(cell, _stroke == "clear")


func _on_released(button: MouseButton) -> void:
	_selecting = false
	if _stroke == "wire" and button == MOUSE_BUTTON_LEFT:
		_finish_wire(_canvas.wire_from, _canvas.hover_cell)
		_canvas.wire_from = LevelCanvas.NO_CELL
	_stroke = ""


func _on_hovered(cell: Vector2i) -> void:
	if _pasting and cell != LevelCanvas.NO_CELL:
		_canvas.preview_origin = _paste_origin(cell)
	_update_wire_view()


# =============================================================================
# WIRING
# =============================================================================

## The wire brush went down on `cell`: wiring from it, if it's a button or
## something that can be wired.
func _start_wire(cell: Vector2i) -> void:
	if not _level.is_in_bounds(cell) or _wire_end(cell).is_empty():
		_set_status("Drag from a button to what it switches - a gate, timed bridge, spawner, vent, belt, pad or launcher")
		return
	_stroke = "wire"
	_canvas.wire_from = cell


## A button or a wireable tile in `cell`: { "layer", "button" } - or {}.
func _wire_end(cell: Vector2i) -> Dictionary:
	for layer: int in [LevelData.Layer.SOLID, LevelData.Layer.FLOOR]:
		var tile := _level.get_tile(cell, layer)
		if tile == LevelData.Tile.BUTTON or LevelData.is_wireable(tile):
			return { "layer": layer, "button": tile == LevelData.Tile.BUTTON }
	return {}


## Dragged from `from` to `to`: one end a button, the other wired to its
## channel.
func _finish_wire(from: Vector2i, to: Vector2i) -> void:
	if from == to or not _level.is_in_bounds(to):
		return
	var a := _wire_end(from)
	var b := _wire_end(to)
	if a.is_empty() or b.is_empty() or a["button"] == b["button"]:
		_set_status("A wire goes from a button to a tile it switches")
		return
	var button := from if a["button"] else to
	var target := to if a["button"] else from
	var target_layer: int = b["layer"] if a["button"] else a["layer"]
	var channel := int(_level.get_config(button, LevelData.Layer.FLOOR)["channel"])
	_record()
	_level.set_config(target, target_layer, { "channel": channel })
	_changed()
	Audio.play(&"editor_paint")
	_set_status(tr("Wired to channel %d") % channel)


## Middle-click with the wire brush: `cell` isn't wired any more.
func _unwire(cell: Vector2i) -> void:
	var end := _wire_end(cell) if _level.is_in_bounds(cell) else {}
	if end.is_empty() or end["button"] or int(_level.get_config(cell, end["layer"])["channel"]) == 0:
		return
	_record()
	_level.set_config(cell, end["layer"], { "channel": 0 })
	_changed()
	Audio.play(&"editor_paint")
	_set_status("Unwired")


## Which wires the canvas shows: all of them with the wire brush (or a
## button / gate brush), else the channel of the tile whose settings are
## open, or the one under the mouse.
func _update_wire_view() -> void:
	var channel := -1
	if _brush_tile in [WIRE_BRUSH, LevelData.Tile.BUTTON, LevelData.Tile.GATE]:
		channel = 0
	else:
		for cell: Vector2i in [_config_popup.cell() if _config_popup.visible else LevelCanvas.NO_CELL, _canvas.hover_cell]:
			if _level.is_in_bounds(cell):
				var wire := LevelCanvas.wire_at(_level, cell)
				if not wire.is_empty():
					channel = wire["channel"]
					break
	_canvas.wire_channel = channel


func _paint(cell: Vector2i) -> void:
	if not _level.is_in_bounds(cell):
		return
	if _brush_tile == PAINT_BRUSH or _brush_tile == PAINT_ERASER:
		if not _level.set_paint(cell, _paint_brush if _brush_tile == PAINT_BRUSH else {}):
			_set_status("Only plain floor can be painted - not ice, goo, belts, pads, ...")
			return
		_changed()
		Audio.play(&"editor_paint")
		return
	if _brush_tile == LAUNCH_ZONE:
		_level.set_launch_zone(cell, _brush_id())
	elif _brush_tile == LevelData.Tile.EMPTY:
		_level.set_tile(cell, LevelData.Tile.EMPTY)
	else:
		_level.paint(cell, _brush_tile, _brush_config)
	_changed()
	Audio.play(&"editor_paint")


## Deletes the cell's top tile - the mist, else what stands there, else the
## floor - or (`whole_cell`) everything in it.
func _erase(cell: Vector2i, whole_cell := false) -> void:
	if not _level.is_in_bounds(cell):
		return
	if _brush_tile == LAUNCH_ZONE and not whole_cell:
		_level.set_launch_zone(cell, _brush_id(), false)  # just that launcher's zone
	elif whole_cell:
		_level.set_tile(cell, LevelData.Tile.EMPTY)
	else:
		var erased := false
		for layer: int in [LevelData.Layer.EFFECT, LevelData.Layer.SOLID, LevelData.Layer.FLOOR]:
			if _level.get_tile(cell, layer) != LevelData.Tile.EMPTY:
				_level.clear_layer(cell, layer)
				erased = true
				break
		if erased:
			pass
		elif not _level.get_paint(cell).is_empty():
			_level.set_paint(cell, {})  # (the paint's under everything)
		else:
			_level.set_launch_zones(cell, [])  # (and landing zones last)
	_changed()
	Audio.play(&"editor_paint")


## Opens the settings of the cell's configurable tiles (if it has any) -
## or, painting, picks up the cell's paint for the brush.
func configure(cell: Vector2i) -> void:
	if _brush_tile == PAINT_BRUSH and not _level.get_paint(cell).is_empty():
		_paint_brush = _level.get_paint(cell)
		_show_paint_brush()
		_set_status("Picked up that tile's paint")
		return
	if not _level.is_in_bounds(cell) or not TileConfigPopup.has_settings(_level, cell):
		_set_status("Nothing to set up here - right-click a teleporter pad, a launcher, a bridge, a bomb spawner or a power-up")
		return
	_record()
	if LevelData.is_launcher(_level.get_tile(cell, LevelData.Layer.FLOOR)) and _is_launch_brush():
		# Its zone is the one to work on now.
		_brush_config = { "id": int(_level.get_config(cell, LevelData.Layer.FLOOR).get("id", 1)) }
		_refresh_palette()
	_config_popup.edit(_level, cell)
	_config_popup.show_at(Vector2i(get_global_mouse_position()))
	_update_zone_view()


## A tile's settings changed in the popup. A teleporter's also become the
## brush's: the next pad painted is its twin.
func _on_tile_config_changed(layer: int, config: Dictionary) -> void:
	_changed()
	if layer == LevelData.Layer.FLOOR and _brush_tile == LevelData.Tile.TELEPORTER:
		_brush_config = config
		_refresh_palette()
	elif layer == LevelData.Layer.FLOOR and _is_launch_brush() and config.has("id") \
			and LevelData.is_launcher(_level.get_tile(_config_popup.cell(), layer)):
		_brush_config = { "id": int(config["id"]) }
		_refresh_palette()
	_update_zone_view()


## True for the launcher and landing zone brushes (they share an id).
func _is_launch_brush() -> bool:
	return LevelData.is_launcher(_brush_tile) or _brush_tile == LAUNCH_ZONE


## The launcher / zone brush's id.
func _brush_id() -> int:
	return int(_brush_config.get("id", 1))


## Shows the landing zone of the launcher picked: the launcher or zone
## brush's id, or the launcher (or gas vent) whose settings are open.
func _update_zone_view() -> void:
	var id := -1
	if _config_popup.visible:
		var cell := _config_popup.cell()
		var tile := _level.get_tile(cell, LevelData.Layer.FLOOR)
		if LevelData.is_launcher(tile):
			id = int(_level.get_config(cell, LevelData.Layer.FLOOR).get("id", 1))
		elif tile == LevelData.Tile.GAS_VENT and int(_level.get_config(cell, LevelData.Layer.FLOOR)["zone"]) > 0:
			id = int(_level.get_config(cell, LevelData.Layer.FLOOR)["zone"])
	if id < 0 and _is_launch_brush():
		id = _brush_id()
	_canvas.shown_zone_id = id
	_update_wire_view()  # (the wires of the tile whose settings are open, too)


# =============================================================================
# SELECTION, COPY & PASTE
# =============================================================================

## The cells from `a` to `b` (either way round), inside the level.
func _rect_between(a: Vector2i, b: Vector2i) -> Rect2i:
	var rect := Rect2i(a.min(b), (a - b).abs() + Vector2i.ONE)
	return rect.intersection(Rect2i(0, 0, _level.width, _level.height))


func _set_selection(rect: Rect2i) -> void:
	_selection = rect
	_canvas.selection = rect


func select_all() -> void:
	_set_selection(Rect2i(0, 0, _level.width, _level.height))


## What copy and cut work on: the selection, or else the cell under the mouse.
func _copy_area() -> Rect2i:
	if _selection.has_area():
		return _selection
	if _level.is_in_bounds(_canvas.hover_cell):
		return Rect2i(_canvas.hover_cell, Vector2i.ONE)
	return Rect2i()


## Every cell of `rect`, with all its tiles and their settings.
func _read_block(rect: Rect2i) -> Dictionary:
	var cells := []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			cells.append(_level.get_cell(Vector2i(x, y)))
	return { "size": rect.size, "cells": cells }


## Puts a block's cells in with its top-left at `origin` (what falls outside
## the level is left out).
func _write_block(block: Dictionary, origin: Vector2i) -> void:
	var size: Vector2i = block["size"]
	for y in size.y:
		for x in size.x:
			_level.set_cell(origin + Vector2i(x, y), block["cells"][y * size.x + x])


func _clear_area(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_level.set_tile(Vector2i(x, y), LevelData.Tile.EMPTY)


## A block turned `turns` quarter turns clockwise - its cells moved round,
## and the belts, arrows, timed bridges and painted arrows in them turned too.
static func rotated_block(block: Dictionary, turns: int) -> Dictionary:
	var result := block
	for i in posmod(turns, 4):
		var size: Vector2i = result["size"]
		var cells := []
		cells.resize(size.x * size.y)
		for y in size.y:
			for x in size.x:
				# (x, y) goes to (size.y - 1 - y, x) in the turned block, size.y wide.
				var cell: Array = (result["cells"][y * size.x + x] as Array).duplicate(true)
				for layer in LevelData.Layer.size():
					cell[layer][1] = LevelData.rotated_config(cell[layer][0], cell[layer][1], 1)
					cell[layer][0] = LevelData.rotated(cell[layer][0], 1)
				if cell.size() > LevelData.PAINT_INDEX:
					cell[LevelData.PAINT_INDEX] = FloorPaint.rotated(cell[LevelData.PAINT_INDEX], 1)
				cells[x * size.y + (size.y - 1 - y)] = cell
		result = { "size": Vector2i(size.y, size.x), "cells": cells }
	return result


func copy() -> void:
	var area := _copy_area()
	if not area.has_area():
		_set_status("Select something to copy first (Shift+drag)")
		return
	_clipboard = _read_block(area)
	_start_pasting()
	_set_status(tr("Copied %d × %d. %s") % [area.size.x, area.size.y, tr(PASTE_HELP)])


func cut() -> void:
	var area := _copy_area()
	if not area.has_area():
		_set_status("Select something to cut first (Shift+drag)")
		return
	_clipboard = _read_block(area)
	_record()
	_clear_area(area)
	_set_selection(Rect2i())
	_changed()
	_start_pasting()
	_set_status(tr("Cut %d × %d. %s") % [area.size.x, area.size.y, tr(PASTE_HELP)])


func paste() -> void:
	if (_clipboard["cells"] as Array).is_empty():
		_set_status("Nothing copied yet (Ctrl+C)")
		return
	_start_pasting()
	_set_status(PASTE_HELP)


func _start_pasting() -> void:
	_pasting = true
	_set_selection(Rect2i())
	_canvas.show_preview(_clipboard["cells"], _clipboard["size"])
	var hover := _canvas.hover_cell
	_canvas.preview_origin = _paste_origin(hover if hover != LevelCanvas.NO_CELL else Vector2i.ZERO)


func _stop_pasting() -> void:
	_pasting = false
	_canvas.show_preview([], Vector2i.ZERO)
	_set_status(PAINT_HELP)


func is_pasting() -> bool:
	return _pasting


## Where a paste goes with the mouse over `cell`: the block centered on it.
func _paste_origin(cell: Vector2i) -> Vector2i:
	return cell - (_clipboard["size"] as Vector2i - Vector2i.ONE) / 2


## Pastes the copied cells (still pasting after: click again for another).
func _paste_at(origin: Vector2i) -> void:
	_record()
	_write_block(_clipboard, origin)
	_changed()
	Audio.play(&"editor_paint")


func delete_selection() -> void:
	if not _selection.has_area():
		return
	_record()
	_clear_area(_selection)
	_changed()


# =============================================================================
# ROTATING
# =============================================================================

## Turns what you're working with, `turns` quarter turns clockwise: what's
## being pasted, else the selection (in place, round its middle), else the
## belts, arrows and timed bridges in the cell under the mouse, else the brush.
func rotate(turns: int) -> void:
	if _pasting:
		var hover_origin := _canvas.preview_origin + (_clipboard["size"] as Vector2i - Vector2i.ONE) / 2
		_clipboard = rotated_block(_clipboard, turns)
		_canvas.show_preview(_clipboard["cells"], _clipboard["size"])
		_canvas.preview_origin = _paste_origin(hover_origin)
	elif _selection.has_area():
		_rotate_selection(turns)
	elif _level.is_in_bounds(_canvas.hover_cell) and _has_directional_tile(_canvas.hover_cell):
		_record()
		var cell := _canvas.hover_cell
		for layer in LevelData.Layer.size():
			var tile := _level.get_tile(cell, layer)
			if LevelData.is_directional(tile):
				_level.set_tile(cell, LevelData.rotated(tile, turns))
			elif LevelData.turns_by_config(tile):
				var config := _level.get_config(cell, layer)
				_level.set_config(cell, layer, LevelData.rotated_config(tile, config, turns))
		_changed()
	elif LevelData.is_directional(_brush_tile):
		_brush_tile = LevelData.rotated(_brush_tile, turns)
		_refresh_palette()
	elif LevelData.turns_by_config(_brush_tile):
		_brush_config = LevelData.rotated_config(_brush_tile, _brush_config, turns)
		_refresh_palette()
	else:
		return
	Audio.play(&"editor_paint")


func _has_directional_tile(cell: Vector2i) -> bool:
	for layer in LevelData.Layer.size():
		var tile := _level.get_tile(cell, layer)
		if LevelData.is_directional(tile) or LevelData.turns_by_config(tile):
			return true
	return false


func _rotate_selection(turns: int) -> void:
	_record()
	var block := rotated_block(_read_block(_selection), turns)
	_clear_area(_selection)
	var size: Vector2i = block["size"]
	var origin := _selection.position + (_selection.size - size) / 2
	_write_block(block, origin)
	_set_selection(Rect2i(origin, size).intersection(Rect2i(0, 0, _level.width, _level.height)))
	_changed()


# =============================================================================
# KEYS
# =============================================================================

func _unhandled_key_input(event: InputEvent) -> void:
	if _rules_screen.visible:
		return  # the Level Rules screen covers the editor: no shortcuts under it
	if handle_key(event):
		get_viewport().set_input_as_handled()


## Runs the shortcut for a key press (see SHORTCUTS). True if it was one.
func handle_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo and key.keycode != KEY_R:
		return false
	var ctrl := key.ctrl_pressed or key.meta_pressed
	match key.keycode:
		KEY_R when not ctrl:
			rotate(-1 if key.shift_pressed else 1)
		KEY_C when ctrl:
			copy()
		KEY_X when ctrl:
			cut()
		KEY_V when ctrl:
			paste()
		KEY_A when ctrl:
			select_all()
		KEY_Z when ctrl:
			if key.shift_pressed:
				redo()
			else:
				undo()
		KEY_Y when ctrl:
			redo()
		KEY_S when ctrl:
			_save()
		KEY_F when ctrl:
			focus_search()
		KEY_F1, KEY_F2, KEY_F3:
			show_page(key.keycode - KEY_F1)
		KEY_F4:
			set_shortcuts_visible(not _shortcuts_panel.visible)
		KEY_DELETE, KEY_BACKSPACE:
			delete_selection()
		KEY_ESCAPE:
			if _pasting:
				_stop_pasting()
			elif _selection.has_area():
				_set_selection(Rect2i())
			else:
				return false
		_:
			return false
	return true


# =============================================================================
# SAVE / LOAD / IMPORT / EXPORT / PLAY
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
		_set_status(tr("Could not save %s (error %d)") % [path, err])
		return ""
	_set_status(tr("Saved \"%s\"") % LevelLibrary.display_name(path))
	return path


func _on_save() -> void:
	_save()


func _on_play() -> void:
	var path := _save()
	if path == "":
		return
	SceneRouter.playtest_level(path)


## Opens a level file from anywhere. It's named after the file - saving
## then makes it one of your levels.
func import_level(path: String) -> bool:
	var level := LevelData.load_file(path)
	if level == null:
		_set_status(tr("Could not read a level from %s") % path)
		return false
	_record()
	_set_level(level)
	_name_edit.text = path.get_file().get_basename()
	_set_status(tr("Imported %s - save to add it to your levels") % path.get_file())
	return true


## Saves the level as a file anywhere (to share it, or keep a copy).
func export_level(path: String) -> bool:
	if path.get_extension() != "json":
		path += ".json"
	var err := _level.save_file(path)
	if err != OK:
		_set_status(tr("Could not export to %s (error %d)") % [path, err])
		return false
	_set_status(tr("Exported to %s") % path)
	return true


func _show_file_dialog(exporting: bool) -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "Export Level" if exporting else "Import Level"
	dialog.filters = PackedStringArray(["*.json ; Level files"])
	dialog.use_native_dialog = true
	if exporting:
		var level_name := _name_edit.text.strip_edges()
		dialog.current_file = LevelLibrary.sanitize_name(level_name if level_name != "" else "level") + ".json"
	dialog.file_selected.connect(func(path: String) -> void:
		if exporting:
			export_level(path)
		else:
			import_level(path))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_ratio(0.6)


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
				_record()
				_open_level(entry["path"], false)
			)
			box.add_child(button)

	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered()


## Shows or hides the shortcuts panel (the ? button stays in step).
func set_shortcuts_visible(on: bool) -> void:
	_shortcuts_panel.visible = on
	%HelpButton.set_pressed_no_signal(on)


func _build_shortcuts_panel() -> void:
	_shortcuts_panel = PanelContainer.new()
	_shortcuts_panel.name = "ShortcutsPanel"
	_shortcuts_panel.theme_type_variation = &"Card"
	_shortcuts_panel.custom_minimum_size = Vector2(360, 0)
	_shortcuts_panel.visible = false
	%CanvasCard.add_sibling(_shortcuts_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_shortcuts_panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "Shortcuts"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "Hide the shortcuts (F4)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(set_shortcuts_visible.bind(false))
	header.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 20)
	scroll.add_child(list)
	for section: Array in SHORTCUTS:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 12)
		list.add_child(box)
		var heading := Label.new()
		heading.theme_type_variation = &"SectionLabel"
		heading.text = tr(section[0]).to_upper()
		box.add_child(heading)
		for entry: Array in section[1]:
			box.add_child(_shortcut_row(entry))


## One shortcut: its key caps on top, what it does under them.
func _shortcut_row(entry: Array) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var caps := HFlowContainer.new()
	caps.add_theme_constant_override("h_separation", 4)
	caps.add_theme_constant_override("v_separation", 4)
	row.add_child(caps)
	var alternatives: Array = entry[0]
	for a in alternatives.size():
		if a > 0:
			caps.add_child(_cap_joint("/"))
		var keys: Array = alternatives[a]
		for k in keys.size():
			if k > 0:
				caps.add_child(_cap_joint("+"))
			caps.add_child(_key_cap(keys[k]))
	var what := Label.new()
	what.text = entry[1]
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(what)
	if entry[2] != "":
		var note := Label.new()
		note.theme_type_variation = &"MutedLabel"
		note.text = entry[2]
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(note)
	return row


func _key_cap(key_name: String) -> Control:
	var cap := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.09)
	style.border_color = Color(1, 1, 1, 0.22)
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.set_corner_radius_all(5)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	# Key labels stay as printed on the keyboard; mouse words are translated.
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = tr(key_name) if key_name in MOUSE_CAPS else key_name
	label.add_theme_font_size_override("font_size", 15)
	cap.add_child(label)
	return cap


func _cap_joint(text: String) -> Label:
	var joint := Label.new()
	joint.theme_type_variation = &"MutedLabel"
	joint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	joint.text = text
	return joint


# =============================================================================
# PALETTE
# =============================================================================

## The sidebar: its pages (Tiles, Paint, Level - see PAGES) with a button
## each on top, and the brush strip under them: what left-click paints now.
func _build_palette() -> void:
	var page_group := ButtonGroup.new()
	for i in PAGES.size():
		var page_button := Button.new()
		page_button.text = PAGES[i]
		page_button.toggle_mode = true
		page_button.button_group = page_group
		page_button.button_pressed = i == 0
		page_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page_button.pressed.connect(show_page.bind(i))
		_pages.add_child(page_button)
		_page_buttons.append(page_button)
	_palette.add_child(_build_tiles_page())
	_palette.move_child(_palette.get_child(_palette.get_child_count() - 1), 0)
	_palette.add_child(_build_paint_panel())
	_palette.move_child(_palette.get_child(_palette.get_child_count() - 1), 1)
	_palette.current_tab = 0
	_brush_swatch.disabled = true
	_brush_swatch.toggle_mode = false
	_brush_swatch.painter = _draw_brush
	_brush_swatch.focus_mode = Control.FOCUS_NONE
	_brush.add_child(_brush_swatch)
	_brush_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brush_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brush_label.custom_minimum_size = Vector2(1, 0)
	_brush_label.add_theme_font_size_override("font_size", 14)
	_brush.add_child(_brush_label)
	_brush_id_spin.min_value = 0
	_brush_id_spin.max_value = LevelData.MAX_TELEPORTER_ID
	_brush_id_spin.prefix = "ID"
	_brush_id_spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brush_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brush_id_spin.tooltip_text = "The launcher's ID - its landing zone goes by it"
	_brush_id_spin.value_changed.connect(func(value: float) -> void:
		_brush_config = { "id": int(value) }
		_refresh_palette())
	_brush.add_child(_brush_id_spin)
	_select_brush(_brush_tile, {})
	_looks.updated.connect(_refresh_palette)


## Shows sidebar page `index` (see PAGES). The Paint page takes the paint
## brush up, the Tiles page the tile brush from before.
func show_page(index: int) -> void:
	_palette.current_tab = index
	_page_buttons[index].button_pressed = true
	if PAGES[index] == "Paint" and _brush_tile != PAINT_BRUSH and _brush_tile != PAINT_ERASER:
		_last_tile_brush = [_brush_tile, _brush_config]
		_select_brush(PAINT_BRUSH, {})
	elif PAGES[index] == "Tiles" and (_brush_tile == PAINT_BRUSH or _brush_tile == PAINT_ERASER):
		_select_brush(_last_tile_brush[0], _last_tile_brush[1])


## Ctrl+F: the search box of the page shown (the Paint page's searches its
## icons).
func focus_search() -> void:
	var page: String = PAGES[_palette.current_tab]
	if page == "Level":
		show_page(0)
		page = "Tiles"
	var box: LineEdit = _tile_search if page == "Tiles" else _paint_controls["icon_search"]
	box.grab_focus()
	box.select_all()


## The Tiles page: a search box, the eraser, then every section (PALETTE)
## as a grid of tile buttons.
func _build_tiles_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "Tiles"
	page.add_theme_constant_override("separation", 6)
	_tile_search.placeholder_text = "Search tiles...  (Ctrl+F)"
	_tile_search.clear_button_enabled = true
	_tile_search.text_changed.connect(_filter_tiles)
	page.add_child(_tile_search)
	_eraser.text = "Eraser - clears whole cells"
	_eraser.toggle_mode = true
	_eraser.button_group = _brush_group
	_eraser.pressed.connect(_select_brush.bind(LevelData.Tile.EMPTY, {}))
	page.add_child(_eraser)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	page.add_child(scroll)
	for section: Dictionary in PALETTE:
		var title := Label.new()
		title.theme_type_variation = &"SectionLabel"
		title.text = tr(section["title"] as String).to_upper()
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.custom_minimum_size = Vector2(1, 0)  # wraps instead of widening the sidebar
		box.add_child(title)
		var grid := HFlowContainer.new()
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		box.add_child(grid)
		var swatches: Array[PaletteSwatch] = []
		for entry: Array in section["tiles"]:
			var tile: int = entry[0]
			var config: Dictionary = entry[1] if entry.size() > 1 else {}
			var button := PaletteSwatch.new()
			button.button_group = _brush_group
			var slot := [button, tile, config]
			button.painter = func(on: Control, rect: Rect2) -> void: _draw_tile_swatch(on, rect, slot[1], slot[2])
			button.pressed.connect(func() -> void: _select_brush(slot[1], slot[2]))
			button.search_text = ("%s %s %s %s" % [_full_name(tile, config), _label(tile, config), tr(section["title"]),
				_english_name(tile, config)]).to_lower()  # (found by its English name too)
			grid.add_child(button)
			_palette_buttons.append(slot)
			swatches.append(button)
		_tile_sections.append([title, grid, swatches])
	return page


## Hides the tile buttons (and whole sections) the search doesn't match.
func _filter_tiles(query: String) -> void:
	for section: Array in _tile_sections:
		var shown := 0
		for swatch: PaletteSwatch in section[2]:
			swatch.visible = swatch.matches(query)
			shown += 1 if swatch.visible else 0
		(section[0] as Control).visible = shown > 0
		(section[1] as Control).visible = shown > 0


## A tile as it'll look on the canvas (on a plain floor tile).
func _draw_tile_swatch(on: Control, rect: Rect2, tile: int, config: Dictionary) -> void:
	if tile == WIRE_BRUSH:
		on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
		var a := rect.position + rect.size * Vector2(0.22, 0.75)
		var b := rect.position + rect.size * Vector2(0.78, 0.25)
		var mid := rect.position + rect.size * Vector2(0.3, 0.2)
		var points := PackedVector2Array()
		for i in 13:
			var t := i / 12.0
			points.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
		var color := WireColors.of(1)
		on.draw_polyline(points, Color(0, 0, 0, 0.6), maxf(rect.size.x * 0.12, 3.0), true)
		on.draw_polyline(points, color, maxf(rect.size.x * 0.07, 2.0), true)
		on.draw_circle(a, rect.size.x * 0.1, color)
		on.draw_circle(b, rect.size.x * 0.1, color)
		return
	if tile == LAUNCH_ZONE:
		on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
		on.draw_rect(rect, Color(LevelCanvas.ZONE_COLOR, 0.3))
		on.draw_rect(rect.grow(-1), LevelCanvas.ZONE_COLOR, false, 2.0)
		on.draw_arc(rect.get_center(), rect.size.x * 0.22, 0.0, TAU, 16, LevelCanvas.ZONE_COLOR, 2.0, true)
		on.draw_circle(rect.get_center(), rect.size.x * 0.06, LevelCanvas.ZONE_COLOR)
		on.draw_string(ThemeDB.fallback_font, rect.position + Vector2(2, rect.size.y - 3), str(config.get("id", 1)),
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(rect.size.y * 0.32), Color.WHITE)
		return
	var cell: Array = [[LevelData.Tile.EMPTY, {}], [LevelData.Tile.EMPTY, {}], [LevelData.Tile.EMPTY, {}], {}]
	if tile != LevelData.Tile.EMPTY:
		cell[LevelData.layer_of(tile)] = [tile, config]
	_canvas.draw_cell(rect, cell, true, 1.0, false, on)


## The brush strip's picture: the tile, the paint - or the eraser's cross.
func _draw_brush(on: Control, rect: Rect2) -> void:
	if _brush_tile == PAINT_BRUSH:
		on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
		FloorPaint.draw(on, rect, FloorPaint.normalized(_paint_brush))
	elif _brush_tile == PAINT_ERASER or _brush_tile == LevelData.Tile.EMPTY:
		on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
		var red := Color(1.0, 0.35, 0.3)
		on.draw_line(rect.position + rect.size * 0.2, rect.end - rect.size * 0.2, red, 4.0)
		on.draw_line(Vector2(rect.end.x, rect.position.y) + Vector2(-1, 1) * rect.size * 0.2,
			Vector2(rect.position.x, rect.end.y) + Vector2(1, -1) * rect.size * 0.2, red, 4.0)
	else:
		_draw_tile_swatch(on, rect, _brush_tile, _brush_config)


## Paint with `tile` (EMPTY: the eraser; PAINT_BRUSH / PAINT_ERASER) and
## those settings.
func _select_brush(tile: int, config: Dictionary) -> void:
	_brush_tile = tile
	_brush_config = config.duplicate()
	if _pasting:
		_stop_pasting()
	_refresh_palette()


## Keeps the sidebar showing the brush: which button is down, belt and
## arrow buttons pointing the brush's way, the teleporter in its settings -
## and the brush strip.
func _refresh_palette() -> void:
	_eraser.set_pressed_no_signal(_brush_tile == LevelData.Tile.EMPTY)
	if _paint_controls.has("paint"):
		(_paint_controls["paint"] as Button).set_pressed_no_signal(_brush_tile == PAINT_BRUSH)
		(_paint_controls["unpaint"] as Button).set_pressed_no_signal(_brush_tile == PAINT_ERASER)
	for slot: Array in _palette_buttons:
		var button: PaletteSwatch = slot[0]
		var tile: int = slot[1]
		if LevelData.is_directional(tile) and _same_kind(tile, _brush_tile):
			tile = _brush_tile
			slot[1] = tile
		var config: Dictionary = slot[2]
		if (tile == LevelData.Tile.TELEPORTER or LevelData.turns_by_config(tile)) and _brush_tile == tile:
			config = _brush_config
			slot[2] = config
		if (LevelData.is_launcher(tile) or tile == LAUNCH_ZONE) and _is_launch_brush():
			config = { "id": _brush_id() }
			slot[2] = config
		button.tooltip_text = "%s\n%s" % [_full_name(tile, config), _layer_hint(tile)]
		button.set_pressed_no_signal(tile == _brush_tile and (config == _brush_config or tile != LevelData.Tile.POWERUP))
		button.queue_redraw()
	_brush_label.text = brush_description()
	_brush_swatch.queue_redraw()
	_brush_id_spin.visible = _is_launch_brush()
	_brush_id_spin.set_value_no_signal(_brush_id())
	_update_zone_view()


## What the brush strip says: the brush, and where it goes.
func brush_description() -> String:
	match _brush_tile:
		PAINT_BRUSH:
			return tr("Paint: %s\nPlain floor only - plays like any floor") % _paint_summary()
		PAINT_ERASER:
			return tr("Remove paint\nTakes the paint off plain floor")
		LevelData.Tile.EMPTY:
			return tr("Eraser\nClears whole cells")
		LAUNCH_ZONE:
			return tr("Landing zone of launcher %d\nIts bombs land only here. Middle-click takes a cell out.") % _brush_id()
		WIRE_BRUSH:
			return tr("Wire\nDrag from a button to what it switches. Middle-click unwires.")
	return "%s\n%s" % [_full_name(_brush_tile, _brush_config), _layer_hint(_brush_tile)]


static func _full_name(tile: int, config: Dictionary) -> String:
	if tile == LAUNCH_ZONE:
		return TranslationServer.translate("Launcher landing zone")
	if tile == WIRE_BRUSH:
		return TranslationServer.translate("Wire")
	if tile == LevelData.Tile.POWERUP:
		return TranslationServer.translate(Powerup.INFO[int(config.get("type", 0))]["name"])
	return _label(tile, config)


## A palette tile's name in English (searching finds it by that too).
static func _english_name(tile: int, config: Dictionary) -> String:
	if tile == LevelData.Tile.POWERUP:
		return Powerup.INFO[int(config.get("type", 0))]["name"]
	if tile == WIRE_BRUSH:
		return "Wire"
	return LevelCanvas.info(tile)["label"] if tile >= 0 and tile != LAUNCH_ZONE else ""


# =============================================================================
# PAINT
# =============================================================================

## Colors offered for the floor, patterns and icons (and Custom... for any).
const PAINT_COLORS: Array[String] = ["f2c12e", "141414", "ffffff", "8d99ae", "e63946", "f4a261", "ffd166",
	"06d6a0", "2a9d8f", "3a86ff", "1d3557", "8338ec", "ff70a6", "6b4f3a"]
const PAINT_SWATCH := 44
const COLOR_CHIP := 26


## The Paint page: the paint brush and its eraser, then the floor's color,
## the pattern (a grid) and its color, the icon (a grid, with a search) and
## its color.
func _build_paint_panel() -> Control:
	var page := VBoxContainer.new()
	page.name = "Paint"
	page.add_theme_constant_override("separation", 6)
	var brushes := HBoxContainer.new()
	brushes.add_theme_constant_override("separation", 6)
	for entry: Array in [["paint", "Paint", PAINT_BRUSH], ["unpaint", "Remove paint", PAINT_ERASER]]:
		var button := Button.new()
		button.text = entry[1]
		button.toggle_mode = true
		button.button_group = _brush_group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var brush: int = entry[2]
		button.pressed.connect(func() -> void: _select_brush(brush, {}))
		brushes.add_child(button)
		_paint_controls[entry[0]] = button
	page.add_child(brushes)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	page.add_child(scroll)

	_paint_title(box, "Floor color")
	box.add_child(_color_chips("color", true))

	_paint_title(box, "Pattern")
	var patterns := HFlowContainer.new()
	patterns.add_theme_constant_override("h_separation", 4)
	patterns.add_theme_constant_override("v_separation", 4)
	var pattern_ids: Array = [""] + FloorPaint.PATTERNS.keys()
	for id: String in pattern_ids:
		var name_text: String = "None" if id == "" else FloorPaint.PATTERNS[id]
		var swatch := _paint_swatch("pattern", id, name_text)
		swatch.painter = func(on: Control, rect: Rect2) -> void:
			var paint := _paint_brush.duplicate()
			paint.erase("icon")
			if id == "":
				paint.erase("pattern")
			else:
				paint["pattern"] = id
			on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
			FloorPaint.draw(on, rect, FloorPaint.normalized(paint))
			if id == "":
				_draw_none(on, rect)
		patterns.add_child(swatch)
	box.add_child(patterns)
	_paint_caption(box, "Pattern color")
	box.add_child(_color_chips("pattern_color", false))

	_paint_title(box, "Icon on top")
	var search := LineEdit.new()
	search.placeholder_text = "Search icons...  (Ctrl+F)"
	search.clear_button_enabled = true
	box.add_child(search)
	_paint_controls["icon_search"] = search
	var icons := HFlowContainer.new()
	icons.add_theme_constant_override("h_separation", 4)
	icons.add_theme_constant_override("v_separation", 4)
	var icon_swatches: Array[PaletteSwatch] = []
	for entry: Array in [["", "None"]] + FloorPaint.icons():
		var id: String = entry[0]
		var swatch := _paint_swatch("icon", id, entry[1])
		swatch.painter = func(on: Control, rect: Rect2) -> void:
			on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
			if id == "":
				_draw_none(on, rect)
			else:
				FloorPaint.draw(on, rect, { "icon": id, "icon_color": _paint_brush.get("icon_color",
					FloorPaint.DEFAULT_ICON_COLOR) })
		icons.add_child(swatch)
		icon_swatches.append(swatch)
	search.text_changed.connect(func(query: String) -> void:
		for swatch in icon_swatches:
			swatch.visible = swatch.matches(query))
	box.add_child(icons)
	_paint_caption(box, "Icon color")
	box.add_child(_color_chips("icon_color", false))

	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = "Paints plain floor only - it plays like any floor. Right-click a painted tile to pick up its paint."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(1, 0)
	box.add_child(hint)
	_build_color_popup()
	_show_paint_brush()
	return page


func _paint_title(box: VBoxContainer, title: String) -> void:
	var label := Label.new()
	label.theme_type_variation = &"SectionLabel"
	label.text = tr(title).to_upper()
	box.add_child(label)


func _paint_caption(box: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.theme_type_variation = &"MutedLabel"
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	box.add_child(label)


## A button in the pattern or icon grid: picks `id` for the brush's `key`.
func _paint_swatch(key: String, id: String, name_text: String) -> PaletteSwatch:
	var swatch := PaletteSwatch.new(PAINT_SWATCH)
	swatch.tooltip_text = name_text
	swatch.search_text = ("%s %s %s" % [tr(name_text), name_text, id.replace(":", " ").replace("_", " ")]).to_lower()
	swatch.set_meta(&"paint_value", id)
	swatch.pressed.connect(func() -> void: set_paint_part(key, id))
	(_paint_controls.get_or_add(key + "_swatches", []) as Array).append(swatch)
	return swatch


## A row of color chips for the brush's `key` - "None" first if `optional`
## (the usual floor), "Custom..." last (any color).
func _color_chips(key: String, optional: bool) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 3)
	row.add_theme_constant_override("v_separation", 3)
	var values: Array = ([""] if optional else []) + PAINT_COLORS
	for value: String in values:
		var chip := PaletteSwatch.new(COLOR_CHIP)
		chip.tooltip_text = "None - the usual floor" if value == "" else "#" + value
		chip.set_meta(&"paint_value", value)
		chip.painter = func(on: Control, rect: Rect2) -> void:
			if value == "":
				on.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false)
				_draw_none(on, rect)
			else:
				on.draw_rect(rect, Color(value))
		chip.pressed.connect(func() -> void: set_paint_part(key, value))
		row.add_child(chip)
		(_paint_controls.get_or_add(key + "_chips", []) as Array).append(chip)
	var custom := PaletteSwatch.new(COLOR_CHIP)
	custom.tooltip_text = "Custom color..."
	custom.painter = func(on: Control, rect: Rect2) -> void:
		var current: String = _paint_brush.get(key, "")
		if current != "" and current not in PAINT_COLORS:
			on.draw_rect(rect, Color(current))
		else:
			for i in 6:
				on.draw_rect(Rect2(rect.position + Vector2(rect.size.x * i / 6.0, 0), Vector2(rect.size.x / 6.0 + 0.5,
					rect.size.y)), Color.from_hsv(i / 6.0, 0.7, 0.95))
		on.draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, rect.size.y * 0.75), "+",
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(rect.size.y * 0.8), Color.WHITE)
	custom.pressed.connect(func() -> void: _open_color_popup(key, custom))
	row.add_child(custom)
	_paint_controls[key + "_custom"] = custom
	return row


## A slashed circle: "nothing here".
func _draw_none(on: Control, rect: Rect2) -> void:
	var color := Color(1, 1, 1, 0.55)
	var radius := rect.size.x * 0.3
	on.draw_arc(rect.get_center(), radius, 0.0, TAU, 24, color, 2.0, true)
	on.draw_line(rect.get_center() + Vector2(-1, 1) * radius * 0.7, rect.get_center() + Vector2(1, -1) * radius * 0.7,
		color, 2.0)


## The Custom... color picker: a popup kept on the screen.
func _build_color_popup() -> void:
	_color_popup = PopupPanel.new()
	var picker := ColorPicker.new()
	picker.edit_alpha = false
	picker.presets_visible = false
	picker.can_add_swatches = false
	picker.color_changed.connect(func(color: Color) -> void:
		if _color_popup_key != "":
			set_paint_part(_color_popup_key, color.to_html(false)))
	_color_popup.add_child(picker)
	_paint_controls["picker"] = picker
	add_child(_color_popup)
	move_child(_rules_screen, -1)  # still over everything


## Opens the color picker for the brush's `key`, next to `anchor` - moved
## in so all of it is on the screen.
func _open_color_popup(key: String, anchor: Control) -> void:
	_color_popup_key = key
	var picker: ColorPicker = _paint_controls["picker"]
	picker.color = Color(_paint_brush.get(key, PAINT_COLORS[0]))
	_color_popup.reset_size()
	var size := _color_popup.get_contents_minimum_size() + Vector2(16, 16)
	var screen := get_viewport().get_visible_rect()
	var anchor_rect := anchor.get_global_rect()
	var at := Vector2(anchor_rect.end.x + 8.0, anchor_rect.position.y - size.y * 0.3)
	at = at.clamp(screen.position, screen.end - size)
	_color_popup.popup(Rect2i(Vector2i(at), Vector2i(size)))
	_show_paint_brush()


## Sets one part of the paint brush (a color, the pattern, the icon - "":
## none) and takes the paint brush up.
func set_paint_part(key: String, value: String) -> void:
	if value == "":
		_paint_brush.erase(key)
	else:
		_paint_brush[key] = value
	if _brush_tile != PAINT_BRUSH:
		_select_brush(PAINT_BRUSH, {})
	_show_paint_brush()


## The Paint page showing the brush: which pattern, icon and colors are
## picked (everything redrawn in the new colors), and the brush strip.
func _show_paint_brush() -> void:
	if _paint_controls.is_empty():
		return
	for key: String in ["color", "pattern_color", "icon_color", "pattern", "icon"]:
		var fallback := "" if key in ["color", "pattern", "icon"] else \
			(FloorPaint.DEFAULT_PATTERN_COLOR if key == "pattern_color" else FloorPaint.DEFAULT_ICON_COLOR)
		var current: String = _paint_brush.get(key, fallback)
		var group: Array = _paint_controls.get(key + "_swatches", _paint_controls.get(key + "_chips", []))
		for swatch: PaletteSwatch in group:
			swatch.set_pressed_no_signal(swatch.get_meta(&"paint_value") == current)
			swatch.queue_redraw()
		if _paint_controls.has(key + "_custom"):
			var custom: PaletteSwatch = _paint_controls[key + "_custom"]
			custom.set_pressed_no_signal(current != "" and current not in PAINT_COLORS)
			custom.queue_redraw()
	_brush_label.text = brush_description()
	_brush_swatch.queue_redraw()


## The paint brush in words: "Hazard stripes on yellow, with a star".
func _paint_summary() -> String:
	var paint := FloorPaint.normalized(_paint_brush)
	if paint.is_empty():
		return tr("nothing picked yet")
	var parts: Array[String] = []
	if paint.has("pattern"):
		parts.append(tr(FloorPaint.PATTERNS[paint["pattern"]]))
	if paint.has("color"):
		parts.append((tr("on #%s") if paint.has("pattern") else tr("#%s floor")) % paint["color"])
	if paint.has("icon"):
		for entry: Array in FloorPaint.icons():
			if entry[0] == paint["icon"]:
				var icon_name := tr(entry[1] as String).to_lower()
				parts.append(tr("with %s") % icon_name if not parts.is_empty() else icon_name)
	return " ".join(parts)


static func _same_kind(a: int, b: int) -> bool:
	return (LevelData.is_conveyor(a) and LevelData.is_conveyor(b)) or (LevelData.is_arrow(a) and LevelData.is_arrow(b))


static func _label(tile: int, config: Dictionary) -> String:
	if tile == LevelData.Tile.POWERUP:
		# (Curses and blessings are in their own sections: "Speed", not "Curse: Speed".)
		return TranslationServer.translate((Powerup.INFO[int(config.get("type", 0))]["name"] as String).trim_prefix("Curse: ") \
			.trim_prefix("Blessing: ").trim_prefix("Item: "))
	if tile == LevelData.Tile.TELEPORTER:
		return TranslationServer.translate("Teleporter %d") % int(config.get("id", 1))
	if tile == LevelData.Tile.LAUNCHER:
		return TranslationServer.translate("Bomb Launcher %d") % int(config.get("id", 1))
	if tile == LevelData.Tile.PLAYER_LAUNCHER:
		return TranslationServer.translate("Player Launch Pad %d") % int(config.get("id", 1))
	if tile == LAUNCH_ZONE:
		return TranslationServer.translate("Landing zone %d") % int(config.get("id", 1))
	if tile == WIRE_BRUSH:
		return TranslationServer.translate("Wire")
	if LevelData.is_conveyor(tile):
		return TranslationServer.translate("Belt %s") % LevelCanvas.info(tile)["glyph"]
	if LevelData.is_arrow(tile):
		return TranslationServer.translate("Kick Arrow %s") % LevelCanvas.info(tile)["glyph"]
	return TranslationServer.translate(LevelCanvas.info(tile)["label"].trim_suffix(" (over)"))


## Which layer a palette tile goes in, for its tooltip (in the game's
## language).
static func _layer_hint(tile: int) -> String:
	return TranslationServer.translate(_layer_hint_text(tile))


static func _layer_hint_text(tile: int) -> String:
	if tile == LAUNCH_ZONE:
		return "Where the launcher with that ID lobs its bombs (none: anywhere). Zones can overlap."
	if tile == LevelData.Tile.LAUNCHER:
		return "Floor - lobs bombs dropped in it into its landing zone (none: anywhere)"
	if tile == LevelData.Tile.PLAYER_LAUNCHER:
		return "Floor - flings players who step on it into its landing zone (none: anywhere)"
	if tile == LevelData.Tile.EMPTY:
		return "Clears the whole cell"
	if tile == WIRE_BRUSH:
		return "Drag from a button to a gate, bridge, spawner, vent, belt, pad or launcher to wire it to the button's channel"
	if tile == LevelData.Tile.GAS_VENT:
		return "Floor - puffs explosive gas round it. Right-click it to set how much, how often and where."
	if tile == LevelData.Tile.BUTTON:
		return "Floor - pressed by players and bombs; switches what's wired to its channel. Right-click it to set it up."
	if tile == LevelData.Tile.GATE:
		return "A wall that opens while its channel is on. Right-click it to pick the channel."
	if tile == LevelData.Tile.HOLE:
		return "Takes the whole cell - nothing can stand on it or hang over it"
	if tile == LevelData.Tile.BOMB_SPAWNER:
		return "A block that puts bombs out of its sides, by a sequence of steps. Right-click it to set the steps."
	if tile == LevelData.Tile.BRITTLE_BRIDGE:
		return "Over the void - gives way a moment after someone steps on it. Right-click it to give it its own timing."
	if tile == LevelData.Tile.TIMED_BRIDGE:
		return "Over the void - comes and goes. Right-click it to give it its own timing."
	if LevelData.is_conveyor(tile):
		return "Floor nothing can stand on - a mist can hang over it. R turns it."
	if LevelData.is_arrow(tile):
		return "Floor - something can stand on it, a mist hang over it. R turns it."
	match LevelData.layer_of(tile):
		LevelData.Layer.SOLID:
			return "Stands on the floor - can go on ice, goo, pads, ..."
		LevelData.Layer.EFFECT:
			return "Hangs over the cell - can go over any floor and anything on it"
	return "Floor - something solid and a mist can go on top"


func _set_status(message: String) -> void:
	_status.text = message
