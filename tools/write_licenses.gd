extends SceneTree
## Writes GODOT_COPYRIGHT.txt - the Godot license and the third-party
## notices (see Licenses) - into each folder given, for the desktop builds:
##
##   godot --headless -s tools/write_licenses.gd -- build/linux build/windows
##
## (The game shows the same on its About screen; the file is for those who
## look in the folder, as the Godot docs suggest.)

func _init() -> void:
	var folders := OS.get_cmdline_user_args()
	if folders.is_empty():
		printerr("Name the folders to write GODOT_COPYRIGHT.txt into.")
		quit(1)
		return
	var text := Licenses.plain_text()
	for folder in folders:
		var path := folder.path_join("GODOT_COPYRIGHT.txt")
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			printerr("Couldn't write %s (error %d)" % [path, FileAccess.get_open_error()])
			quit(1)
			return
		file.store_string(text)
		file.close()
		print("Wrote ", path)
	quit()
