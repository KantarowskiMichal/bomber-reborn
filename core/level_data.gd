class_name LevelData
extends RefCounted
## In-memory representation of a level layout, plus JSON (de)serialization.
##
## This is the single source of truth for the level file format used by the
## preset levels (res://levels/*.json), the level editor and the arena:
##
##   { "width": 13, "height": 11, "tiles": [[...column 0...], [...column 1...], ...] }
##
## Tiles are stored column-major: tiles[x][y]. Values are Tile enum ints.
## The numeric values are part of the file format - never renumber them.

enum Tile {
	EMPTY = 0,
	HARD_BLOCK = 1,
	SOFT_BLOCK = 2,
	HOLE = 3,
	ICE = 4,
	CONVEYOR_UP = 5,
	CONVEYOR_DOWN = 6,
	CONVEYOR_LEFT = 7,
	CONVEYOR_RIGHT = 8,
	SPAWN_1 = 9,
	SPAWN_2 = 10,
	SPAWN_3 = 11,
	SPAWN_4 = 12,
	SPAWN_5 = 13,
	SPAWN_6 = 14,
	SPAWN_7 = 15,
	SPAWN_8 = 16,
	## A bomb on it is kicked the way it points.
	ARROW_UP = 17,
	ARROW_DOWN = 18,
	ARROW_LEFT = 19,
	ARROW_RIGHT = 20,
	## Slows players down.
	STICKY = 21,
	## Walk in, come straight out the other side of the field.
	WARP = 22,
	## Teleporter pads: each takes you to its twin of the same color.
	TELEPORTER_1 = 23,
	TELEPORTER_2 = 24,
	TELEPORTER_3 = 25,
	TELEPORTER_4 = 26,
	## A hole that shoots a bomb dropped in it out onto a random tile.
	LAUNCHER = 27,
}

const DEFAULT_WIDTH := 13
const DEFAULT_HEIGHT := 11

## Arrow tile -> direction it kicks bombs.
const ARROW_DIRECTIONS := {
	Tile.ARROW_UP: Vector2i.UP,
	Tile.ARROW_DOWN: Vector2i.DOWN,
	Tile.ARROW_LEFT: Vector2i.LEFT,
	Tile.ARROW_RIGHT: Vector2i.RIGHT,
}

## Conveyor tile -> direction it pushes bombs.
const CONVEYOR_DIRECTIONS := {
	Tile.CONVEYOR_UP: Vector2i.UP,
	Tile.CONVEYOR_DOWN: Vector2i.DOWN,
	Tile.CONVEYOR_LEFT: Vector2i.LEFT,
	Tile.CONVEYOR_RIGHT: Vector2i.RIGHT,
}

var width: int
var height: int
## tiles[x][y] = Tile value.
var tiles: Array[Array] = []


func _init(w: int = DEFAULT_WIDTH, h: int = DEFAULT_HEIGHT) -> void:
	width = w
	height = h
	tiles.clear()
	for x in range(w):
		var column: Array[int] = []
		column.resize(h)
		column.fill(Tile.EMPTY)
		tiles.append(column)


# =============================================================================
# TILE ACCESS
# =============================================================================

func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height


## Returns the tile at pos, or EMPTY when out of bounds.
func get_tile(pos: Vector2i) -> int:
	if not is_in_bounds(pos):
		return Tile.EMPTY
	return tiles[pos.x][pos.y]


## Raw write. Does nothing when out of bounds.
func set_tile(pos: Vector2i, tile: int) -> void:
	if is_in_bounds(pos):
		tiles[pos.x][pos.y] = tile


## Editor-style write: spawn tiles are unique, so placing SPAWN_n removes any
## other SPAWN_n already on the map.
func paint(pos: Vector2i, tile: int) -> void:
	if not is_in_bounds(pos):
		return
	if is_spawn(tile):
		for x in range(width):
			for y in range(height):
				if tiles[x][y] == tile:
					tiles[x][y] = Tile.EMPTY
	tiles[pos.x][pos.y] = tile


## Returns a copy resized to new_w x new_h. Overlapping tiles are kept.
func resized(new_w: int, new_h: int) -> LevelData:
	var result := LevelData.new(new_w, new_h)
	for x in range(mini(width, new_w)):
		for y in range(mini(height, new_h)):
			result.tiles[x][y] = tiles[x][y]
	return result


## Returns { player_index (0-3): Vector2i } for every spawn tile on the map.
func get_spawn_points() -> Dictionary:
	var spawns := {}
	for x in range(width):
		for y in range(height):
			var tile: int = tiles[x][y]
			if is_spawn(tile):
				spawns[spawn_index(tile)] = Vector2i(x, y)
	return spawns


# =============================================================================
# TILE CLASSIFICATION
# =============================================================================

static func is_spawn(tile: int) -> bool:
	return tile >= Tile.SPAWN_1 and tile <= Tile.SPAWN_8


static func is_conveyor(tile: int) -> bool:
	return CONVEYOR_DIRECTIONS.has(tile)


static func is_arrow(tile: int) -> bool:
	return ARROW_DIRECTIONS.has(tile)


static func is_teleporter(tile: int) -> bool:
	return tile >= Tile.TELEPORTER_1 and tile <= Tile.TELEPORTER_4


## Which teleporter pair (0..3) a teleporter tile belongs to.
static func teleporter_pair(tile: int) -> int:
	return tile - Tile.TELEPORTER_1


## Zero-based player index for a spawn tile (SPAWN_1 -> 0).
static func spawn_index(tile: int) -> int:
	return tile - Tile.SPAWN_1


# =============================================================================
# SERIALIZATION
# =============================================================================

func to_dict() -> Dictionary:
	var out_tiles: Array = []
	for x in range(width):
		out_tiles.append(Array(tiles[x]))
	return { "width": width, "height": height, "tiles": out_tiles }


func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")


## Builds a level from parsed JSON. Missing width/height fall back to the
## defaults; missing or short tile columns are left EMPTY.
static func from_dict(data: Dictionary) -> LevelData:
	var level := LevelData.new(
		int(data.get("width", DEFAULT_WIDTH)),
		int(data.get("height", DEFAULT_HEIGHT))
	)
	var src: Array = data.get("tiles", [])
	for x in range(mini(src.size(), level.width)):
		var column: Array = src[x]
		for y in range(mini(column.size(), level.height)):
			level.tiles[x][y] = int(column[y])
	return level


## Returns null if the text is not a JSON object.
static func from_json(text: String) -> LevelData:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return null
	return from_dict(json.data)


## Returns null if the file cannot be read or parsed.
static func load_file(path: String) -> LevelData:
	if not FileAccess.file_exists(path):
		return null
	return from_json(FileAccess.get_file_as_string(path))


func save_file(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_json())
	return OK
