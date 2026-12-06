class_name LevelCanvas
extends Control
## Draws a LevelData as a grid of colored cells and turns mouse input into
## paint requests. It doesn't change the level itself - the editor listens to
## `cell_painted` and decides what to do.
##
## Zooms to fit: cells shrink (down to MIN_CELL_SIZE) so the whole level fits
## in `fit_size` - the space the editor has for it. Only a level too big even
## then needs scrolling.

## Left button paints the selected tile, right button erases.
signal cell_painted(cell: Vector2i, erase: bool, is_drag: bool)

## Biggest and smallest cells, in pixels.
const MAX_CELL_SIZE := 40
const MIN_CELL_SIZE := 6
## Arrows and spawn numbers are hidden on cells smaller than this.
const MIN_GLYPH_CELL := 14
## A solid tile standing on a floor tile is drawn this much smaller, so the
## floor shows round it.
const SOLID_ON_FLOOR_INSET := 0.18
## Mists: how see-through, and the gap between their hatching lines.
const MIST_ALPHA := 0.45
const MIST_HATCH := 6
const GRID_LINE_COLOR := Color(0.45, 0.48, 0.6, 0.35)

## Editor color and label for every tile type.
const TILE_INFO := {
	LevelData.Tile.EMPTY: { "color": Color(0.13, 0.14, 0.19), "label": "Empty" },
	LevelData.Tile.HARD_BLOCK: { "color": Color(0.30, 0.30, 0.40), "label": "Hard Block" },
	LevelData.Tile.SOFT_BLOCK: { "color": Color(0.60, 0.40, 0.20), "label": "Soft Block" },
	LevelData.Tile.HOLE: { "color": Color(0.04, 0.04, 0.04), "label": "Hole" },
	LevelData.Tile.ICE: { "color": Color(0.60, 0.85, 1.00), "label": "Ice" },
	LevelData.Tile.CONVEYOR_UP: { "color": Color(0.80, 0.60, 0.10), "label": "Conveyor ↑", "glyph": "↑" },
	LevelData.Tile.CONVEYOR_DOWN: { "color": Color(0.80, 0.60, 0.10), "label": "Conveyor ↓", "glyph": "↓" },
	LevelData.Tile.CONVEYOR_LEFT: { "color": Color(0.80, 0.60, 0.10), "label": "Conveyor ←", "glyph": "←" },
	LevelData.Tile.CONVEYOR_RIGHT: { "color": Color(0.80, 0.60, 0.10), "label": "Conveyor →", "glyph": "→" },
	LevelData.Tile.ARROW_UP: { "color": Color(0.20, 0.55, 0.75), "label": "Kick Arrow ↑", "glyph": "⇑" },
	LevelData.Tile.ARROW_DOWN: { "color": Color(0.20, 0.55, 0.75), "label": "Kick Arrow ↓", "glyph": "⇓" },
	LevelData.Tile.ARROW_LEFT: { "color": Color(0.20, 0.55, 0.75), "label": "Kick Arrow ←", "glyph": "⇐" },
	LevelData.Tile.ARROW_RIGHT: { "color": Color(0.20, 0.55, 0.75), "label": "Kick Arrow →", "glyph": "⇒" },
	LevelData.Tile.STICKY: { "color": Color(0.54, 0.25, 0.72), "label": "Sticky Goo" },
	LevelData.Tile.WARP: { "color": Color(0.25, 0.20, 0.65), "label": "Warp Field", "glyph": "≈" },
	LevelData.Tile.TELEPORTER_1: { "color": Color(1.00, 0.62, 0.11), "label": "Teleporter (orange)", "glyph": "◎" },
	LevelData.Tile.TELEPORTER_2: { "color": Color(0.18, 0.77, 0.95), "label": "Teleporter (blue)", "glyph": "◎" },
	LevelData.Tile.TELEPORTER_3: { "color": Color(1.00, 0.31, 0.64), "label": "Teleporter (pink)", "glyph": "◎" },
	LevelData.Tile.TELEPORTER_4: { "color": Color(0.48, 0.85, 0.29), "label": "Teleporter (green)", "glyph": "◎" },
	LevelData.Tile.LAUNCHER: { "color": Color(0.85, 0.42, 0.12), "label": "Bomb Launcher", "glyph": "◉" },
	LevelData.Tile.SPEED_MIST: { "color": Color(0.60, 0.95, 1.00), "label": "Speed Mist (over)" },
	LevelData.Tile.POISON_MIST: { "color": Color(0.45, 0.85, 0.15), "label": "Poison Mist (over)" },
	LevelData.Tile.SPAWN_1: { "color": Color(0.20, 0.70, 0.30), "label": "Spawn P1", "glyph": "1" },
	LevelData.Tile.SPAWN_2: { "color": Color(0.30, 0.50, 1.00), "label": "Spawn P2", "glyph": "2" },
	LevelData.Tile.SPAWN_3: { "color": Color(0.90, 0.30, 0.30), "label": "Spawn P3", "glyph": "3" },
	LevelData.Tile.SPAWN_4: { "color": Color(0.90, 0.70, 0.10), "label": "Spawn P4", "glyph": "4" },
	LevelData.Tile.SPAWN_5: { "color": Color(0.65, 0.35, 0.95), "label": "Spawn P5", "glyph": "5" },
	LevelData.Tile.SPAWN_6: { "color": Color(1.00, 0.55, 0.15), "label": "Spawn P6", "glyph": "6" },
	LevelData.Tile.SPAWN_7: { "color": Color(0.20, 0.85, 0.90), "label": "Spawn P7", "glyph": "7" },
	LevelData.Tile.SPAWN_8: { "color": Color(1.00, 0.45, 0.75), "label": "Spawn P8", "glyph": "8" },
}

