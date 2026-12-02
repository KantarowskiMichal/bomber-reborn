class_name LevelLibrary
## Finds, names and manages level files on disk.
##
## Preset levels ship with the game in res://levels (read-only once exported).
## Player-made levels live in user://levels. On Linux user:// is
## ~/.local/share/godot/app_userdata/BomberReborn/.

const USER_LEVELS_DIR := "user://levels"

## Built-in levels, shown in the match setup, level browser and editor.
const PRESETS: Array[Dictionary] = [
	{ "name": "Classic", "path": "res://levels/classic.json" },
	{ "name": "Open Arena", "path": "res://levels/open_arena.json" },
	{ "name": "Ice Rink", "path": "res://levels/ice_rink.json" },
]


static func ensure_user_dir(dir_path: String = USER_LEVELS_DIR) -> void:
	DirAccess.make_dir_recursive_absolute(dir_path)


## Returns [{ "name": String, "path": String }] for every .json file in dir_path,
## sorted by name.
static func list_user_levels(dir_path: String = USER_LEVELS_DIR) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return result
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.get_extension() == "json":
			result.append({
				"name": file_name.get_basename(),
				"path": dir_path.path_join(file_name),
			})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["name"] < b["name"]
	)
	return result


## Turns user input into a safe file stem ("My Level " -> "My_Level").
static func sanitize_name(level_name: String) -> String:
	return level_name.strip_edges().replace(" ", "_").validate_filename()


## Path a user level with this name is saved to.
static func user_level_path(level_name: String, dir_path: String = USER_LEVELS_DIR) -> String:
	return dir_path.path_join(sanitize_name(level_name) + ".json")


## Human-readable level name for a path. "" means a procedurally generated arena.
static func display_name(path: String) -> String:
	if path == "":
		return "Procedural"
	for preset in PRESETS:
		if preset["path"] == path:
			return preset["name"]
	return path.get_file().get_basename()


static func is_user_level(path: String) -> bool:
	return path.begins_with("user://")


static func delete_level(path: String) -> Error:
	return DirAccess.remove_absolute(path)
