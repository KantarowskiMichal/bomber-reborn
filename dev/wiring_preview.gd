extends Node
## Temporary: gas vents, buttons, gates and switched-off tiles in a real
## arena. Run: godot --path . res://dev/wiring_preview.tscn
## (with "-- --shots <dir>": saves frames there and quits instead).


static func make_level() -> LevelData:
	var level := LevelData.new(16, 9)
	for x in 16:
		for y in 9:
			if x == 0 or y == 0 or x == 15 or y == 8:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)
	# Channel 1: a bomb lies on its button - the gate's open.
	level.set_tile(Vector2i(2, 2), LevelData.Tile.BUTTON, { "channel": 1 })
	level.set_tile(Vector2i(4, 1), LevelData.Tile.HARD_BLOCK)
	level.set_tile(Vector2i(4, 2), LevelData.Tile.GATE, { "channel": 1 })
	level.set_tile(Vector2i(4, 3), LevelData.Tile.HARD_BLOCK)
	# Channel 2: nobody on its button - gate shut, the vent, belt, pads
	# and launcher switched off.
	level.set_tile(Vector2i(2, 5), LevelData.Tile.BUTTON, { "channel": 2, "mode": "toggle" })
	level.set_tile(Vector2i(4, 4), LevelData.Tile.HARD_BLOCK)
	level.set_tile(Vector2i(4, 5), LevelData.Tile.GATE, { "channel": 2 })
	level.set_tile(Vector2i(4, 6), LevelData.Tile.HARD_BLOCK)
	level.set_tile(Vector2i(7, 6), LevelData.Tile.GAS_VENT, { "channel": 2 })
	for x in range(10, 14):
		level.set_tile(Vector2i(x, 6), LevelData.Tile.CONVEYOR_RIGHT, { "channel": 2 })
	level.set_tile(Vector2i(10, 4), LevelData.Tile.TELEPORTER, { "channel": 2 })
	level.set_tile(Vector2i(13, 4), LevelData.Tile.TELEPORTER)
	level.set_tile(Vector2i(12, 2), LevelData.Tile.LAUNCHER, { "channel": 2 })
	level.set_tile(Vector2i(13, 2), LevelData.Tile.LAUNCHER)
	# Channel 3: a timer button, let go - counting down.
	level.set_tile(Vector2i(2, 7), LevelData.Tile.BUTTON, { "channel": 3, "mode": "timer", "time": 4.0 })
	# A vent on its own, puffing a tile at a time.
	level.set_tile(Vector2i(7, 2), LevelData.Tile.GAS_VENT, { "radius": 1.5, "interval": 0.35 })
	return level


func _ready() -> void:
	get_window().size = Vector2i(1200, 700)
	GameSettings.gas_mist_regrow = 0.0
	var arena: Arena = load("res://game/arena/arena.tscn").instantiate()
	add_child(arena)
	arena.build(make_level())
	arena.start_bridges()
	arena.start_spawners()
	arena.start_vents()
	GameSettings.item_gas_vent_time = 6.0
	arena.place_item_vent(Vector2i(10, 2), Color(0.3, 0.6, 1.0))
	arena.place_bomb(Vector2i(2, 2), 1)
	arena.place_bomb(Vector2i(2, 7), 1)
	await get_tree().create_timer(0.2).timeout
	arena.defuse_bomb(arena.bombs[Vector2i(2, 7)])
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "--shots":
		for i in 4:
			await get_tree().create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/wiring_%02d.png" % [args[1], i])
		get_tree().quit()
