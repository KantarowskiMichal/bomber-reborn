class_name LevelLibrary
## Finds, names and manages level files on disk.
##
## Preset levels ship with the game in res://levels (read-only once exported).
## Player-made levels live in user://levels. On Linux user:// is
## ~/.local/share/godot/app_userdata/Shapes Go Boom/.

const USER_LEVELS_DIR := "user://levels"

## Played when no level is given, or one can't be loaded.
const DEFAULT_LEVEL := "res://levels/classic.json"

## Built-in levels, shown in the match setup, level browser and editor.
## Built by tools/generate_levels.py (which also checks they're fair). They
## come in all shapes and sizes; each fits 4, 6 or 8 players. The extra large
## ones are only played when every player has a machine of their own.
const PRESETS: Array[Dictionary] = [
	{ "name": "Classic", "path": "res://levels/classic.json" },
	{ "name": "Open Arena", "path": "res://levels/open_arena.json" },
	{ "name": "Frost Garden", "path": "res://levels/frost_garden.json" },
	{ "name": "Carousel", "path": "res://levels/carousel.json" },
	{ "name": "Sinkholes", "path": "res://levels/sinkholes.json" },
	{ "name": "Crossroads", "path": "res://levels/crossroads.json" },
	{ "name": "Moat", "path": "res://levels/moat.json" },
	{ "name": "Assembly Line", "path": "res://levels/assembly_line.json" },
	{ "name": "Fortress", "path": "res://levels/fortress.json" },
	{ "name": "Funhouse", "path": "res://levels/funhouse.json" },
	{ "name": "Grand Arena", "path": "res://levels/grand_arena.json" },
	{ "name": "Grand Carousel", "path": "res://levels/grand_carousel.json" },
	{ "name": "Archipelago", "path": "res://levels/archipelago.json" },
	{ "name": "Glacier Rift", "path": "res://levels/glacier_rift.json" },
	{ "name": "Pinball", "path": "res://levels/pinball.json" },
	{ "name": "Switchboard", "path": "res://levels/switchboard.json" },
	{ "name": "Trench", "path": "res://levels/trench.json" },
	{ "name": "Speedway", "path": "res://levels/speedway.json" },
	{ "name": "Compass", "path": "res://levels/compass.json" },
	{ "name": "Tar Pit", "path": "res://levels/tar_pit.json" },
	{ "name": "Hourglass", "path": "res://levels/hourglass.json" },
	{ "name": "Fold", "path": "res://levels/fold.json" },
	{ "name": "Miasma", "path": "res://levels/miasma.json" },
	{ "name": "Temple", "path": "res://levels/temple.json" },
	{ "name": "Tomb", "path": "res://levels/tomb.json" },
	{ "name": "Labyrinth", "path": "res://levels/labyrinth.json" },
	{ "name": "Hedge Maze", "path": "res://levels/hedge_maze.json" },
	{ "name": "Pyramid", "path": "res://levels/pyramid.json" },
	{ "name": "Spire", "path": "res://levels/spire.json" },
	{ "name": "Ritual Circle", "path": "res://levels/ritual_circle.json" },
	{ "name": "Crystal Cave", "path": "res://levels/crystal_cave.json" },
	{ "name": "Artillery Duel", "path": "res://levels/artillery_duel.json" },
	{ "name": "Trenches", "path": "res://levels/trenches.json" },
	{ "name": "Siege", "path": "res://levels/siege.json" },
	{ "name": "Bunker", "path": "res://levels/bunker.json" },
	{ "name": "Minefield", "path": "res://levels/minefield.json" },
	{ "name": "Ballroom", "path": "res://levels/ballroom.json" },
	{ "name": "Catacombs", "path": "res://levels/catacombs.json" },
	{ "name": "Pirate Cove", "path": "res://levels/pirate_cove.json" },
	{ "name": "Carnival", "path": "res://levels/carnival.json" },
	{ "name": "Ice Palace", "path": "res://levels/ice_palace.json" },
	{ "name": "Crop Circles", "path": "res://levels/crop_circles.json" },
	{ "name": "Fireworks Factory", "path": "res://levels/fireworks_factory.json" },
	{ "name": "Coral Reef", "path": "res://levels/coral_reef.json" },
	{ "name": "Gas Works", "path": "res://levels/gas_works.json" },
	{ "name": "Drawbridge", "path": "res://levels/drawbridge.json" },
	{ "name": "Vault", "path": "res://levels/vault.json" },
	{ "name": "Sentry Gun", "path": "res://levels/sentry_gun.json" },
	{ "name": "Crumbling Ruins", "path": "res://levels/crumbling_ruins.json" },
	{ "name": "Switchyard", "path": "res://levels/switchyard.json" },
	{ "name": "Grand Moat", "path": "res://levels/grand_moat.json" },
	{ "name": "Grand Sinkholes", "path": "res://levels/grand_sinkholes.json" },
	{ "name": "Grand Fortress", "path": "res://levels/grand_fortress.json" },
	{ "name": "Grand Funhouse", "path": "res://levels/grand_funhouse.json" },
	{ "name": "Factory Floor", "path": "res://levels/factory_floor.json" },
	{ "name": "Foundry", "path": "res://levels/foundry.json" },
	{ "name": "Recycling Plant", "path": "res://levels/recycling_plant.json" },
	{ "name": "Warehouse", "path": "res://levels/warehouse.json" },
	{ "name": "Loading Dock", "path": "res://levels/loading_dock.json" },
	{ "name": "Power Plant", "path": "res://levels/power_plant.json" },
	{ "name": "Moon Pool", "path": "res://levels/moon_pool.json" },
	{ "name": "Magic Lake", "path": "res://levels/magic_lake.json" },
	{ "name": "Starlit Lake", "path": "res://levels/starlit_lake.json" },
	{ "name": "Beehive", "path": "res://levels/beehive.json" },
	{ "name": "Clocktower", "path": "res://levels/clocktower.json" },
	{ "name": "Castle Keep", "path": "res://levels/castle_keep.json" },
	{ "name": "Airport", "path": "res://levels/airport.json" },
	{ "name": "Greenhouse", "path": "res://levels/greenhouse.json" },
	{ "name": "Toxic Dump", "path": "res://levels/toxic_dump.json" },
	{ "name": "Lighthouse", "path": "res://levels/lighthouse.json" },
	{ "name": "Bazaar", "path": "res://levels/bazaar.json" },
	{ "name": "Aqueduct", "path": "res://levels/aqueduct.json" },
	{ "name": "Ski Slope", "path": "res://levels/ski_slope.json" },
	{ "name": "Suspension Bridge", "path": "res://levels/suspension_bridge.json" },
	{ "name": "Tram Line", "path": "res://levels/tram_line.json" },
	{ "name": "Dominoes", "path": "res://levels/dominoes.json" },
	{ "name": "Sushi Bar", "path": "res://levels/sushi_bar.json" },
	{ "name": "Quarry", "path": "res://levels/quarry.json" },
	{ "name": "Strip Mine", "path": "res://levels/strip_mine.json" },
	{ "name": "Mine Shaft", "path": "res://levels/mine_shaft.json" },
	{ "name": "Gravel Pit", "path": "res://levels/gravel_pit.json" },
	{ "name": "Swamp", "path": "res://levels/swamp.json" },
	{ "name": "Bayou", "path": "res://levels/bayou.json" },
	{ "name": "Jungle", "path": "res://levels/jungle.json" },
	{ "name": "Oasis", "path": "res://levels/oasis.json" },
	{ "name": "Dunes", "path": "res://levels/dunes.json" },
	{ "name": "Volcano", "path": "res://levels/volcano.json" },
	{ "name": "Snowball Fight", "path": "res://levels/snowball_fight.json" },
	{ "name": "River Crossing", "path": "res://levels/river_crossing.json" },
	{ "name": "Waterfall", "path": "res://levels/waterfall.json" },
	{ "name": "Canyon", "path": "res://levels/canyon.json" },
	{ "name": "Meadow", "path": "res://levels/meadow.json" },
	{ "name": "Harbor", "path": "res://levels/harbor.json" },
	{ "name": "Farm", "path": "res://levels/farm.json" },
	{ "name": "Library", "path": "res://levels/library.json" },
	{ "name": "Graveyard", "path": "res://levels/graveyard.json" },
	{ "name": "Train Yard", "path": "res://levels/train_yard.json" },
	{ "name": "Kitchen", "path": "res://levels/kitchen.json" },
	{ "name": "Space Station", "path": "res://levels/space_station.json" },
	{ "name": "Reactor", "path": "res://levels/reactor.json" },
	{ "name": "Circuit Board", "path": "res://levels/circuit_board.json" },
	{ "name": "Hangar", "path": "res://levels/hangar.json" },
	{ "name": "Teleport Lab", "path": "res://levels/teleport_lab.json" },
	{ "name": "Neon Grid", "path": "res://levels/neon_grid.json" },
	{ "name": "Cage", "path": "res://levels/cage.json" },
	{ "name": "Broom Closet", "path": "res://levels/broom_closet.json" },
	{ "name": "Spiral", "path": "res://levels/spiral.json" },
	{ "name": "Donut", "path": "res://levels/donut.json" },
	{ "name": "Diamond", "path": "res://levels/diamond.json" },
	{ "name": "Hallway", "path": "res://levels/hallway.json" },
	{ "name": "Tower", "path": "res://levels/tower.json" },
	{ "name": "Cross", "path": "res://levels/cross.json" },
	{ "name": "Pantry", "path": "res://levels/pantry.json" },
	{ "name": "Treehouse", "path": "res://levels/treehouse.json" },
	{ "name": "Observatory", "path": "res://levels/observatory.json" },
	{ "name": "Bathhouse", "path": "res://levels/bathhouse.json" },
	{ "name": "Mail Room", "path": "res://levels/mail_room.json" },
	{ "name": "Chemistry Lab", "path": "res://levels/chemistry_lab.json" },
	{ "name": "Gridiron", "path": "res://levels/gridiron.json" },
	{ "name": "Bowling Alley", "path": "res://levels/bowling_alley.json" },
	{ "name": "Ice Rink", "path": "res://levels/ice_rink.json" },
	{ "name": "Chessboard", "path": "res://levels/chessboard.json" },
	{ "name": "Casino", "path": "res://levels/casino.json" },
	{ "name": "Pool Hall", "path": "res://levels/pool_hall.json" },
	{ "name": "Mini Golf", "path": "res://levels/mini_golf.json" },
	{ "name": "Tennis Court", "path": "res://levels/tennis_court.json" },
	{ "name": "Dartboard", "path": "res://levels/dartboard.json" },
	{ "name": "Colosseum", "path": "res://levels/colosseum.json" },
	{ "name": "Downtown", "path": "res://levels/downtown.json" },
	{ "name": "Highway", "path": "res://levels/highway.json" },
	{ "name": "Parking Lot", "path": "res://levels/parking_lot.json" },
	{ "name": "Roundabout", "path": "res://levels/roundabout.json" },
	{ "name": "Rooftops", "path": "res://levels/rooftops.json" },
	{ "name": "Alleyways", "path": "res://levels/alleyways.json" },
	{ "name": "Metro", "path": "res://levels/metro.json" },
	{ "name": "Thunderhead", "path": "res://levels/thunderhead.json" },
	{ "name": "Refinery", "path": "res://levels/refinery.json" },
	{ "name": "Hall of Mirrors", "path": "res://levels/hall_of_mirrors.json" },
	{ "name": "Sky Islands", "path": "res://levels/sky_islands.json" },
	{ "name": "Double Trouble", "path": "res://levels/double_trouble.json" },
	# Extra large (LevelData.extra_large): the camera follows each player.
	{ "name": "Expanse", "path": "res://levels/expanse.json" },
	{ "name": "Frontier", "path": "res://levels/frontier.json" },
	{ "name": "Front Line", "path": "res://levels/front_line.json" },
	{ "name": "Great Wall", "path": "res://levels/great_wall.json" },
	{ "name": "Island Chain", "path": "res://levels/island_chain.json" },
	{ "name": "Megacity", "path": "res://levels/megacity.json" },
	{ "name": "Tundra", "path": "res://levels/tundra.json" },
	{ "name": "Open Pit", "path": "res://levels/open_pit.json" },
	{ "name": "Caldera", "path": "res://levels/caldera.json" },
	{ "name": "Frozen Lake", "path": "res://levels/frozen_lake.json" },
	{ "name": "Orbital Ring", "path": "res://levels/orbital_ring.json" },
	{ "name": "Asteroid Field", "path": "res://levels/asteroid_field.json" },
	{ "name": "Grand Prix", "path": "res://levels/grand_prix.json" },
	{ "name": "Subway", "path": "res://levels/subway.json" },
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
			return TranslationServer.translate(preset["name"])  # (a built-in one's: in the game's language)
	return path.get_file().get_basename()


## How many players the level has room for: its spawn points (a level
## without any uses the arena's default spawns, which fit everyone).
static func player_capacity(path: String) -> int:
	var level := LevelData.load_file(path)
	if not level:
		return 0
	var spawns := level.get_spawn_points().size()
	return spawns if spawns > 0 else Lobby.MAX_PLAYERS


## Size classes, by floor area in tiles (extra large ones go by
## LevelData.extra_large instead): below SMALL_AREA small, below LARGE_AREA
## medium, the rest large.
const SIZE_SMALL := "small"
const SIZE_MEDIUM := "medium"
const SIZE_LARGE := "large"
const SIZE_EXTRA_LARGE := "extra_large"
const SIZE_CLASSES: Array[String] = [SIZE_SMALL, SIZE_MEDIUM, SIZE_LARGE, SIZE_EXTRA_LARGE]
const SIZE_NAMES := {
	SIZE_SMALL: "Small", SIZE_MEDIUM: "Medium", SIZE_LARGE: "Large", SIZE_EXTRA_LARGE: "Extra large",
}
const SMALL_AREA := 200
const LARGE_AREA := 300


## What the level lists need to know about it, read in one go:
## { "capacity", "width", "height", "area", "size" (one of SIZE_CLASSES),
## "extra_large", "rules" } - capacity 0 if it can't be read.
static func level_info(path: String) -> Dictionary:
	var level := LevelData.load_file(path)
	if not level:
		return { "capacity": 0, "width": 0, "height": 0, "area": 0, "size": SIZE_SMALL,
			"extra_large": false, "rules": {} }
	var spawns := level.get_spawn_points().size()
	var area := level.width * level.height
	return {
		"capacity": spawns if spawns > 0 else Lobby.MAX_PLAYERS,
		"width": level.width,
		"height": level.height,
		"area": area,
		"size": size_class(area, level.extra_large),
		"extra_large": level.extra_large,
		"rules": level.settings,
	}


## SIZE_SMALL, SIZE_MEDIUM, SIZE_LARGE or SIZE_EXTRA_LARGE.
static func size_class(area: int, extra_large: bool) -> String:
	if extra_large:
		return SIZE_EXTRA_LARGE
	if area < SMALL_AREA:
		return SIZE_SMALL
	return SIZE_MEDIUM if area < LARGE_AREA else SIZE_LARGE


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
