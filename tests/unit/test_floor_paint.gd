extends TestCase
## Painted floor (LevelData.paints, FloorPaint): plain floor painted in the
## level editor - a color, a pattern, an icon - that plays like any floor.

const EditorScene := preload("res://ui/level_editor/level_editor.tscn")
const ArenaScene := preload("res://game/arena/arena.tscn")

const HAZARD := { "color": "f2c12e", "pattern": "stripes", "pattern_color": "141414" }


# --- The paint ------------------------------------------------------------------------

func test_a_paint_keeps_only_what_it_understands() -> void:
	assert_eq(FloorPaint.normalized(HAZARD), HAZARD)
	assert_eq(FloorPaint.normalized({ "pattern": "nonsense", "icon": "shape:nope", "color": "not a color" }), {},
		"nothing left to show: no paint")
	assert_eq(FloorPaint.normalized({ "icon": "pickup:KICK", "icon_color": "ff0000" }),
		{ "icon": "pickup:KICK", "icon_color": "ff0000" }, "an icon alone, on the usual floor")
	assert_true(FloorPaint.is_icon("digit:7"))
	assert_false(FloorPaint.is_icon("digit:0"))


func test_every_pickup_is_an_icon() -> void:
	var ids: Array = FloorPaint.icons().map(func(entry: Array) -> String: return entry[0])
	for type: int in Powerup.INFO:
		assert_has(ids, "pickup:" + Powerup.Type.keys()[type])


## A curse's picture is red, a blessing's gold: painted, they're the color picked.
func test_pickup_icons_take_the_color_picked() -> void:
	for type: int in [Powerup.Type.CURSE_SPEED, Powerup.Type.BLESS_GHOST, Powerup.Type.ITEM_LASER, Powerup.Type.KICK]:
		var image := FloorPaint._neutral(Powerup.INFO[type]["icon"]).get_image()
		var brightest := Color.BLACK
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y)
				if pixel.a > 0.99 and pixel.v > brightest.v:
					brightest = pixel
		assert_true(brightest.r > 0.97 and brightest.g > 0.97 and brightest.b > 0.97,
			"%s: white to tint, got %s" % [Powerup.INFO[type]["name"], brightest])


func test_painted_arrows_turn_with_a_block() -> void:
	var paint := { "icon": "shape:arrow_up", "color": "ff0000" }
	assert_eq(FloorPaint.rotated(paint, 1)["icon"], "shape:arrow_right")
	assert_eq(FloorPaint.rotated(paint, -1)["icon"], "shape:arrow_left")
	assert_eq(FloorPaint.rotated(HAZARD, 1), HAZARD, "the rest looks the same turned")


## Every pattern and icon, drawn for real (a script error fails the test run).
func test_every_pattern_and_icon_draws() -> void:
	var canvas := Control.new()
	canvas.size = Vector2(800, 200)
	var drawn := [0]
	canvas.draw.connect(func() -> void:
		var x := 0.0
		for pattern: String in FloorPaint.PATTERNS:
			FloorPaint.draw(canvas, Rect2(x, 0, 32, 32), { "color": "336699", "pattern": pattern })
			x += 34.0
		x = 0.0
		for entry: Array in FloorPaint.icons():
			FloorPaint.draw(canvas, Rect2(fmod(x, 760.0), 40.0 + floorf(x / 760.0) * 34.0, 32, 32),
				{ "icon": entry[0], "icon_color": "ffcc00" }, 0.6)
			x += 34.0
		drawn[0] += 1)
	add_temp(canvas)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(drawn[0] > 0, "drew")


# --- In a level ---------------------------------------------------------------------------

func test_only_plain_floor_can_be_painted() -> void:
	var level := LevelData.new(5, 5)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.ICE)
	level.set_tile(Vector2i(2, 2), LevelData.Tile.SPAWN_1)
	level.set_tile(Vector2i(3, 3), LevelData.Tile.SOFT_BLOCK)
	assert_true(level.set_paint(Vector2i(0, 0), HAZARD))
	assert_false(level.set_paint(Vector2i(1, 1), HAZARD), "ice: a special floor tile")
	assert_true(level.set_paint(Vector2i(2, 2), HAZARD), "a spawn is plain floor")
	assert_true(level.set_paint(Vector2i(3, 3), HAZARD), "under a crate: shows once it's broken")
	assert_eq(level.get_paint(Vector2i(0, 0)), HAZARD)


func test_a_floor_tile_or_clearing_the_cell_takes_the_paint_off() -> void:
	var level := LevelData.new(5, 5)
	level.set_paint(Vector2i(1, 1), HAZARD)
	level.set_paint(Vector2i(2, 2), HAZARD)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.STICKY)
	assert_true(level.get_paint(Vector2i(1, 1)).is_empty())
	level.set_tile(Vector2i(2, 2), LevelData.Tile.EMPTY)
	assert_true(level.get_paint(Vector2i(2, 2)).is_empty())


func test_paint_is_saved_resized_and_copied() -> void:
	var level := LevelData.new(6, 6)
	level.set_paint(Vector2i(1, 2), HAZARD)
	level.set_paint(Vector2i(5, 5), { "icon": "shape:star" })
	var loaded := LevelData.from_json(level.to_json())
	assert_eq(loaded.get_paint(Vector2i(1, 2)), HAZARD, "saved and loaded")
	var smaller := level.resized(4, 4)
	assert_eq(smaller.get_paint(Vector2i(1, 2)), HAZARD)
	assert_false(smaller.paints.has(Vector2i(5, 5)), "cut off")
	level.set_cell(Vector2i(3, 3), level.get_cell(Vector2i(1, 2)))
	assert_eq(level.get_paint(Vector2i(3, 3)), HAZARD, "copied with its cell")
	assert_false(LevelData.new(3, 3).to_dict().has("paint"), "only written when there's some")


