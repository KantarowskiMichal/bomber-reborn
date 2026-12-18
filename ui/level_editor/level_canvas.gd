class_name LevelCanvas
extends Control
## Draws a LevelData as it looks in the game - every layer of each cell,
## with the game's own tile pictures (TileLooks) - and reports what the
## mouse does over it. It doesn't change the level
## itself: the editor listens to the signals and decides what to do.
##
## On top of the level it shows what the editor tells it to: a selection
## rectangle, a paste preview (cells drawn see-through where they'd go) and
## the cell under the mouse.
##
## Zooms to fit: cells shrink (down to MIN_CELL_SIZE) so the whole level fits
## in `fit_size` - the space the editor has for it. Only a level too big even
## then needs scrolling.

## A mouse button went down over `cell` (shift: with Shift held).
signal cell_pressed(cell: Vector2i, button: MouseButton, shift: bool)
## The mouse moved on to `cell` with `button` held.
signal cell_dragged(cell: Vector2i, button: MouseButton)
## `button` came up.
signal released(button: MouseButton)
## The mouse is over `cell` now (NO_CELL: it left the canvas).
signal hovered(cell: Vector2i)

const NO_CELL := Vector2i(-1, -1)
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
const SELECTION_COLOR := Color(1.0, 0.69, 0.35)
const HOVER_COLOR := Color(1, 1, 1, 0.5)
## How see-through the paste preview is.
const PREVIEW_ALPHA := 0.6

## Editor color and label for every tile type (configurable tiles also
## draw their settings: a pad its color and id, a power-up its icon).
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
	LevelData.Tile.TELEPORTER: { "color": Color(0.11, 0.13, 0.20), "label": "Teleporter" },
	LevelData.Tile.LAUNCHER: { "color": Color(0.85, 0.42, 0.12), "label": "Bomb Launcher", "glyph": "◉" },
	LevelData.Tile.PLAYER_LAUNCHER: { "color": Color(0.24, 0.86, 0.52), "label": "Player Launch Pad", "glyph": "⇑" },
	LevelData.Tile.POWERUP: { "color": Color(0.20, 0.50, 1.00), "label": "Power-up / Curse" },
	LevelData.Tile.SPEED_MIST: { "color": Color(0.60, 0.95, 1.00), "label": "Speed Mist (over)" },
	LevelData.Tile.POISON_MIST: { "color": Color(0.45, 0.85, 0.15), "label": "Poison Mist (over)" },
	LevelData.Tile.DAZE_MIST: { "color": Color(0.78, 0.45, 1.00), "label": "Daze Mist (over)" },
	LevelData.Tile.GAS_MIST: { "color": Color(0.85, 0.90, 0.25), "label": "Gas Mist (over)" },
	LevelData.Tile.STORM_MIST: { "color": Color(0.32, 0.36, 0.55), "label": "Storm Mist (over)" },
	LevelData.Tile.BRITTLE_BRIDGE: { "color": Color(0.60, 0.42, 0.24), "label": "Brittle Bridge" },
	LevelData.Tile.TIMED_BRIDGE: { "color": Color(0.24, 0.35, 0.50), "label": "Timed Bridge" },
	LevelData.Tile.BOMB_SPAWNER: { "color": Color(0.35, 0.37, 0.48), "label": "Bomb Spawner" },
	LevelData.Tile.GAS_VENT: { "color": Color(0.55, 0.6, 0.2), "label": "Gas Vent" },
	LevelData.Tile.BUTTON: { "color": Color(0.6, 0.62, 0.7), "label": "Button" },
	LevelData.Tile.GATE: { "color": Color(0.45, 0.47, 0.58), "label": "Gate" },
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

## The selected cells (no area: nothing selected).
var selection := Rect2i():
	set(value):
		selection = value
		queue_redraw()
## Paste preview: cells (LevelData.get_cell, row by row) of a `preview_size`
## block, drawn with its top-left at `preview_origin`. Empty: no preview.
var preview_cells: Array = []
var preview_size := Vector2i.ZERO
var preview_origin := Vector2i.ZERO:
	set(value):
		preview_origin = value
		queue_redraw()

