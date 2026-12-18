extends Node
## Temporary: shows the bridge styles (BridgeLooks) joined up in groups,
## going through their cycles over and over.
## Run: godot --path . res://dev/bridge_looks_preview.tscn
## (with "-- --shots <dir>": saves a few frames there and quits instead).

const WIDTH := 22
const HEIGHT := 12
const BRITTLE := LevelData.Tile.BRITTLE_BRIDGE
const TIMED := LevelData.Tile.TIMED_BRIDGE

var arena: Arena
var _brittle_cells: Array[Vector2i] = []
var _crack_clock := 0.0
var _rng := RandomNumberGenerator.new()
var _shooting := false
var _view: SubViewport


func _ready() -> void:
	var gs := get_node("/root/GameSettings")
	gs.set("brittle_bridge_delay", 1.0)
	gs.set("brittle_bridge_regrows", true)
	gs.set("brittle_bridge_regrow_time", 3.5)
	gs.set("timed_bridge_up_time", 3.0)
	gs.set("timed_bridge_down_time", 2.0)
	get_window().size = Vector2i(1500, 820)
	var level := LevelData.new(WIDTH, HEIGHT)
	for x in WIDTH:
		for y in HEIGHT:
			if x == 0 or y == 0 or x == WIDTH - 1 or y == HEIGHT - 1:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)
	var labels := []
	# Brittle: 3x2 groups crossing left-right.
	for group: Array in [[2, "slab", "Stone slab"], [7, "glass", "Glass pane"], [12, "hover", "Hover pad"]]:
		labels.append([group[2], Vector2(group[0], 1)])
		for dx in 3:
			level.set_tile(Vector2i(group[0] + dx, 2), LevelData.Tile.HOLE)
			level.set_tile(Vector2i(group[0] + dx, 5), LevelData.Tile.HOLE)
			for y in [3, 4]:
				var cell := Vector2i(group[0] + dx, y)
				level.set_tile(cell, BRITTLE, { "style": group[1] })
				_brittle_cells.append(cell)
	# Timed: in step (joined) and out of step (one after another), and one
	# crossing up-down.
	for group: Array in [[2, "shutter", true, "Shutter: in step"], [7, "shutter", false, "Shutter: offsets"],
			[12, "light", true, "Hard light: in step"]]:
		labels.append([group[3], Vector2(group[0], 6)])
		for dx in 3:
			level.set_tile(Vector2i(group[0] + dx, 7), LevelData.Tile.HOLE)
			level.set_tile(Vector2i(group[0] + dx, 10), LevelData.Tile.HOLE)
			for y in [8, 9]:
				var offset: float = 0.0 if group[2] else dx * 0.6 + (y - 8) * 0.3
				level.set_tile(Vector2i(group[0] + dx, y), TIMED, { "style": group[1], "offset": offset })
	labels.append(["Light: up-down, offsets", Vector2(16, 1)])
	for y in range(2, 10):
		level.set_tile(Vector2i(17, y), LevelData.Tile.HOLE)
		level.set_tile(Vector2i(20, y), LevelData.Tile.HOLE)
		for x in [18, 19]:
			if y >= 3 and y <= 8:
				level.set_tile(Vector2i(x, y), TIMED, { "style": "light", "offset": 0.0 if y < 6 else 1.2 })
			else:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HOLE)
	level.set_tile(Vector2i(18, 2), LevelData.Tile.EMPTY)
	level.set_tile(Vector2i(19, 2), LevelData.Tile.EMPTY)
	level.set_tile(Vector2i(18, 9), LevelData.Tile.EMPTY)
	level.set_tile(Vector2i(19, 9), LevelData.Tile.EMPTY)
	arena = load("res://game/arena/arena.tscn").instantiate()
	var args := OS.get_cmdline_user_args()
	_shooting = args.size() >= 2 and args[0] == "--shots"
	if _shooting:
		_view = SubViewport.new()
		_view.size = Vector2i(WIDTH, HEIGHT) * Grid.TILE_SIZE
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_view)
		_view.add_child(arena)
	else:
		add_child(arena)
	arena.build(level)
	for label: Array in labels:
		arena.add_child(_label(label[0], label[1]))
	arena.start_bridges()
	if _shooting:
		_shots(args[1])


func _label(text: String, cell: Vector2) -> Label:
	var label := Label.new()
	label.text = text
	label.position = cell * Grid.TILE_SIZE + Vector2(4, 14)
	label.z_index = 10
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	return label


## Brittle bridges: one stepped on (as if) now and then, in each group.
func _process(delta: float) -> void:
	if not arena:
		return
	if _shooting:
		_crack_bridges(delta)
		return
	var room := get_viewport().get_visible_rect().size
	var fit := minf(room.x / (WIDTH * Grid.TILE_SIZE), room.y / (HEIGHT * Grid.TILE_SIZE))
	arena.scale = Vector2.ONE * fit
	arena.position = (room - Vector2(WIDTH, HEIGHT) * Grid.TILE_SIZE * fit) * 0.5
	_crack_bridges(delta)


func _crack_bridges(delta: float) -> void:
	_crack_clock += delta
	if _crack_clock < 0.9:
		return
	_crack_clock = 0.0
	for group in 3:
		var cells := _brittle_cells.slice(group * 6, group * 6 + 6).filter(func(cell: Vector2i) -> bool:
			return arena._bridges[cell]["up"] and not arena._bridges[cell]["cracking"])
		if cells.size() > 2:
			arena._crack_bridge(cells[_rng.randi() % cells.size()], 1.0)


func _shots(dir: String) -> void:
	# "--shots <dir> fold": the in-step hard light going (3 s in) and coming
	# back (5 s in), close together.
	var fold := OS.get_cmdline_user_args().has("fold")
	for i in 30:
		var wait := 0.2
		if fold:
			wait = 2.95 if i == 0 else (1.75 if i == 15 else 0.045)
		await get_tree().create_timer(wait).timeout
		await RenderingServer.frame_post_draw
		_view.get_texture().get_image().save_png("%s/frame_%02d.png" % [dir, i])
	get_tree().quit()