func test_the_arena_floor_shows_the_paint_and_plays_like_floor() -> void:
	var level := level_from_rows(["#####", "#...#", "#####"])
	level.set_paint(Vector2i(2, 1), HAZARD)
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	assert_eq(arena.get_node("Floor")._paints, { Vector2i(2, 1): HAZARD })
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.EMPTY, "plain floor")
	assert_true(arena.is_tile_walkable(Vector2i(2, 1)))


# --- In the editor ------------------------------------------------------------------------

var editor: Control
var level: LevelData


func _open() -> void:
	editor = add_temp(EditorScene.instantiate())
	await get_tree().process_frame
	editor._set_level(LevelData.new(9, 7))
	level = editor._level


func _click(cell: Vector2i, button := MOUSE_BUTTON_LEFT) -> void:
	editor._on_cell_pressed(cell, button, false)
	editor._on_released(button)


func test_the_paint_brush_paints_plain_floor() -> void:
	await _open()
	editor._paint_brush = HAZARD.duplicate()
	editor._select_brush(editor.PAINT_BRUSH, {})
	_click(Vector2i(2, 2))
	assert_eq(level.get_paint(Vector2i(2, 2)), HAZARD)
	level.set_tile(Vector2i(4, 4), LevelData.Tile.ICE)
	_click(Vector2i(4, 4))
	assert_true(level.get_paint(Vector2i(4, 4)).is_empty(), "not on ice")
	assert_true(editor._status.text.contains("plain floor"), "and says why")
	editor.undo()  # (the click on the ice)
	editor.undo()
	assert_true(editor._level.get_paint(Vector2i(2, 2)).is_empty(), "undone")


func _swatch(key: String, value: String) -> PaletteSwatch:
	for swatch: PaletteSwatch in editor._paint_controls[key]:
		if swatch.get_meta(&"paint_value") == value:
			return swatch
	return null


func test_the_paint_page_makes_the_brush() -> void:
	await _open()
	_swatch("pattern_swatches", "checker").pressed.emit()
	assert_eq(editor._brush_tile, editor.PAINT_BRUSH, "picking one takes the paint brush up")
	_swatch("icon_swatches", "pickup:RADAR").pressed.emit()
	_swatch("color_chips", "").pressed.emit()
	_swatch("icon_color_chips", "e63946").pressed.emit()
	assert_eq(editor._paint_brush["pattern"], "checker")
	assert_eq(editor._paint_brush["icon"], "pickup:RADAR")
	assert_eq(editor._paint_brush["icon_color"], "e63946")
	assert_false(editor._paint_brush.has("color"), "the usual floor under them")
	assert_true(_swatch("icon_swatches", "pickup:RADAR").button_pressed, "shown picked")
	assert_true(editor.brush_description().contains("Checker"), editor.brush_description())


func test_searching_the_icons() -> void:
	await _open()
	var search: LineEdit = editor._paint_controls["icon_search"]
	search.text_changed.emit("arrow")
	var shown: Array = (editor._paint_controls["icon_swatches"] as Array).filter(
		func(swatch: PaletteSwatch) -> bool: return swatch.visible)
	assert_eq(shown.size(), 4, "the four arrows")


func test_a_custom_color_stays_on_the_screen() -> void:
	await _open()
	var custom: Control = editor._paint_controls["icon_color_custom"]
	editor._open_color_popup("icon_color", custom)
	await get_tree().process_frame
	var popup: PopupPanel = editor._color_popup
	assert_true(popup.visible)
	var screen := Rect2i(Vector2i.ZERO, Vector2i(editor.get_viewport().get_visible_rect().size))
	assert_true(screen.encloses(Rect2i(popup.position, popup.size)), "%s in %s" % [Rect2i(popup.position, popup.size), screen])
	(editor._paint_controls["picker"] as ColorPicker).color_changed.emit(Color("123456"))
	assert_eq(editor._paint_brush["icon_color"], "123456")
	popup.hide()


func test_removing_and_picking_up_paint() -> void:
	await _open()
	level.set_paint(Vector2i(1, 1), HAZARD)
	level.set_paint(Vector2i(2, 1), HAZARD)
	level.set_tile(Vector2i(2, 1), LevelData.Tile.SOFT_BLOCK)
	editor._select_brush(editor.PAINT_BRUSH, {})
	editor._paint_brush = {}
	_click(Vector2i(1, 1), MOUSE_BUTTON_RIGHT)
	assert_eq(editor._paint_brush, HAZARD, "right-click picks it up")
	_click(Vector2i(2, 1), MOUSE_BUTTON_MIDDLE)
	assert_eq(level.get_tile(Vector2i(2, 1)), LevelData.Tile.EMPTY, "the crate first")
	assert_eq(level.get_paint(Vector2i(2, 1)), HAZARD)
	_click(Vector2i(2, 1), MOUSE_BUTTON_MIDDLE)
	assert_true(level.get_paint(Vector2i(2, 1)).is_empty(), "then the paint")
	editor._select_brush(editor.PAINT_ERASER, {})
	_click(Vector2i(1, 1))
	assert_true(level.get_paint(Vector2i(1, 1)).is_empty(), "the paint eraser")


func test_a_painted_block_can_be_turned() -> void:
	await _open()
	level.set_paint(Vector2i(1, 1), { "icon": "shape:arrow_up" })
	var block: Dictionary = editor._read_block(Rect2i(1, 1, 2, 1))
	var turned: Dictionary = editor.rotated_block(block, 1)
	assert_eq(turned["cells"][0][LevelData.PAINT_INDEX]["icon"], "shape:arrow_right")