## Where the tile pictures come from (set by the editor; without it, tiles
## are drawn as plain colors).
var looks: TileLooks:
	set(value):
		looks = value
		if looks:
			looks.updated.connect(queue_redraw)
		queue_redraw()

## Current size of a cell in pixels (see _update_size).
var cell_size := MAX_CELL_SIZE
## The cell under the mouse (NO_CELL if it's not over the canvas).
var hover_cell := NO_CELL
## The launcher id whose landing zone is shown (-1: none) - with its
## launchers ringed.
var shown_zone_id := -1:
	set(value):
		if value != shown_zone_id:
			shown_zone_id = value
			queue_redraw()

## Wires shown (buttons to what they switch): -1 none, 0 every channel,
## else just that channel.
var wire_channel := -1:
	set(value):
		if value != wire_channel:
			wire_channel = value
			queue_redraw()
## Being wired: from this cell to the mouse (NO_CELL: not wiring).
var wire_from := NO_CELL:
	set(value):
		wire_from = value
		queue_redraw()

var _held_button := MOUSE_BUTTON_NONE
var _last_cell := NO_CELL


func _ready() -> void:
	focus_mode = FOCUS_CLICK
	mouse_exited.connect(func() -> void:
		hover_cell = NO_CELL
		hovered.emit(NO_CELL)
		queue_redraw())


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


## Shows `cells` (a size.x x size.y block) as a paste preview; [] hides it.
func show_preview(cells: Array, size_in_cells: Vector2i) -> void:
	preview_cells = cells
	preview_size = size_in_cells
	queue_redraw()


func _update_size() -> void:
	if level:
		cell_size = fitting_cell_size(Vector2i(level.width, level.height), fit_size)
		custom_minimum_size = Vector2(level.width * cell_size + 1, level.height * cell_size + 1)


# =============================================================================
# DRAWING
# =============================================================================

func _draw() -> void:
	if not level:
		return
	for x in range(level.width):
		for y in range(level.height):
			var cell := Vector2i(x, y)
			draw_cell(_cell_rect(cell), level.get_cell(cell), cell_size >= MIN_GLYPH_CELL, 1.0, (x + y) % 2 == 1)
	if cell_size >= MIN_GLYPH_CELL:
		for x in range(level.width):
			for y in range(level.height):
				draw_rect(_cell_rect(Vector2i(x, y)), GRID_LINE_COLOR, false)
	else:
		# Small cells: a lighter grid every 5 cells instead of around each one.
		for x in range(0, level.width + 1, 5):
			draw_line(Vector2(x * cell_size, 0), Vector2(x * cell_size, level.height * cell_size), GRID_LINE_COLOR)
		for y in range(0, level.height + 1, 5):
			draw_line(Vector2(0, y * cell_size), Vector2(level.width * cell_size, y * cell_size), GRID_LINE_COLOR)
	_draw_launch_zone()
	_draw_wires()
	_draw_preview()
	if selection.has_area():
		var rect := Rect2(Vector2(selection.position * cell_size), Vector2(selection.size * cell_size))
		draw_rect(rect, Color(SELECTION_COLOR, 0.15))
		draw_rect(rect, SELECTION_COLOR, false, 2.0)
	if hover_cell != NO_CELL and preview_cells.is_empty() and level.is_in_bounds(hover_cell):
		draw_rect(_cell_rect(hover_cell), HOVER_COLOR, false, 1.5)


const ZONE_COLOR := Color(1.0, 0.55, 0.15)


