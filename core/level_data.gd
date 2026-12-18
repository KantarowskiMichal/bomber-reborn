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
## a bridge too (it's over the void); a belt takes the solid layer too - nothing stands on it, but a mist can
## hang over it. A tile is stored in its own layer (layer_of) and putting
## one in a cell takes out whatever it overlaps. The file:
##
##   { "width": 13, "height": 11,
##     "solid": [[...column 0...], [...column 1...], ...],
##     "floor": [[...]...], "effect": [[...]...],
##     "config": [{ "x": 3, "y": 1, "layer": "floor", "id": 2, "color": "2ec4f1" }, ...] }
##
## Zones (launcher landing zones, gas vent areas) are in "launch_zones":
## [{ "x", "y", "ids": [1, 2] }].
##
## Some tiles have settings (see is_configurable, default_config): a
## teleporter pad its id and color, a launcher its id, a placed power-up
## its type, a bridge its own timing (or the match's), a bomb spawner its
## sequence, a gas vent how it puffs, a button its channel, and the tiles
## a button can be wired to their channel (see is_wireable). They're in
## "config", one entry per configured tile, by cell and layer.
##
## A level can also bring its own match rules (`settings`, see
## level_settings): e.g. a gimmick level where everyone starts with kick.
## They're in "settings": { "starting_has_kick": true, ... } - only there if
## it has any.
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
	## Teleporter pad (config: "id", "color"): takes you to another pad with
	## the same id - a random one, when there are more than two.
	TELEPORTER = 23,
	## Older files' pads, one tile per color: read as TELEPORTER with ids 2-4
	## (and their old colors) - see set_tile. TELEPORTER was the first.
	TELEPORTER_2 = 24,
	TELEPORTER_3 = 25,
	TELEPORTER_4 = 26,
	## A hole that shoots a bomb dropped in it out onto a random tile - of
	## its landing zone, if it has one (config "id", see launch_zones).
	LAUNCHER = 27,
	## Mists (the effect layer): walk through to speed up for a while...
	SPEED_MIST = 28,
	## ...or breathe it in too long and die.
	POISON_MIST = 29,
	## A power-up or curse lying there from the start (config: "type", a
	## Powerup.Type). Stands on the floor, like a crate.
	POWERUP = 30,
	## A pad that flings a player who steps on it onto a random tile - of
	## its landing zone, if it has one (config "id", shared with LAUNCHER's).
	PLAYER_LAUNCHER = 31,
	## More mists: controls turn around inside...
	DAZE_MIST = 32,
	## ...fire reaching it sets the whole cloud alight at once...
	GAS_MIST = 33,
	## ...or lightning strikes in it every so often.
	STORM_MIST = 34,
	## A bridge over the void that gives way a moment after a player steps
	## on it - and maybe grows back (config: "style", see BRIDGE_STYLES;
	## "custom" - its own timing instead of the match's - "delay",
	## "regrows", "regrow_time").
	BRITTLE_BRIDGE = 35,
	## A bridge over the void that comes and goes (config: "style";
	## "vertical": it goes over up-down, not left-right - turned with R in the
	## editor; "custom" - its own timing instead of the match's -
	## "up_time", "down_time", and "offset": how far into its cycle it starts).
	TIMED_BRIDGE = 36,
	## A block that puts bombs out of its sides, kicks or throws them, by a
	## sequence of steps it goes round and round (config "sequence", see
	## BombSpawnerProgram; "custom" - its own bombs instead of the match's -
	## "range", "fuse").
	BOMB_SPAWNER = 37,
	## A grate in the floor that puffs explosive gas (GAS_MIST) out into
	## the tiles round it, a few at a time, nearest first (config "amount"
	## tiles every "interval" seconds; "zone": the zone it fills - see
	## launch_zones - or 0: the tiles within "radius").
	GAS_VENT = 38,
	## A floor button: pressed while a player stands on it or a bomb lies
	## on it or slides over it. Switches its channel on (config "channel";
	## "mode": BUTTON_MODES; "time" for "timer") - the tiles wired to the
	## channel act on it (see is_wireable).
	BUTTON = 39,
	## A wall that opens while its channel is on (config "channel"; "invert":
	## closes while it's on instead). Unwired (channel 0): shut for good.
	GATE = 40,
}

