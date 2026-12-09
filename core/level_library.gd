class_name LevelLibrary
## Finds, names and manages level files on disk.
##
## Preset levels ship with the game in res://levels (read-only once exported).
## Player-made levels live in user://levels. On Linux user:// is
## ~/.local/share/godot/app_userdata/BomberReborn/.

const USER_LEVELS_DIR := "user://levels"

## Played when no level is given, or one can't be loaded.
const DEFAULT_LEVEL := "res://levels/classic.json"

## Built-in levels, shown in the match setup, level browser and editor.
## Built by tools/generate_levels.py (which also checks they're fair). They
## come in all shapes and sizes; each fits 4 players or 8. The extra large
## ones are only played when every player has a machine of their own.
const PRESETS: Array[Dictionary] = [
	{ "name": "Classic", "path": "res://levels/classic.json" },
	{ "name": "Open Arena", "path": "res://levels/open_arena.json" },
	{ "name": "Quarry", "path": "res://levels/quarry.json" },
	{ "name": "Fortress", "path": "res://levels/fortress.json" },
	{ "name": "Frost Garden", "path": "res://levels/frost_garden.json" },
	{ "name": "Crossroads", "path": "res://levels/crossroads.json" },
	{ "name": "Sinkholes", "path": "res://levels/sinkholes.json" },
	{ "name": "Moat", "path": "res://levels/moat.json" },
	{ "name": "Carousel", "path": "res://levels/carousel.json" },
	{ "name": "Assembly Line", "path": "res://levels/assembly_line.json" },
	{ "name": "Funhouse", "path": "res://levels/funhouse.json" },
	{ "name": "Tar Pit", "path": "res://levels/tar_pit.json" },
	{ "name": "Pinball", "path": "res://levels/pinball.json" },
	{ "name": "Switchboard", "path": "res://levels/switchboard.json" },
	{ "name": "Hourglass", "path": "res://levels/hourglass.json" },
	{ "name": "Speedway", "path": "res://levels/speedway.json" },
	{ "name": "Trench", "path": "res://levels/trench.json" },
	{ "name": "Fold", "path": "res://levels/fold.json" },
	{ "name": "Miasma", "path": "res://levels/miasma.json" },
	{ "name": "Grand Arena", "path": "res://levels/grand_arena.json" },
	{ "name": "Grand Carousel", "path": "res://levels/grand_carousel.json" },
	{ "name": "Archipelago", "path": "res://levels/archipelago.json" },
	{ "name": "Glacier Rift", "path": "res://levels/glacier_rift.json" },
	{ "name": "Compass", "path": "res://levels/compass.json" },
	# Extra large (LevelData.extra_large): the camera follows each player.
	{ "name": "Expanse", "path": "res://levels/expanse.json" },
	{ "name": "Frontier", "path": "res://levels/frontier.json" },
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


## Human-readable level name for a path.
static func display_name(path: String) -> String:
	for preset in PRESETS:
		if preset["path"] == path:
			return preset["name"]
	return path.get_file().get_basename()


## How many players the level has room for: its spawn points (a level
## without any uses the arena's default spawns, which fit everyone).
static func player_capacity(path: String) -> int:
	var level := LevelData.load_file(path)
	if not level:
		return 0
	var spawns := level.get_spawn_points().size()
	return spawns if spawns > 0 else Lobby.MAX_PLAYERS


## Whether the level is extra large (LevelData.extra_large).
static func is_extra_large(path: String) -> bool:
	var level := LevelData.load_file(path)
	return level != null and level.extra_large


## The level's own match rules (LevelData.settings) - empty if it has none
## (or can't be read).
static func level_rules(path: String) -> Dictionary:
	var level := LevelData.load_file(path)
	return level.settings if level else {}


static func is_user_level(path: String) -> bool:
	return path.begins_with("user://")


static func delete_level(path: String) -> Error:
	return DirAccess.remove_absolute(path)