## Launcher `shown_zone_id`'s landing zone: its cells tinted, outlined round
## the outside, a target mark in each - and its launchers ringed.
func _draw_launch_zone() -> void:
	if shown_zone_id < 0:
		return
	var cells := {}
	for cell in level.launch_zone_cells(shown_zone_id):
		cells[cell] = true
	for cell: Vector2i in cells:
		var rect := _cell_rect(cell)
		draw_rect(rect, Color(ZONE_COLOR, 0.3))
		var c := rect.get_center()
		var r := rect.size.x * 0.22
		draw_arc(c, r, 0.0, TAU, 16, Color(ZONE_COLOR, 0.85), maxf(cell_size * 0.05, 1.0), true)
		draw_circle(c, maxf(r * 0.25, 1.0), Color(ZONE_COLOR, 0.85))
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if cells.has(cell + side):
				continue
			var a := c + (Vector2(side) + Vector2(side.y, side.x)) * rect.size.x * 0.5
			var b := c + (Vector2(side) - Vector2(side.y, side.x)) * rect.size.x * 0.5
			draw_line(a, b, ZONE_COLOR, 2.0)
	for x in level.width:
		for y in level.height:
			var cell := Vector2i(x, y)
			var floor_tile := level.get_tile(cell, LevelData.Layer.FLOOR)
			var config := level.get_config(cell, LevelData.Layer.FLOOR)
			if (LevelData.is_launcher(floor_tile) and int(config.get("id", 1)) == shown_zone_id) \
					or (floor_tile == LevelData.Tile.GAS_VENT and int(config.get("zone", 0)) == shown_zone_id):
				var rect := _cell_rect(cell)
				draw_arc(rect.get_center(), rect.size.x * 0.62, 0.0, TAU, 32, ZONE_COLOR, 3.0, true)


## What in `cell` is on a wiring channel: { "channel", "layer", "button"
## (true: a button, false: wired to one) } - or {} for nothing (a tile
## not wired: channel 0).
static func wire_at(on: LevelData, cell: Vector2i) -> Dictionary:
	for layer: int in [LevelData.Layer.SOLID, LevelData.Layer.FLOOR]:
		var tile := on.get_tile(cell, layer)
		if tile == LevelData.Tile.BUTTON or LevelData.is_wireable(tile):
			var channel := int(on.get_config(cell, layer).get("channel", 0))
			if channel > 0:
				return { "channel": channel, "layer": layer, "button": tile == LevelData.Tile.BUTTON }
	return {}


## Wires (wire_channel's, or all): a line from each wired tile to the
## nearest button on its channel - and the line being dragged out.
func _draw_wires() -> void:
	if wire_channel < 0 and wire_from == NO_CELL:
		return
	var buttons := {}  # channel -> [cell]
	var wired: Array[Array] = []  # [cell, channel]
	for x in level.width:
		for y in level.height:
			var cell := Vector2i(x, y)
			var wire := wire_at(level, cell)
			if wire.is_empty() or (wire_channel > 0 and wire["channel"] != wire_channel):
				continue
			if wire_channel < 0:
				continue
			if wire["button"]:
				if not buttons.has(wire["channel"]):
					buttons[wire["channel"]] = []
				buttons[wire["channel"]].append(cell)
			else:
				wired.append([cell, wire["channel"]])
	var width := maxf(cell_size * 0.08, 1.5)
	for entry: Array in wired:
		var cell: Vector2i = entry[0]
		var color := WireColors.of(entry[1])
		var nearest := NO_CELL
		for button: Vector2i in buttons.get(entry[1], []):
			if nearest == NO_CELL or (button - cell).length_squared() < (nearest - cell).length_squared():
				nearest = button
		if nearest != NO_CELL:
			_draw_wire(_cell_rect(nearest).get_center(), _cell_rect(cell).get_center(), color, width)
		_draw_wire_end(_cell_rect(cell), color, entry[1])
	for channel: int in buttons:
		for button: Vector2i in buttons[channel]:
			_draw_wire_end(_cell_rect(button), WireColors.of(channel), channel)
	if wire_from != NO_CELL and level.is_in_bounds(hover_cell):
		var from := wire_at(level, wire_from)
		var color := WireColors.of(from["channel"]) if not from.is_empty() else Color.WHITE
		_draw_wire(_cell_rect(wire_from).get_center(), _cell_rect(hover_cell).get_center(), color, width)
		draw_rect(_cell_rect(hover_cell).grow(-1), color, false, 2.0)