## Properties tiles share - what the game asks about a tile, rather than
## which tile it is (bit flags; see TILE_FLAGS, has_flag and
## Arena.cell_has_flag). A new tile gets its behaviour in these places by
## being given the flag, without touching the code that asks.
enum TileFlag {
	## Nothing is aimed at it from above: bombs and missiles from the sky
	## (sudden death) and bombs shot from a launcher land elsewhere.
	NO_DROP_TARGET = 1,
	## Superbomb fire doesn't destroy it (see Arena._obliterate).
	SUPERBOMB_PROOF = 2,
}

## Each tile's flags (TileFlag bits). Tiles not listed have none.
const TILE_FLAGS := {
	Tile.HARD_BLOCK: TileFlag.NO_DROP_TARGET,
	Tile.WARP: TileFlag.NO_DROP_TARGET,  # treated like a wall from above
	Tile.HOLE: TileFlag.SUPERBOMB_PROOF,  # the void
	Tile.BRITTLE_BRIDGE: TileFlag.SUPERBOMB_PROOF,  # (over the void: nothing to wipe away)
	Tile.TIMED_BRIDGE: TileFlag.SUPERBOMB_PROOF,
	Tile.BOMB_SPAWNER: TileFlag.NO_DROP_TARGET,  # (a block: only superbomb fire breaks it)
	Tile.GATE: TileFlag.SUPERBOMB_PROOF,  # (a door: never blown away)
}

## Teleporter colors to pick from first - and the old one-tile-per-color
## pads' colors (TELEPORTER, TELEPORTER_2, ...).
const TELEPORTER_COLORS: Array[Color] = [Color("ff9f1c"), Color("2ec4f1"), Color("ff4fa3"), Color("7bd84a")]
## Highest teleporter id.
const MAX_TELEPORTER_ID := 99

