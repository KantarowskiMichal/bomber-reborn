extends Node
## Temporary: the editor's wire brush, wires and the new tiles' settings.
## Run: godot --path . res://dev/wiring_editor_preview.tscn
## (with "-- --shots <dir>": saves shots there and quits instead).

const WiringPreview := preload("res://dev/wiring_preview.gd")


func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	get_viewport().gui_embed_subwindows = true
	var editor: Control = load("res://ui/level_editor/level_editor.tscn").instantiate()
	add_child(editor)
	await get_tree().process_frame
	var level := WiringPreview.make_level()
	level.set_launch_zones(Vector2i(8, 3), [2])
	level.set_launch_zones(Vector2i(9, 3), [2])
	level.set_config(Vector2i(7, 2), LevelData.Layer.FLOOR, { "zone": 2 })
	editor._set_level(level)
	var args := OS.get_cmdline_user_args()
	var shots := args.size() >= 2 and args[0] == "--shots"
	editor._select_brush(editor.WIRE_BRUSH, {})
	editor._canvas.wire_from = Vector2i(2, 5)
	editor._canvas.hover_cell = Vector2i(7, 4)
	await _shot(shots, args, "editor_wires")
	editor._canvas.wire_from = LevelCanvas.NO_CELL
	editor._select_brush(LevelData.Tile.ICE, {})
	for cell: Vector2i in [Vector2i(7, 2), Vector2i(2, 7), Vector2i(12, 2), Vector2i(4, 5)]:
		editor.configure(cell)
		for i in 3:
			await get_tree().process_frame
		editor._config_popup.show_at(Vector2i(editor._canvas.get_global_rect().position) + cell * editor._canvas.cell_size)
		await _shot(shots, args, "editor_popup_%d_%d" % [cell.x, cell.y])
		editor._config_popup.hide()
	if shots:
		get_tree().quit()


func _shot(shots: bool, args: Array, name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	if shots:
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[1], name])