## A wire: a dark-edged line, a little bowed so lines along a row part.
func _draw_wire(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var bow := (b - a).orthogonal() * 0.12
	var points := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		points.append(a.lerp(b, t) + bow * 4.0 * t * (1.0 - t))
	draw_polyline(points, Color(0, 0, 0, 0.55), width + 2.0, true)
	draw_polyline(points, color, width, true)


## Where a wire ends: a ring round the tile and its channel number.
func _draw_wire_end(rect: Rect2, color: Color, channel: int) -> void:
	draw_rect(rect.grow(-1), color, false, 2.0)
	if cell_size < MIN_GLYPH_CELL:
		return
	var badge := Rect2(rect.position, rect.size * 0.42)
	draw_circle(badge.get_center(), badge.size.x * 0.5, Color(0.05, 0.06, 0.1, 0.9))
	draw_arc(badge.get_center(), badge.size.x * 0.5, 0.0, TAU, 16, color, 1.5, true)
	_draw_glyph(badge, str(channel), Color.WHITE, 0.62)


func _draw_preview() -> void:
	if preview_cells.is_empty():
		return
	for y in preview_size.y:
		for x in preview_size.x:
			var cell := preview_origin + Vector2i(x, y)
			if level.is_in_bounds(cell):
				draw_cell(_cell_rect(cell), preview_cells[y * preview_size.x + x],
					cell_size >= MIN_GLYPH_CELL, PREVIEW_ALPHA)
	var rect := Rect2(Vector2(preview_origin * cell_size), Vector2(preview_size * cell_size))
	draw_rect(rect, Color(SELECTION_COLOR, 0.9), false, 2.0)


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(cell.x * cell_size, cell.y * cell_size, cell_size, cell_size)


## Draws a cell's layers (LevelData.get_cell) into `rect`, bottom up: the
## arena floor, the floor tile, what stands on it (a little smaller if
## there's a floor tile to show round it), then the mist over both.
## Teleporter pads also show their id, spawns their number. `on`: drawn on
## another control instead (the editor's palette swatches).
func draw_cell(rect: Rect2, cell: Array, glyphs := true, alpha := 1.0, alt_floor := false,
		on: CanvasItem = null) -> void:
	var t: CanvasItem = on if on else self
	var floor_tint := ArenaFloor.ALT_TILE_TINT if alt_floor else Color.WHITE
	t.draw_texture_rect(TileLooks.FLOOR_TEXTURE, rect, false, Color(floor_tint, alpha))
	if cell.size() > LevelData.PAINT_INDEX:
		FloorPaint.draw(t, rect, cell[LevelData.PAINT_INDEX], alpha)
	var floor_tile: int = cell[LevelData.Layer.FLOOR][0]
	var solid: int = cell[LevelData.Layer.SOLID][0]
	var mist: int = cell[LevelData.Layer.EFFECT][0]
	_draw_tile(rect, floor_tile, cell[LevelData.Layer.FLOOR][1], alpha, t)
	if solid != LevelData.Tile.EMPTY:
		var inset := rect.size.x * SOLID_ON_FLOOR_INSET if floor_tile != LevelData.Tile.EMPTY else 0.0
		_draw_tile(rect.grow(-inset), solid, cell[LevelData.Layer.SOLID][1], alpha, t)
	if mist != LevelData.Tile.EMPTY:
		_draw_tile(rect, mist, {}, alpha, t)
		# Hatched over too, so the mist reads as over the tiles, not a tile.
		var color: Color = info(mist)["color"]
		var size := rect.size.x
		for offset in range(-int(size), int(size), MIST_HATCH * 2):
			var from := Vector2(maxf(offset, 0.0), maxf(-offset, 0.0))
			var to := Vector2(minf(offset + size, size), minf(size - offset, size))
			t.draw_line(rect.position + from, rect.position + to, Color(color, MIST_ALPHA * 0.6 * alpha), 1.0)
	if not glyphs:
		return
	if floor_tile == LevelData.Tile.TELEPORTER:
		# Its id on a badge in the corner, readable over the swirl.
		var config: Dictionary = cell[LevelData.Layer.FLOOR][1]
		var badge := Rect2(rect.position + rect.size * 0.52, rect.size * 0.46)
		t.draw_circle(badge.get_center(), badge.size.x * 0.5, Color(0.05, 0.06, 0.1, 0.9 * alpha))
		t.draw_arc(badge.get_center(), badge.size.x * 0.5, 0.0, TAU, 16, Color(Color(config.get("color", "ffffff")), alpha), 1.5, true)
		_draw_glyph(badge, str(config.get("id", 1)), Color(1, 1, 1, alpha), 0.62, false, t)
	elif LevelData.is_launcher(floor_tile):
		# Its id, which its landing zone goes by.
		var config: Dictionary = cell[LevelData.Layer.FLOOR][1]
		var badge := Rect2(rect.position + rect.size * 0.52, rect.size * 0.46)
		t.draw_circle(badge.get_center(), badge.size.x * 0.5, Color(0.05, 0.06, 0.1, 0.9 * alpha))
		t.draw_arc(badge.get_center(), badge.size.x * 0.5, 0.0, TAU, 16, Color(ZONE_COLOR, alpha), 1.5, true)
		_draw_glyph(badge, str(config.get("id", 1)), Color(1, 1, 1, alpha), 0.62, false, t)
	elif LevelData.is_bridge(floor_tile) and cell[LevelData.Layer.FLOOR][1].get("custom", false):
		# Its own timing (not the match's): a mark in the corner.
		var badge := Rect2(rect.position + rect.size * 0.6, rect.size * 0.36)
		t.draw_circle(badge.get_center(), badge.size.x * 0.5, Color(0.05, 0.06, 0.1, 0.9 * alpha))
		t.draw_arc(badge.get_center(), badge.size.x * 0.5, 0.0, TAU, 16, Color(1.0, 0.62, 0.27, alpha), 1.5, true)
		_draw_glyph(badge, "*", Color(1, 1, 1, alpha), 0.9, false, t)
	elif LevelData.is_spawn(floor_tile):
		var color: Color = info(floor_tile)["color"]
		t.draw_circle(rect.get_center(), rect.size.x * 0.34, Color(color, 0.85 * alpha))
		_draw_glyph(rect, info(floor_tile)["glyph"], Color(contrast_color(color), alpha), 0.5, false, t)


## One tile: its game picture, or (with no picture) its editor color.
func _draw_tile(rect: Rect2, tile: int, config: Dictionary, alpha: float, t: CanvasItem = null) -> void:
	if t == null:
		t = self
	if tile == LevelData.Tile.EMPTY or LevelData.is_spawn(tile):
		return
	var texture := looks.texture_for(tile, config) if looks else null
	if texture:
		t.draw_texture_rect(texture, rect, false, Color(1, 1, 1, alpha))
	else:
		t.draw_rect(rect, Color(info(tile)["color"], alpha))


## Text centered in the cell (outlined: readable on any tile).
func _draw_glyph(rect: Rect2, text: String, color: Color, scale: float, outlined := false,
		t: CanvasItem = null) -> void:
	if t == null:
		t = self
	var font := ThemeDB.fallback_font
	var font_size := maxi(roundi(rect.size.x * scale), 6)
	var at := rect.position + Vector2(0, rect.size.y * 0.5 + font_size * 0.35)
	if outlined:
		t.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size,
			maxi(font_size / 5, 2), Color(0, 0, 0, color.a * 0.85))
	t.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)


## A tile's editor color and label.
static func info(tile: int) -> Dictionary:
	return TILE_INFO.get(tile, { "color": Color.MAGENTA, "label": "?" })


# =============================================================================
# INPUT
# =============================================================================

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			return
		var cell := cell_at(button.position)
		if button.pressed:
			_held_button = button.button_index
			_last_cell = cell
			cell_pressed.emit(cell, button.button_index, button.shift_pressed)
		elif button.button_index == _held_button:
			_held_button = MOUSE_BUTTON_NONE
			released.emit(button.button_index)
		accept_event()
	elif event is InputEventMouseMotion:
		var cell := cell_at((event as InputEventMouseMotion).position)
		if cell != hover_cell:
			hover_cell = cell
			hovered.emit(cell)
			queue_redraw()
		if _held_button != MOUSE_BUTTON_NONE and cell != _last_cell:
			_last_cell = cell
			cell_dragged.emit(cell, _held_button)
