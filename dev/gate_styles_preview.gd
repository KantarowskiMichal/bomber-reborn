extends Node
## Temporary: the gate and button looks in a real arena - shut (top row),
## held open (middle, a player under the open shutter, bombs thrown over
## it), opening and shutting (bottom). Buttons to the right, in step.
## Run: godot --path . res://dev/gate_styles_preview.tscn
## (with "-- --shots <dir>": saves frames there and quits instead).

const W := 19
const H := 7
var arena: Arena


static func make_level() -> LevelData:
	var level := LevelData.new(W, H)
	for x in W:
		for y in H:
			if x == 0 or y == 0 or x == W - 1 or y == H - 1:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)
	for i in LevelData.GATE_STYLES.size():
		for row: Array in [[1, 3], [3, 1], [5, 2]]:
			level.set_tile(Vector2i(2 + i * 3, row[0]), LevelData.Tile.GATE,
				{ "channel": row[1], "style": LevelData.GATE_STYLES[i] })
	for i in LevelData.BUTTON_STYLES.size():
		for row: Array in [[1, 3], [3, 1], [5, 2]]:
			level.set_tile(Vector2i(14 + i, row[0]), LevelData.Tile.BUTTON,
				{ "channel": row[1], "style": LevelData.BUTTON_STYLES[i] })
	return level


func _ready() -> void:
	get_window().size = Vector2i(1300, 520)
	GameSettings.bomb_fuse_time = 1000.0
	GameSettings.bomb_throw_distance = 4
	arena = load("res://game/arena/arena.tscn").instantiate()
	add_child(arena)
	arena.build(make_level())
	for i in 3:
		arena.place_bomb(Vector2i(14 + i, 3), 1)
	var player: Player = load("res://game/player/player.tscn").instantiate()
	player.arena = arena
	add_child(player)
	player.spawn_at(Vector2i(8, 3))
	player.process_mode = Node.PROCESS_MODE_DISABLED
	arena.register_player(player)
	var args := OS.get_cmdline_user_args()
	var shots := args.size() >= 2 and args[0] == "--shots"
	var shot := 0
	while true:
		# Press the bottom row's buttons, then let go; throw a bomb over the
		# open shutter.
		for i in 3:
			arena.place_bomb(Vector2i(14 + i, 5), 1)
		arena.place_bomb(Vector2i(6, 3), 1)
		arena.throw_bomb(Vector2i(6, 3), Vector2i.RIGHT)
		for wait: float in [0.12, 0.25, 1.2]:
			await get_tree().create_timer(wait).timeout
			if shots:
				await _shot(args[1], shot)
				shot += 1
		for i in 3:
			arena.defuse_bomb(arena.bombs[Vector2i(14 + i, 5)])
		if arena.bombs.has(Vector2i(10, 3)):
			arena.defuse_bomb(arena.bombs[Vector2i(10, 3)])
		for wait: float in [0.12, 1.2]:
			await get_tree().create_timer(wait).timeout
			if shots:
				await _shot(args[1], shot)
				shot += 1
		if shots:
			get_tree().quit()
			return


func _shot(dir: String, i: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/styles_%02d.png" % [dir, i])
