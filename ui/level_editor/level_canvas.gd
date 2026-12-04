class_name LevelCanvas
extends Control
## Draws a LevelData as a grid of colored cells and turns mouse input into
## paint requests. It doesn't change the level itself - the editor listens to
## `cell_painted` and decides what to do.

## Left button paints the selected tile, right button erases.
signal cell_painted(cell: Vector2i, erase: bool, is_drag: bool)

const CELL_SIZE := 40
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

var _painting := false
var _erasing := false
var _last_cell := Vector2i(-1, -1)


func _ready() -> void:
	focus_mode = FOCUS_CLICK


## Black or white, whichever is readable on bg.
static func contrast_color(bg: Color) -> Color:
	return Color.BLACK if bg.get_luminance() > 0.5 else Color.WHITE


func cell_at(local_pos: Vector2) -> Vector2i:
	return Vector2i(floori(local_pos.x / CELL_SIZE), floori(local_pos.y / CELL_SIZE))


func _update_size() -> void:
	if level:
		custom_minimum_size = Vector2(level.width * CELL_SIZE + 1, level.height * CELL_SIZE + 1)


func _draw() -> void:
	if not level:
		return
	var font := get_theme_default_font()
	for x in range(level.width):
		for y in range(level.height):
			var tile := level.get_tile(Vector2i(x, y))
			var info: Dictionary = TILE_INFO.get(tile, { "color": Color.MAGENTA })
			var rect := Rect2(x * CELL_SIZE, y * CELL_SIZE, CELL_SIZE, CELL_SIZE)
			draw_rect(rect, info["color"])
			draw_rect(rect, GRID_LINE_COLOR, false)
			if info.has("glyph"):
				draw_string(font, rect.position + Vector2(0, CELL_SIZE * 0.5 + 7), info["glyph"],
						HORIZONTAL_ALIGNMENT_CENTER, CELL_SIZE, 20, contrast_color(info["color"]))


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
