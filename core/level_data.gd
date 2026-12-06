class_name LevelData
extends RefCounted
## In-memory representation of a level layout, plus JSON (de)serialization.
##
## This is the single source of truth for the level file format used by the
## preset levels (res://levels/*.json), the level editor and the arena.
##
## Every cell has three layers, and can hold one tile in each (see Layer):
## something solid (a wall, a crate, a warp field), a floor under it (ice,
## a teleporter pad, goo...) and an effect hanging over both (a mist). E.g.
## a crate on ice in poison mist.
##
## Some tiles take up more than their own layer (see covers): a hole (the
## void) takes the whole cell - nothing stands on it, no mist hangs over it;
## a belt takes the solid layer too - nothing stands on it, but a mist can
## hang over it. A tile is stored in its own layer (layer_of) and putting
## one in a cell takes out whatever it overlaps. The file:
##
##   { "width": 13, "height": 11,
##     "solid": [[...column 0...], [...column 1...], ...],
##     "floor": [[...]...], "effect": [[...]...] }
##
## Layers are stored column-major: layers[layer][x][y]. Values are Tile enum
## ints. The numeric values are part of the file format - never renumber them.
## Older files have one "tiles" grid instead; each tile goes to its layer.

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
	## Mists (the effect layer): walk through to speed up for a while...
	SPEED_MIST = 28,
	## ...or breathe it in too long and die.
	POISON_MIST = 29,
}

## The three layers of a cell (see the top of this file).
enum Layer {
	## Walls, crates and warp fields - what stands on the floor.
	SOLID,
	## Plain floor, ice, holes, belts, arrows, goo, pads, launchers - and spawns.
	FLOOR,
	## Mists hanging over the cell.
	EFFECT,
}
const LAYER_KEYS := { Layer.SOLID: "solid", Layer.FLOOR: "floor", Layer.EFFECT: "effect" }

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
## layers[Layer][x][y] = Tile value (EMPTY = nothing in that layer).
var layers: Array[Array] = []


func _init(w: int = DEFAULT_WIDTH, h: int = DEFAULT_HEIGHT) -> void:
	width = w
	height = h
	layers.clear()
	for layer in Layer.size():
		var grid: Array[Array] = []
		for x in range(w):
			var column: Array[int] = []
			column.resize(h)
			column.fill(Tile.EMPTY)
			grid.append(column)
		layers.append(grid)


# =============================================================================
# TILE ACCESS
# =============================================================================

func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height


## The tile at pos in `layer`; with no layer, the one on top (a mist over
## a crate over ice: the mist). EMPTY when out of bounds or nothing's there.
func get_tile(pos: Vector2i, layer: int = -1) -> int:
	if not is_in_bounds(pos):
		return Tile.EMPTY
	if layer >= 0:
		return layers[layer][pos.x][pos.y]
	for top: int in [Layer.EFFECT, Layer.SOLID, Layer.FLOOR]:
		if layers[top][pos.x][pos.y] != Tile.EMPTY:
			return layers[top][pos.x][pos.y]
	return Tile.EMPTY


## Puts the tile in its own layer (see layer_of). Whatever was in the
## layers it covers goes - including a tile from another layer that covers
## one of them (a crate put on a belt takes the belt out). The rest of the
## cell stays. EMPTY clears the whole cell. Does nothing when out of bounds.
func set_tile(pos: Vector2i, tile: int) -> void:
	if not is_in_bounds(pos):
		return
	if tile == Tile.EMPTY:
		for layer in Layer.size():
			layers[layer][pos.x][pos.y] = Tile.EMPTY
		return
	for layer: int in covers(tile):
		clear_layer(pos, layer)
	layers[layer_of(tile)][pos.x][pos.y] = tile