## The three layers of a cell (see the top of this file).
enum Layer {
	## Walls, crates, warp fields and placed power-ups - what stands on the floor.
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
## Settings of configurable tiles: Vector3i(x, y, layer) -> { key: value }.
## Every configurable tile has an entry (its defaults at least).
var configs: Dictionary = {}
## The level's own match rules: GameSettings keys (match rules only, see
## SettingsCatalog.MATCH) -> values, played by instead of the players' own
## when the level is played (see GameSettings.apply_level_rules). Usually
## empty.
var settings: Dictionary = {}
## Extra large: too big to show whole - each player's camera follows them
## instead (see Game). Only played when every player has a machine of their
## own (a shared screen can't follow everyone): the match setup lists it
## only then, and anywhere else it's zoomed out to fit like any level.
var extra_large := false
## Painted floor (see FloorPaint): cell -> its paint. Only plain floor (no
## special floor tile - a spawn's fine) can be painted; a floor tile put on
## a cell takes its paint away. Just a look: it plays like any floor.
var paints: Dictionary = {}
## Zones: cell -> the ids of the zones it's in, sorted. A launcher's
## landing zone goes by its id (config "id"): with one it lobs only into
## it, without anywhere. A gas vent with a "zone" fills that one. Zones can
## overlap, and lie over any tiles (where nothing can go is skipped).
var launch_zones: Dictionary = {}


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
##
## A configurable tile gets `config` over its defaults (see default_config).
## The old per-color teleporter tiles become TELEPORTER with their id.
func set_tile(pos: Vector2i, tile: int, config: Dictionary = {}) -> void:
	if not is_in_bounds(pos):
		return
	if tile == Tile.EMPTY:
		for layer in Layer.size():
			clear_layer(pos, layer)
		paints.erase(pos)
		launch_zones.erase(pos)
		return
	if tile >= Tile.TELEPORTER_2 and tile <= Tile.TELEPORTER_4:
		var index := tile - Tile.TELEPORTER
		config = { "id": index + 1, "color": TELEPORTER_COLORS[index].to_html(false) }.merged(config, true)
		tile = Tile.TELEPORTER
	for layer: int in covers(tile):
		clear_layer(pos, layer)
	var own := layer_of(tile)
	layers[own][pos.x][pos.y] = tile
	if is_configurable(tile):
		configs[Vector3i(pos.x, pos.y, own)] = default_config(tile).merged(normalized_config(tile, config), true)
	if not can_paint(pos):
		paints.erase(pos)


## The cell can be painted: its floor is plain (nothing, or a spawn).
func can_paint(pos: Vector2i) -> bool:
	var floor_tile := get_tile(pos, Layer.FLOOR)
	return is_in_bounds(pos) and (floor_tile == Tile.EMPTY or is_spawn(floor_tile))


## The cell's paint (a copy; empty: none).
func get_paint(pos: Vector2i) -> Dictionary:
	return (paints.get(pos, {}) as Dictionary).duplicate()


## Paints the cell (see FloorPaint.normalized; empty: takes its paint off).
## Returns false if it can't be painted (a special floor tile on it).
func set_paint(pos: Vector2i, paint: Dictionary) -> bool:
	var clean := FloorPaint.normalized(paint)
	if clean.is_empty():
		paints.erase(pos)
		return true
	if not can_paint(pos):
		return false
	paints[pos] = clean
	return true


## The ids of the launchers whose landing zones take in the cell (a copy).
func get_launch_zones(pos: Vector2i) -> Array:
	return (launch_zones.get(pos, []) as Array).duplicate()


## Sets which launchers' landing zones take in the cell (ids; none: no zone).
func set_launch_zones(pos: Vector2i, ids: Array) -> void:
	var clean: Array = []
	for id: Variant in ids:
		var value := clampi(int(id), 0, MAX_TELEPORTER_ID)
		if value not in clean:
			clean.append(value)
	clean.sort()
	if clean.is_empty() or not is_in_bounds(pos):
		launch_zones.erase(pos)
	else:
		launch_zones[pos] = clean


## Adds the cell to launcher `id`'s landing zone (or, `on` false, takes it out).
func set_launch_zone(pos: Vector2i, id: int, on := true) -> void:
	var ids := get_launch_zones(pos)
	if on:
		ids.append(id)
	else:
		ids.erase(id)
	set_launch_zones(pos, ids)


## Every cell of launcher `id`'s landing zone.
func launch_zone_cells(id: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for pos: Vector2i in launch_zones:
		if id in launch_zones[pos]:
			cells.append(pos)
	return cells


## Empties one layer of a cell: the tile in it, or a tile from another layer
## that covers it (clearing the solid layer over a belt takes the belt out).
func clear_layer(pos: Vector2i, layer: int) -> void:
	if not is_in_bounds(pos):
		return
	for other in Layer.size():
		if layer in covers(layers[other][pos.x][pos.y]):
			layers[other][pos.x][pos.y] = Tile.EMPTY
			configs.erase(Vector3i(pos.x, pos.y, other))


## The settings of the tile in `layer` at pos (a copy; empty if it has none).
func get_config(pos: Vector2i, layer: int) -> Dictionary:
	return (configs.get(Vector3i(pos.x, pos.y, layer), {}) as Dictionary).duplicate()


## Changes some settings of the configurable tile in `layer` at pos.
func set_config(pos: Vector2i, layer: int, changes: Dictionary) -> void:
	var key := Vector3i(pos.x, pos.y, layer)
	if configs.has(key):
		var tile := get_tile(pos, layer)
		configs[key] = (configs[key] as Dictionary).merged(normalized_config(tile, changes), true)


## Everything in a cell, all layers: [[tile, config], ...] by Layer, then
## its paint (at PAINT_INDEX) - to copy it somewhere else with set_cell.
func get_cell(pos: Vector2i) -> Array:
	var cell := []
	for layer in Layer.size():
		cell.append([get_tile(pos, layer), get_config(pos, layer)])
	cell.append(get_paint(pos))
	cell.append(get_launch_zones(pos))
	return cell


## Where a cell's paint is in get_cell's array.
const PAINT_INDEX := 3
## Where its launcher landing zones (ids) are.
const ZONES_INDEX := 4


## Makes the cell at pos what get_cell gave (everything in it replaced). A
## spawn in it is moved here (spawns are unique, see paint).
func set_cell(pos: Vector2i, cell: Array) -> void:
	if not is_in_bounds(pos):
		return
	set_tile(pos, Tile.EMPTY)
	for layer: int in [Layer.FLOOR, Layer.SOLID, Layer.EFFECT]:
		var entry: Array = cell[layer]
		if entry[0] != Tile.EMPTY:
			paint(pos, entry[0], entry[1])
	if cell.size() > PAINT_INDEX:
		set_paint(pos, cell[PAINT_INDEX])
	if cell.size() > ZONES_INDEX:
		set_launch_zones(pos, cell[ZONES_INDEX])

## Editor-style write: like set_tile, but spawn tiles are unique, so placing
## SPAWN_n removes any other SPAWN_n already on the map.
func paint(pos: Vector2i, tile: int, config: Dictionary = {}) -> void:
	if not is_in_bounds(pos):
		return
	if is_spawn(tile):
		var floors: Array[Array] = layers[Layer.FLOOR]
		for x in range(width):
			for y in range(height):
				if floors[x][y] == tile:
					floors[x][y] = Tile.EMPTY
	set_tile(pos, tile, config)


## Returns a copy resized to new_w x new_h. Overlapping tiles are kept.
func resized(new_w: int, new_h: int) -> LevelData:
	var result := LevelData.new(new_w, new_h)
	for layer in Layer.size():
		for x in range(mini(width, new_w)):
			for y in range(mini(height, new_h)):
				result.layers[layer][x][y] = layers[layer][x][y]
	for key: Vector3i in configs:
		if key.x < new_w and key.y < new_h:
			result.configs[key] = (configs[key] as Dictionary).duplicate()
	result.settings = settings.duplicate()
	result.extra_large = extra_large
	for pos: Vector2i in paints:
		if pos.x < new_w and pos.y < new_h:
			result.paints[pos] = (paints[pos] as Dictionary).duplicate()
	for pos: Vector2i in launch_zones:
		if pos.x < new_w and pos.y < new_h:
			result.launch_zones[pos] = (launch_zones[pos] as Array).duplicate()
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
		Tile.HARD_BLOCK, Tile.SOFT_BLOCK, Tile.WARP, Tile.POWERUP, Tile.BOMB_SPAWNER, Tile.GATE:
			return Layer.SOLID
		Tile.SPEED_MIST, Tile.POISON_MIST, Tile.DAZE_MIST, Tile.GAS_MIST, Tile.STORM_MIST:
			return Layer.EFFECT
	return Layer.FLOOR


## The layers a tile takes up: its own (layer_of), and for some more - a
## hole is the whole cell, a belt leaves no room to stand anything on it.
## EMPTY takes up none.
static func covers(tile: int) -> Array[int]:
	if tile == Tile.EMPTY:
		return []
	if tile == Tile.HOLE or is_bridge(tile):
		return [Layer.SOLID, Layer.FLOOR, Layer.EFFECT]
	if is_conveyor(tile):
		return [Layer.SOLID, Layer.FLOOR]
	return [layer_of(tile)]


## Turned `turns` quarter turns clockwise (negative: anticlockwise): belts
## and kick arrows point the new way; other tiles stay as they are.
static func rotated(tile: int, turns: int) -> int:
	var directions := CONVEYOR_DIRECTIONS if is_conveyor(tile) else ARROW_DIRECTIONS if is_arrow(tile) else {}
	if directions.is_empty():
		return tile
	var direction: Vector2i = directions[tile]
	for i in posmod(turns, 4):
		direction = Vector2i(-direction.y, direction.x)
	return directions.find_key(direction)


## A tile's settings turned with it `turns` quarter turns: a timed bridge
## goes over the other way after an odd number.
static func rotated_config(tile: int, config: Dictionary, turns: int) -> Dictionary:
	if tile != Tile.TIMED_BRIDGE or posmod(turns, 2) == 0:
		return config
	var turned := config.duplicate()
	turned["vertical"] = not bool(config.get("vertical", false))
	return turned


## Tiles that turn with R by their settings, not by being another tile.
static func turns_by_config(tile: int) -> bool:
	return tile == Tile.TIMED_BRIDGE


static func is_directional(tile: int) -> bool:
	return is_conveyor(tile) or is_arrow(tile)


## True for tiles with settings (see default_config).
static func is_configurable(tile: int) -> bool:
	return tile == Tile.TELEPORTER or tile == Tile.POWERUP or is_launcher(tile) or is_bridge(tile) \
		or tile == Tile.BOMB_SPAWNER or tile == Tile.GAS_VENT or tile == Tile.BUTTON or tile == Tile.GATE \
		or is_conveyor(tile)


## Tiles a button can be wired to (config "channel", 0: not wired): they act
## on their channel - a gate opens, a timed bridge or a bomb spawner does as
## its "wire_mode" says, the rest (vents, belts, teleporter pads, launchers,
## launch pads) work only while it's on. "invert": the other way round.
static func is_wireable(tile: int) -> bool:
	return tile in [Tile.TIMED_BRIDGE, Tile.BOMB_SPAWNER, Tile.GAS_VENT, Tile.TELEPORTER, Tile.LAUNCHER,
		Tile.PLAYER_LAUNCHER, Tile.GATE] or is_conveyor(tile)


## What a wired timed bridge / bomb spawner does with its channel (config
## "wire_mode"), the default first:
## - bridge: "up" - up while it's on (down while off), "down" - the other
##   way, "cycle" - its timer runs only while it's on,
## - spawner: "run" - goes through its sequence only while it's on, "round"
##   - once round its sequence each time it comes on.
const WIRE_MODES := {
	Tile.TIMED_BRIDGE: ["up", "down", "cycle"],
	Tile.BOMB_SPAWNER: ["run", "round"],
}
## How a button switches its channel (config "mode"), the default first:
## "hold" - on while pressed, "toggle" - each press switches it, "once" -
## on for good at the first press, "timer" - on while pressed and "time"
## seconds after.
const BUTTON_MODES: Array[String] = ["hold", "toggle", "once", "timer"]
## Highest channel (and gas vent zone) number.
const MAX_CHANNEL := 99
## Gas vent limits: tiles round it, seconds between puffs, tiles per puff.
const MIN_VENT_RADIUS := 0.5
const MAX_VENT_RADIUS := 10.0
const MIN_VENT_INTERVAL := 0.1
const MAX_VENT_INTERVAL := 60.0
const MAX_VENT_AMOUNT := 50
## Longest a button's timer can be (seconds).
const MAX_BUTTON_TIME := 120.0


## The wiring settings of a wireable tile: its channel, whether it acts the
## other way round, and (bridge, spawner) what it does.
static func _wire_config(tile: int) -> Dictionary:
	var wire := { "channel": 0, "invert": false }
	if WIRE_MODES.has(tile):
		wire["wire_mode"] = WIRE_MODES[tile][0]
	return wire


## The brittle and the timed bridge: floor over the void that can fall away
## into it (see Arena's bridges).
static func is_bridge(tile: int) -> bool:
	return tile == Tile.BRITTLE_BRIDGE or tile == Tile.TIMED_BRIDGE


## The bomb launcher and the player launch pad: both shoot into the landing
## zone with their id.
static func is_launcher(tile: int) -> bool:
	return tile == Tile.LAUNCHER or tile == Tile.PLAYER_LAUNCHER


## A configurable tile's settings before anyone changes them.
static func default_config(tile: int) -> Dictionary:
	var config := _own_config(tile)
	if is_wireable(tile):
		config.merge(_wire_config(tile))
	return config


static func _own_config(tile: int) -> Dictionary:
	match tile:
		Tile.TELEPORTER:
			return { "id": 1, "color": TELEPORTER_COLORS[0].to_html(false) }
		Tile.POWERUP:
			return { "type": 0 }
		Tile.LAUNCHER, Tile.PLAYER_LAUNCHER:
			return { "id": 1 }
		Tile.BRITTLE_BRIDGE:
			return { "style": BRIDGE_STYLES[tile][0], "custom": false, "delay": float(GameSettings.DEFAULTS.brittle_bridge_delay),
				"regrows": bool(GameSettings.DEFAULTS.brittle_bridge_regrows),
				"regrow_time": float(GameSettings.DEFAULTS.brittle_bridge_regrow_time) }
		Tile.TIMED_BRIDGE:
			return { "style": BRIDGE_STYLES[tile][0], "vertical": false, "custom": false, "up_time": float(GameSettings.DEFAULTS.timed_bridge_up_time),
				"down_time": float(GameSettings.DEFAULTS.timed_bridge_down_time), "offset": 0.0 }
		Tile.BOMB_SPAWNER:
			return { "sequence": BombSpawnerProgram.DEFAULT_SEQUENCE, "custom": false,
				"range": int(GameSettings.DEFAULTS.bomb_spawner_range),
				"fuse": float(GameSettings.DEFAULTS.bomb_spawner_fuse) }
		Tile.GAS_VENT:
			return { "zone": 0, "radius": 2.0, "interval": 1.0, "amount": 1 }
		Tile.BUTTON:
			return { "channel": 1, "mode": BUTTON_MODES[0], "time": 3.0, "style": BUTTON_STYLES[0] }
		Tile.GATE:
			return { "channel": 1, "style": GATE_STYLES[0] }
	return {}


## How a bridge can look (config "style", see BridgeLooks), the default first.
const BRIDGE_STYLES := {
	Tile.BRITTLE_BRIDGE: ["hover", "slab", "glass"],
	Tile.TIMED_BRIDGE: ["shutter", "light"],
}
## How a gate and a button can look (config "style", see GateTile and
## ButtonTile), the default first.
const GATE_STYLES: Array[String] = ["portcullis", "doors", "shutter", "field"]
const BUTTON_STYLES: Array[String] = ["arcade", "mushroom", "rune"]


## The looks a tile can have (config "style"; [] if it has none), the
## default first.
static func styles_of(tile: int) -> Array:
	if tile == Tile.GATE:
		return GATE_STYLES
	if tile == Tile.BUTTON:
		return BUTTON_STYLES
	return BRIDGE_STYLES.get(tile, [])
## Longest time a bridge setting can be (seconds).
const MAX_BRIDGE_TIME := 120.0
## Shortest time a timed bridge stays up or down (seconds).
const MIN_BRIDGE_PHASE := 0.25
## A bomb spawner's own bombs: fire range and fuse (seconds) limits.
const MAX_SPAWNER_RANGE := 20
const MIN_SPAWNER_FUSE := 0.5
const MAX_SPAWNER_FUSE := 10.0


## Settings as they're kept (JSON gives numbers as floats, colors as text):
## only the tile's own keys, ids and types as whole numbers in range.
static func normalized_config(tile: int, config: Dictionary) -> Dictionary:
	var result := {}
	for key: String in default_config(tile):
		if not config.has(key):
			continue
		var value: Variant = config[key]
		match key:
			"id":
				result[key] = clampi(int(value), 0, MAX_TELEPORTER_ID)
			"channel", "zone":
				result[key] = clampi(int(value), 0, MAX_CHANNEL)
			"invert":
				result[key] = value == true
			"wire_mode":
				result[key] = str(value) if str(value) in WIRE_MODES[tile] else WIRE_MODES[tile][0]
			"mode":
				result[key] = str(value) if str(value) in BUTTON_MODES else BUTTON_MODES[0]
			"time":
				result[key] = clampf(float(value), 0.1, MAX_BUTTON_TIME)
			"radius":
				result[key] = clampf(float(value), MIN_VENT_RADIUS, MAX_VENT_RADIUS)
			"interval":
				result[key] = clampf(float(value), MIN_VENT_INTERVAL, MAX_VENT_INTERVAL)
			"amount":
				result[key] = clampi(int(value), 1, MAX_VENT_AMOUNT)
			"type":
				result[key] = maxi(int(value), 0)
			"color":
				result[key] = (value as Color).to_html(false) if value is Color else str(value)
			"custom", "regrows", "vertical":
				result[key] = value == true
			"delay", "regrow_time", "offset":
				result[key] = clampf(float(value), 0.0, MAX_BRIDGE_TIME)
			"up_time", "down_time":
				result[key] = clampf(float(value), MIN_BRIDGE_PHASE, MAX_BRIDGE_TIME)
			"style":
				var styles := styles_of(tile)
				if not styles.is_empty():
					result[key] = str(value) if str(value) in styles else styles[0]
			"sequence":
				result[key] = str(value).left(BombSpawnerProgram.MAX_LENGTH)
			"range":
				result[key] = clampi(int(value), 1, MAX_SPAWNER_RANGE)
			"fuse":
				result[key] = clampf(float(value), MIN_SPAWNER_FUSE, MAX_SPAWNER_FUSE)
	return result


## True if the tile has the TileFlag.
static func has_flag(tile: int, flag: TileFlag) -> bool:
	return int(TILE_FLAGS.get(tile, 0)) & flag != 0


static func is_mist(tile: int) -> bool:
	return tile in [Tile.SPEED_MIST, Tile.POISON_MIST, Tile.DAZE_MIST, Tile.GAS_MIST, Tile.STORM_MIST]


static func is_spawn(tile: int) -> bool:
	return tile >= Tile.SPAWN_1 and tile <= Tile.SPAWN_8


static func is_conveyor(tile: int) -> bool:
	return CONVEYOR_DIRECTIONS.has(tile)


static func is_arrow(tile: int) -> bool:
	return ARROW_DIRECTIONS.has(tile)


static func is_teleporter(tile: int) -> bool:
	return tile >= Tile.TELEPORTER and tile <= Tile.TELEPORTER_4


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
			columns.append(Array(layers[layer][x]).duplicate())  # a copy: not changed by later edits
		out[LAYER_KEYS[layer]] = columns
	var entries: Array = []
	var keys := configs.keys()
	keys.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return [a.y, a.x, a.z] < [b.y, b.x, b.z])
	for key: Vector3i in keys:
		var config: Dictionary = configs[key]
		var tile := get_tile(Vector2i(key.x, key.y), key.z)
		if is_wireable(tile):
			# Not wired: no need to say so (an unwired belt says nothing).
			var defaults := default_config(tile)
			for wire_key: String in _wire_config(tile):
				if config.get(wire_key) == defaults.get(wire_key):
					config = config.duplicate()
					config.erase(wire_key)
		if config.is_empty():
			continue
		var entry := { "x": key.x, "y": key.y, "layer": LAYER_KEYS[key.z] }
		entry.merge(config)
		entries.append(entry)
	out["config"] = entries
	if not settings.is_empty():
		out["settings"] = settings.duplicate()
	if extra_large:
		out["extra_large"] = true
	if not paints.is_empty():
		var painted: Array = []
		var cells := paints.keys()
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return [a.y, a.x] < [b.y, b.x])
		for pos: Vector2i in cells:
			painted.append({ "x": pos.x, "y": pos.y }.merged(paints[pos]))
		out["paint"] = painted
	if not launch_zones.is_empty():
		var zones: Array = []
		var cells := launch_zones.keys()
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return [a.y, a.x] < [b.y, b.x])
		for pos: Vector2i in cells:
			zones.append({ "x": pos.x, "y": pos.y, "ids": (launch_zones[pos] as Array).duplicate() })
		out["launch_zones"] = zones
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
	for entry: Variant in data.get("config", []):
		if entry is Dictionary:
			var layer: Variant = LAYER_KEYS.find_key(entry.get("layer", ""))
			if layer != null:
				level.set_config(Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1))), layer, entry)
	var rules: Variant = data.get("settings", {})
	if rules is Dictionary:
		level.settings = level_settings(rules)
	level.extra_large = data.get("extra_large", false) == true
	for entry: Variant in data.get("paint", []):
		if entry is Dictionary:
			level.set_paint(Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1))), entry)
	for entry: Variant in data.get("launch_zones", []):
		if entry is Dictionary and entry.get("ids") is Array:
			level.set_launch_zones(Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1))), entry["ids"])
	return level


## The match rules in `rules` a level may bring along: only match-rule keys
## (not e.g. a player's volume), each value of the setting's type (JSON
## numbers come as floats). Anything else is dropped.
static func level_settings(rules: Dictionary) -> Dictionary:
	var allowed := SettingsCatalog.keys(SettingsCatalog.MATCH)
	var result := {}
	rules = GameSettings.upgrade_rules(rules)
	for key: Variant in rules:
		if key is String and key in allowed:
			var value: Variant = GameSettings.typed_value(key, rules[key])
			if value != null:
				result[key] = value
	return result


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