var level: LevelData:
	set(value):
		level = value
		_update_size()
		queue_redraw()

## The space to fit the level into (set by the editor when its size changes).
var fit_size := Vector2.ZERO:
	set(value):
		fit_size = value
		_update_size()
		queue_redraw()

## Current size of a cell in pixels (see _update_size).
var cell_size := MAX_CELL_SIZE

var _painting := false
var _erasing := false
var _last_cell := Vector2i(-1, -1)


func _ready() -> void:
	focus_mode = FOCUS_CLICK


## Black or white, whichever is readable on bg.
static func contrast_color(bg: Color) -> Color:
	return Color.BLACK if bg.get_luminance() > 0.5 else Color.WHITE


func cell_at(local_pos: Vector2) -> Vector2i:
	return Vector2i(floori(local_pos.x / cell_size), floori(local_pos.y / cell_size))


## The biggest cell size (up to MAX_CELL_SIZE) that fits the whole level in
## `available`, but not below MIN_CELL_SIZE.
static func fitting_cell_size(level_size: Vector2i, available: Vector2) -> int:
	if available.x <= 0.0 or available.y <= 0.0:
		return MAX_CELL_SIZE
	var fit := floori(minf((available.x - 1.0) / level_size.x, (available.y - 1.0) / level_size.y))
	return clampi(fit, MIN_CELL_SIZE, MAX_CELL_SIZE)


func _update_size() -> void:
	if level:
		cell_size = fitting_cell_size(Vector2i(level.width, level.height), fit_size)
		custom_minimum_size = Vector2(level.width * cell_size + 1, level.height * cell_size + 1)


func _draw() -> void:
	if not level:
		return
	for x in range(level.width):
		for y in range(level.height):
			_draw_cell(Vector2i(x, y))
	if cell_size < MIN_GLYPH_CELL:
		# Small cells: a lighter grid every 5 cells instead of around each one.
		for x in range(0, level.width + 1, 5):
			draw_line(Vector2(x * cell_size, 0), Vector2(x * cell_size, level.height * cell_size), GRID_LINE_COLOR)
		for y in range(0, level.height + 1, 5):
			draw_line(Vector2(0, y * cell_size), Vector2(level.width * cell_size, y * cell_size), GRID_LINE_COLOR)


## A cell's layers, bottom up: the floor, what stands on it (smaller, if
## there's a floor to show round it), then a mist hatched over both.
func _draw_cell(cell: Vector2i) -> void:
	var rect := Rect2(cell.x * cell_size, cell.y * cell_size, cell_size, cell_size)
	var floor_tile := level.get_tile(cell, LevelData.Layer.FLOOR)
	var solid := level.get_tile(cell, LevelData.Layer.SOLID)
	var mist := level.get_tile(cell, LevelData.Layer.EFFECT)
	draw_rect(rect, _info(floor_tile)["color"])
	var glyph_tile := floor_tile
	if solid != LevelData.Tile.EMPTY:
		var inset := cell_size * SOLID_ON_FLOOR_INSET if floor_tile != LevelData.Tile.EMPTY else 0.0
		draw_rect(rect.grow(-inset), _info(solid)["color"])
		glyph_tile = solid if _info(solid).has("glyph") or floor_tile == LevelData.Tile.EMPTY else floor_tile
	if mist != LevelData.Tile.EMPTY:
		var color: Color = _info(mist)["color"]
		draw_rect(rect, Color(color, MIST_ALPHA * 0.5))
		# Diagonal hatching, so the mist reads as over the tiles, not a tile.
		for offset in range(-cell_size, cell_size, MIST_HATCH):
			var from := Vector2(maxf(offset, 0.0), maxf(-offset, 0.0))
			var to := Vector2(minf(offset + cell_size, cell_size), minf(cell_size - offset, cell_size))
			draw_line(rect.position + from, rect.position + to, Color(color, MIST_ALPHA), 1.0)
	if cell_size >= MIN_GLYPH_CELL:
		draw_rect(rect, GRID_LINE_COLOR, false)
		var info := _info(glyph_tile)
		if info.has("glyph"):
			var font_size := roundi(cell_size * 0.5)
			draw_string(get_theme_default_font(), rect.position + Vector2(0, cell_size * 0.5 + font_size * 0.35),
					info["glyph"], HORIZONTAL_ALIGNMENT_CENTER, cell_size, font_size, contrast_color(info["color"]))


static func _info(tile: int) -> Dictionary:
	return TILE_INFO.get(tile, { "color": Color.MAGENTA, "label": "?" })


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT and button.button_index != MOUSE_BUTTON_RIGHT:
			return
		_painting = button.pressed
		_erasing = button.button_index == MOUSE_BUTTON_RIGHT
		if button.pressed:
			_last_cell = cell_at(button.position)
			cell_painted.emit(_last_cell, _erasing, false)
		accept_event()
	elif event is InputEventMouseMotion and _painting:
		var cell := cell_at((event as InputEventMouseMotion).position)
		if cell != _last_cell:
			_last_cell = cell
			cell_painted.emit(cell, _erasing, true)
