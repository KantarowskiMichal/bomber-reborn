extends Node
## Temporary: the spawner's sequence editor, and spawners armed in the new
## ways. Run: godot --path . res://dev/spawner_preview.tscn
## (with "-- --shots <dir>": saves frames there and quits instead).

const SEQUENCES := [
	"open all 0.5s; arm L kick 0.4s & arm R throw 0.4s & arm U random kick throw each 0.4s; fire 0.3s; wait 2s; close all 0.5s",
	"open L R 0.5s; arm random kick:3 throw 0.6s; fire 0.3s; wait 1.5s",
	"open all 0.5s; arm random kick throw none each 0.5s; fire random 1 of U D fuse 1.5 range 4 0.3s; wait 1s",
]


func _ready() -> void:
	get_window().size = Vector2i(1500, 900)
	var level := LevelData.new(15, 9)
	for x in 15:
		for y in 9:
			if x == 0 or y == 0 or x == 14 or y == 8:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)
	for i in SEQUENCES.size():
		level.set_tile(Vector2i(3 + i * 4, 4), LevelData.Tile.BOMB_SPAWNER, { "sequence": SEQUENCES[i] })
	var arena: Arena = load("res://game/arena/arena.tscn").instantiate()
	arena.scale = Vector2.ONE * 0.75
	add_child(arena)
	arena.build(level)
	arena.start_spawners()
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(760, 10)
	panel.custom_minimum_size = Vector2(700, 0)
	layer.add_child(panel)
	var editor := SpawnerSequenceEditor.new()
	panel.add_child(editor)
	editor.set_text("open random 2 of L R U 1s; arm L random kick:3 throw 2-4 each 0.5s & arm R throw 0.5s; fire fuse 2 range 4 0.3s; wait 1-2s")
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "--shots":
		for i in 6:
			await get_tree().create_timer(0.45).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/spawner_%02d.png" % [args[1], i])
		get_tree().quit()