## Empties one layer of a cell: the tile in it, or a tile from another layer
## that covers it (clearing the solid layer over a belt takes the belt out).
func clear_layer(pos: Vector2i, layer: int) -> void:
	if not is_in_bounds(pos):
		return
	for other in Layer.size():
		if layer in covers(layers[other][pos.x][pos.y]):
			layers[other][pos.x][pos.y] = Tile.EMPTY


## Editor-style write: like set_tile, but spawn tiles are unique, so placing
## SPAWN_n removes any other SPAWN_n already on the map.
func paint(pos: Vector2i, tile: int) -> void:
	if not is_in_bounds(pos):
		return
	if is_spawn(tile):
		var floors: Array[Array] = layers[Layer.FLOOR]
		for x in range(width):
			for y in range(height):
				if floors[x][y] == tile:
					floors[x][y] = Tile.EMPTY
	set_tile(pos, tile)


## Returns a copy resized to new_w x new_h. Overlapping tiles are kept.
func resized(new_w: int, new_h: int) -> LevelData:
	var result := LevelData.new(new_w, new_h)
	for layer in Layer.size():
		for x in range(mini(width, new_w)):
			for y in range(mini(height, new_h)):
				result.layers[layer][x][y] = layers[layer][x][y]
	return result


## Returns { player_index (0-7): Vector2i } for every spawn tile on the map.
func get_spawn_points() -> Dictionary:
	var spawns := {}
	for x in range(width):
		for y in range(height):
			var tile: int = layers[Layer.FLOOR][x][y]
			if is_spawn(tile):
				spawns[spawn_index(tile)] = Vector2i(x, y)
	return spawns


# =============================================================================
# TILE CLASSIFICATION
# =============================================================================

## Which layer a tile goes in.
static func layer_of(tile: int) -> Layer:
	match tile:
		Tile.HARD_BLOCK, Tile.SOFT_BLOCK, Tile.WARP:
			return Layer.SOLID
		Tile.SPEED_MIST, Tile.POISON_MIST:
			return Layer.EFFECT
	return Layer.FLOOR


## The layers a tile takes up: its own (layer_of), and for some more - a
## hole is the whole cell, a belt leaves no room to stand anything on it.
## EMPTY takes up none.
static func covers(tile: int) -> Array[int]:
	if tile == Tile.EMPTY:
		return []
	if tile == Tile.HOLE:
		return [Layer.SOLID, Layer.FLOOR, Layer.EFFECT]
	if is_conveyor(tile):
		return [Layer.SOLID, Layer.FLOOR]
	return [layer_of(tile)]


static func is_mist(tile: int) -> bool:
	return tile == Tile.SPEED_MIST or tile == Tile.POISON_MIST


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
	var out := { "width": width, "height": height }
	for layer: int in LAYER_KEYS:
		var columns: Array = []
		for x in range(width):
			columns.append(Array(layers[layer][x]))
		out[LAYER_KEYS[layer]] = columns
	return out


func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")


## Builds a level from parsed JSON. Missing width/height fall back to the
## defaults; missing layers or short columns are left EMPTY. An older file's
## single "tiles" grid is sorted into the layers. Tiles that overlap (a
## crate on a belt, written by hand) can't both stay: the floor wins.
static func from_dict(data: Dictionary) -> LevelData:
	var level := LevelData.new(
		int(data.get("width", DEFAULT_WIDTH)),
		int(data.get("height", DEFAULT_HEIGHT))
	)
	level._read_columns(data.get("tiles", []))
	# Floor last: a hole or belt in it takes out what it overlaps.
	for layer: int in [Layer.EFFECT, Layer.SOLID, Layer.FLOOR]:
		level._read_columns(data.get(LAYER_KEYS[layer], []))
	return level


## Puts tile columns from JSON into the level (each tile into its own layer).
func _read_columns(src: Array) -> void:
	for x in range(mini(src.size(), width)):
		var column: Array = src[x]
		for y in range(mini(column.size(), height)):
			var tile := int(column[y])
			if tile != Tile.EMPTY:
				set_tile(Vector2i(x, y), tile)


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
