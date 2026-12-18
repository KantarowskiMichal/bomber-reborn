extends Node
## Temporary: the spawner's tile settings popup, as the level editor shows
## it, on a 1280x720 screen. Run: godot --path . res://dev/spawner_popup_preview.tscn
## (-- --shots <dir>: saves frames there and quits).

func _ready() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.gui_embed_subwindows = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var container := SubViewportContainer.new()
	container.add_child(view)
	add_child(container)
	var bg := ColorRect.new()
	bg.color = Color("0d1018")
	bg.size = Vector2(1280, 720)
	view.add_child(bg)
	var level := LevelData.new(5, 5)
	level.set_tile(Vector2i(1, 1), LevelData.Tile.BOMB_SPAWNER,
		{ "sequence": "open random 2 of U L R 1s; arm L random kick:3 throw 2-4 each 0.5s & arm R throw 0.5s; fire fuse 2 range 4 0.3s; wait 1-2s; close all 0.5s" })
	var popup := TileConfigPopup.new()
	view.add_child(popup)
	popup.edit(level, Vector2i(1, 1))
	popup.show_at(Vector2i(500, 300))
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "--shots":
		var sequence: SpawnerSequenceEditor = popup.find_child("SpawnerSequence", true, false)
		var shots := 0
		await get_tree().process_frame
		print("POPUP ", popup.visible, " ", popup.position, " ", popup.size)
		for step in [1, 2, 0]:
			sequence.select_step(step)
			popup.show_at(Vector2i(500, 300))
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			view.get_texture().get_image().save_png("%s/popup_%d.png" % [args[1], shots])
			shots += 1
		get_tree().quit()
