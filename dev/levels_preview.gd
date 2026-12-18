extends Node
## Temporary: the levels with the newest tiles, built and running.
## Run: godot --path . res://dev/levels_preview.tscn -- --shots <dir>

const LEVELS := ["gas_works", "drawbridge", "vault", "sentry_gun", "crumbling_ruins", "switchyard",
	"moat", "river_crossing", "sky_islands", "refinery"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for name: String in LEVELS:
		var level := LevelData.from_json(FileAccess.get_file_as_string("res://levels/%s.json" % name))
		var arena: Arena = load("res://game/arena/arena.tscn").instantiate()
		arena.scale = Vector2.ONE * 0.75
		add_child(arena)
		arena.build(level)
		arena.start_bridges()
		arena.start_spawners()
		arena.start_vents()
		# Press a button (if there is one) with a bomb, to see it work.
		for cell: Vector2i in arena._buttons:
			arena.place_bomb(cell, 1)
			break
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/level_%s.png" % [args[1], name])
		arena.queue_free()
		await get_tree().process_frame
	get_tree().quit()
