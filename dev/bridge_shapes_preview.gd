extends Node
## Temporary: joined timed bridges (shutters, then hard light) in
## different shapes and sizes, each shape going in step (its own timing).
## Run: godot --path . res://dev/bridge_shapes_preview.tscn
## (with "-- --shots <dir>": saves frames there and quits instead).

## Each shape: rows - "-" a timed bridge going over left-right, "|" one
## going up-down, "=" left-right out of step with the rest, "o" void (each
## shape gets a rim of void round it).
const SHAPES := [
	["----", "oo--", "----"],
	["|o|", "|o|", "|||", "|||"],
	["---o", "----", "o---"],
	["o-o", "---", "o-o"],
	["--||", "--||"],
	["--=", "--=", "--="],
]
const SECTION_HEIGHT := 8
const STYLES := ["shutter", "light"]

var arena: Arena
var _width := 0
var _height := 0
var _view: SubViewport


func _ready() -> void:
	var gs := get_node("/root/GameSettings")
	gs.set("timed_bridge_up_time", 3.0)
	gs.set("timed_bridge_down_time", 2.0)
	_width = 2
	for shape: Array in SHAPES:
		_width += (shape[0] as String).length() + 3
	_width += 1
	_height = SECTION_HEIGHT * STYLES.size() + 2
	var level := LevelData.new(_width, _height)
	for x in _width:
		for y in _height:
			if x == 0 or y == 0 or x == _width - 1 or y == _height - 1:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)
	for section in STYLES.size():
		var left := 2
		for i in SHAPES.size():
			var shape: Array = SHAPES[i]
			var wide := (shape[0] as String).length() + 2
			var top := 1 + section * SECTION_HEIGHT + (SECTION_HEIGHT - shape.size() - 2) / 2
			for row in shape.size() + 2:
				for col in wide:
					var cell := Vector2i(left + col, top + row)
					var mark := "o"
					if row > 0 and row <= shape.size() and col > 0 and col < wide - 1:
						mark = (shape[row - 1] as String)[col - 1]
					if mark == "o":
						level.set_tile(cell, LevelData.Tile.HOLE)
					else:
						level.set_tile(cell, LevelData.Tile.TIMED_BRIDGE, { "style": STYLES[section],
							"vertical": mark == "|", "offset": i * 0.45 + (0.9 if mark == "=" else 0.0) })
			left += wide + 1
	arena = load("res://game/arena/arena.tscn").instantiate()
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "--shots":
		_view = SubViewport.new()
		_view.size = Vector2i(_width, _height) * Grid.TILE_SIZE
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_view)
		_view.add_child(arena)
	else:
		add_child(arena)
	arena.build(level)
	arena.start_bridges()
	if _view:
		_shots(args[1])


func _process(_delta: float) -> void:
	if not arena or _view:
		return
	var room := get_viewport().get_visible_rect().size
	var fit := minf(room.x / (_width * Grid.TILE_SIZE), room.y / (_height * Grid.TILE_SIZE))
	arena.scale = Vector2.ONE * fit
	arena.position = (room - Vector2(_width, _height) * Grid.TILE_SIZE * fit) * 0.5


func _shots(dir: String) -> void:
	for i in 40:
		await get_tree().create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		_view.get_texture().get_image().save_png("%s/shape_%02d.png" % [dir, i])
	get_tree().quit()
