class_name TestLevel
## The "Test Arena" sandbox: a large, open level with an area for every kind
## of tile, two rows each with one of every power-up, every curse, every
## blessing and every item. Handy for trying mechanics quickly.
##
## Four columns of areas in three bands, open lanes all round and between:
##   top:     ice under speed mist, a belt loop, holes (bridged by a
##            brittle and a timed bridge), an ice rink with a hole in the
##            middle
##   middle:  sticky goo and a lane with kick arrows at both ends; a warp
##            field between crates on ice, and crates in poison mist round
##            a pillar; two crossed teleporter pairs and an L-shaped warp
##            field between another pair; a classic grid of pillars and
##            crates
##   bottom:  a pillar maze in poison mist; a ring of kick arrows round a
##            launcher (bombs go round and round); a belt into a hole and a
##            belt into a launcher; a race track round a wall in speed mist
##   bottom right: a player launch pad (it flings you anywhere), and a bomb
##            spawner and a gas vent over it, wired to a button (each press:
##            one round of the spawner; the vent puffs while it's held)
##   the lane under the bottom band: three pads that send you to one of the
##            others at random (NETWORK)
## Players start in the default spots (corners and edges), which are open.
## The two lanes across the middle (CURSE_ROWS) hold the curses.

## Drawing key: # wall, s crate, . floor, o hole, i ice, g goo, w warp,
## ^ v < > belts, ↑ ↓ ← → kick arrows, A B C D teleporter pads, L launchers,
## J player launch pads, b brittle bridge, t timed bridge, X bomb spawner
## (going through SMALL_SPAWNER_SEQUENCE), V gas vent, P button, G gate -
## wired as WIRING says.
const ROWS: Array[String] = [
	"#####################################",
	"#...................................#",
	"#...................................#",
	"#...................................#",
	"#...................................#",
	"#..iiiiiii.>>>>>>v.ooobooo.iiiiiii..#",
	"#..iiiiiii.^.....v.o.....o.iiioiii..#",
	"#..iiiiiii.^<<<<<<.oootooo.iiiiiii..#",
	"#...................................#",
	"#..ggggggg.s.www.s.A.....B.s.sss.s..#",
	"#..ggggggg.s.www.s..........#s#s#...#",
	"#..ggggggg.s.www.s.B.....A.sssssss..#",
	"#..........................s#s#s#s..#",
	"#..→.....←.ss.#.ss.C.www.C.sssssss..#",
	"#..........s.....s....w.....#s#s#...#",
	"#..↑.....↓.ss.#.ss.D.....D.s.sss.s..#",
	"#...................................#",
	"#.....#....→.....↓.>>>>>>o..........#",
	"#...#...#.....L.............#####...#",
	"#.....#....↑.....←.L<<<<<<..........#",
	"#...................................#",
	"#.............................J..V..#",
	"#..............................P.X..#",
	"#...................................#",
	"#####################################",
]

## What the test arenas' bomb spawners do: random sides, random kick /
## throw / nothing, random waits - a bit of everything. The small one's
## only opens upwards (its other sides are near where players start).
const SPAWNER_SEQUENCE := "open random 2 1s; arm random 0.5s; fire 0.5s; close all 1s & arm none 1s; wait 2-4s"
const SMALL_SPAWNER_SEQUENCE := "open U 1s; arm random 0.5s; fire 0.5s; close U 1s & arm none 1s; wait 2-4s"

const SYMBOLS := {
	".": LevelData.Tile.EMPTY, "#": LevelData.Tile.HARD_BLOCK, "s": LevelData.Tile.SOFT_BLOCK,
	"o": LevelData.Tile.HOLE, "i": LevelData.Tile.ICE, "g": LevelData.Tile.STICKY, "w": LevelData.Tile.WARP,
	"^": LevelData.Tile.CONVEYOR_UP, "v": LevelData.Tile.CONVEYOR_DOWN,
	"<": LevelData.Tile.CONVEYOR_LEFT, ">": LevelData.Tile.CONVEYOR_RIGHT,
	"↑": LevelData.Tile.ARROW_UP, "↓": LevelData.Tile.ARROW_DOWN,
	"←": LevelData.Tile.ARROW_LEFT, "→": LevelData.Tile.ARROW_RIGHT,
	"A": LevelData.Tile.TELEPORTER, "B": LevelData.Tile.TELEPORTER_2,
	"C": LevelData.Tile.TELEPORTER_3, "D": LevelData.Tile.TELEPORTER_4,
	"L": LevelData.Tile.LAUNCHER, "J": LevelData.Tile.PLAYER_LAUNCHER,
	"b": LevelData.Tile.BRITTLE_BRIDGE, "t": LevelData.Tile.TIMED_BRIDGE,
	"X": LevelData.Tile.BOMB_SPAWNER,
	"V": LevelData.Tile.GAS_VENT, "P": LevelData.Tile.BUTTON, "G": LevelData.Tile.GATE,
}

## How the test arena's buttons are wired: cell -> its settings.
const WIRING := {
	Vector2i(31, 22): { "channel": 1 },
	Vector2i(33, 22): { "channel": 1, "wire_mode": "round" },
	Vector2i(33, 21): { "channel": 1, "radius": 1.0, "interval": 0.4 },
}

const WIDTH := 37
const HEIGHT := 25
## The open lanes the curses lie on.
const CURSE_ROWS: Array[int] = [8, 16]
## Teleporter pads with one id, more than two of them: each sends you to
## one of the others at random.
const NETWORK: Array[Vector2i] = [Vector2i(3, 20), Vector2i(18, 20), Vector2i(33, 20)]
const NETWORK_CONFIG := { "id": 5, "color": "b36bff" }

const ALL_POWERUPS: Array[Powerup.Type] = [
	Powerup.Type.EXTRA_BOMB,
	Powerup.Type.KICK,
	Powerup.Type.FIRE_RANGE,
	Powerup.Type.SPEED,
	Powerup.Type.THROW,
	Powerup.Type.RADAR,
	Powerup.Type.PIERCE,
	Powerup.Type.SUPERBOMB,
	Powerup.Type.MAX_FIRE,
	Powerup.Type.LIFE,
	Powerup.Type.CLONE,
]

const ALL_CURSES: Array[Powerup.Type] = [
	Powerup.Type.CURSE_SPEED, Powerup.Type.CURSE_INVERT, Powerup.Type.CURSE_BOMBS, Powerup.Type.CURSE_BLIND,
	Powerup.Type.CURSE_EMP, Powerup.Type.CURSE_SLUGGISH, Powerup.Type.CURSE_SLIPPERY, Powerup.Type.CURSE_AUTORUN,
	Powerup.Type.CURSE_SLOW_RELOAD, Powerup.Type.CURSE_LEAKY, Powerup.Type.CURSE_PARANOIA,
]

const ALL_BLESSINGS: Array[Powerup.Type] = [
	Powerup.Type.BLESS_CHOMP,
	Powerup.Type.BLESS_GHOST,
	Powerup.Type.BLESS_MAX_FIRE,
	Powerup.Type.BLESS_FRENZY,
	Powerup.Type.BLESS_PIERCE,
	Powerup.Type.BLESS_LUCKY,
	Powerup.Type.BLESS_JUGGERNAUT,
	Powerup.Type.BLESS_TIME_STOP,
	Powerup.Type.BLESS_BLINK,
	Powerup.Type.BLESS_MAGNET,
	Powerup.Type.BLESS_SAPPER,
	Powerup.Type.BLESS_SUPERBOMB,
	Powerup.Type.BLESS_FORCE_FIELD,
]

const ALL_ITEMS: Array[Powerup.Type] = [
	Powerup.Type.ITEM_MEGA_BOMB, Powerup.Type.ITEM_LASER, Powerup.Type.ITEM_ORBITAL, Powerup.Type.ITEM_PANIC,
	Powerup.Type.ITEM_TELEPORT, Powerup.Type.ITEM_REMOTE_BOMB, Powerup.Type.ITEM_MINE, Powerup.Type.ITEM_SWAP,
	Powerup.Type.ITEM_SHOCKWAVE, Powerup.Type.ITEM_CURSE_GRENADE, Powerup.Type.ITEM_DECOY, Powerup.Type.ITEM_PORTAL,
	Powerup.Type.ITEM_SMOKE, Powerup.Type.ITEM_VOID_BOMB, Powerup.Type.ITEM_SUPPLY_DROP, Powerup.Type.ITEM_GAS_VENT,
]


## Tiles laid in another layer over (or under) what ROWS draws: [area, tile].
const LAYERS: Array[Array] = [
	[Rect2i(3, 5, 7, 3), LevelData.Tile.SPEED_MIST],
	[Rect2i(11, 13, 7, 3), LevelData.Tile.POISON_MIST],
	[Rect2i(11, 9, 1, 3), LevelData.Tile.ICE],
	[Rect2i(17, 9, 1, 3), LevelData.Tile.ICE],
	[Rect2i(3, 17, 7, 3), LevelData.Tile.POISON_MIST],
	[Rect2i(27, 17, 7, 3), LevelData.Tile.SPEED_MIST],
	[Rect2i(3, 21, 7, 3), LevelData.Tile.DAZE_MIST],
	[Rect2i(11, 21, 7, 3), LevelData.Tile.GAS_MIST],
	[Rect2i(19, 21, 7, 3), LevelData.Tile.STORM_MIST],
]


static func create() -> LevelData:
	var level := LevelData.new(WIDTH, HEIGHT)
	for y in HEIGHT:
		for x in WIDTH:
			level.set_tile(Vector2i(x, y), SYMBOLS[ROWS[y][x]])
	for entry in LAYERS:
		var area: Rect2i = entry[0]
		for x in range(area.position.x, area.end.x):
			for y in range(area.position.y, area.end.y):
				level.set_tile(Vector2i(x, y), entry[1])
	for pad in NETWORK:
		level.set_tile(pad, LevelData.Tile.TELEPORTER, NETWORK_CONFIG)
	_set_spawner_sequences(level, SMALL_SPAWNER_SEQUENCE)
	_set_bridge_ways(level)
	_set_configs(level, WIRING)
	return level


## Sets each cell's configurable tile up (cell -> settings).
static func _set_configs(level: LevelData, settings: Dictionary) -> void:
	for cell: Vector2i in settings:
		for layer in LevelData.Layer.size():
			if LevelData.is_configurable(level.get_tile(cell, layer)):
				level.set_config(cell, layer, settings[cell])


## Every bomb spawner in the level goes through `sequence`.
## Timed bridges go over up-down where the void's at their sides.
static func _set_bridge_ways(level: LevelData) -> void:
	for x in level.width:
		for y in level.height:
			var cell := Vector2i(x, y)
			if level.get_tile(cell, LevelData.Layer.FLOOR) != LevelData.Tile.TIMED_BRIDGE:
				continue
			var void_at := func(offset: Vector2i) -> bool:
				return level.is_in_bounds(cell + offset) and level.get_tile(cell + offset, LevelData.Layer.FLOOR) == LevelData.Tile.HOLE
			if (void_at.call(Vector2i.LEFT) or void_at.call(Vector2i.RIGHT)) \
					and not (void_at.call(Vector2i.UP) or void_at.call(Vector2i.DOWN)):
				level.set_config(cell, LevelData.Layer.FLOOR, { "vertical": true })


static func _set_spawner_sequences(level: LevelData, sequence: String) -> void:
	for x in level.width:
		for y in level.height:
			if level.get_tile(Vector2i(x, y), LevelData.Layer.SOLID) == LevelData.Tile.BOMB_SPAWNER:
				level.set_config(Vector2i(x, y), LevelData.Layer.SOLID, { "sequence": sequence })


## Places one of each power-up in a row near the top and near the bottom,
## in the middle - one of each blessing in a row next to each (nearer the
## middle), one of each item next to each (nearer the edge) - and one of
## each curse on the two open lanes across the middle.
static func spawn_powerups(arena: Arena) -> void:
	_spawn_row(arena, ALL_POWERUPS, [2, HEIGHT - 3])
	_spawn_row(arena, ALL_BLESSINGS, [3, HEIGHT - 4])
	_spawn_row(arena, ALL_ITEMS, [1, HEIGHT - 2])
	_spawn_row(arena, ALL_CURSES, CURSE_ROWS)


## One of each of `types`, every other tile, centered, on each row in `rows`
## - one that would be on a player's start tile, or a tile taken (a
## launcher), goes a tile further in (or, taken too, beside it).
static func _spawn_row(arena: Arena, types: Array[Powerup.Type], rows: Array) -> void:
	var first := (WIDTH - types.size() * 2) / 2 + 1
	var starts := arena.get_spawn_cells(8)
	for y: int in rows:
		for i in types.size():
			var pos := Vector2i(first + i * 2, y)
			var inward := Vector2i(0, 1 if y < HEIGHT / 2 else -1)
			for spot: Vector2i in [pos, pos + inward, pos + Vector2i.RIGHT, pos + Vector2i.LEFT]:
				if arena.get_cell_type(spot) == Arena.CellType.EMPTY and spot not in starts:
					arena.spawn_powerup(spot, types[i])
					break


# =============================================================================
# THE LARGE TEST ARENA
# =============================================================================
# Extra large (LevelData.extra_large): played solo, the camera follows the
# player. They start in the middle of the pickup hall - one of every
# pickup in rows above and below them - with an area for every kind of tile
# all round, each with room to try it in, and still dummies in the corners
# (see Game.large_test) to blow up, and for the radar to point to.
#
#   top:     an ice rink (speed mist over its top) with a hole in it; a belt
#            loop round some crates; a field of holes; sticky goo and a lane
#            with kick arrows at both ends
#   middle:  wired buttons (top left: see LARGE_WIRING); crossed teleporter
#            pairs, and two more across a wall (left); the pickup hall; warp
#            fields beside crates, and an L of them (right)
#   bottom:  a pillar maze in poison mist; a ring of kick arrows round a
#            launcher; a belt into a hole and a belt into a launcher (and a
#            player launch pad and a bomb spawner between them); a classic
#            grid of pillars and crates
#   the lane over the bottom band: a race lane in speed mist; the lane under
#            it: three pads that send you to one of the others (NETWORK)

const LARGE_WIDTH := 61
const LARGE_HEIGHT := 45
## Where the player starts (the middle of the pickup hall), and the dummies.
const LARGE_START := Vector2i(30, 22)
const LARGE_DUMMIES: Array[Vector2i] = [Vector2i(1, 1), Vector2i(59, 1), Vector2i(1, 43), Vector2i(59, 43)]
## The pickup hall's rows: items, blessings and power-ups above the start,
## curses below (a step further off, so they're not walked into).
const LARGE_ROWS := { "items": 17, "blessings": 18, "powerups": 19, "curses": 26 }
const LARGE_NETWORK: Array[Vector2i] = [Vector2i(10, 42), Vector2i(30, 42), Vector2i(50, 42)]

## [top-left corner, drawing] - drawn with SYMBOLS, on open floor.
const LARGE_AREAS: Array[Array] = [
	[Vector2i(3, 3), [
		"iiiiiiiiiii",
		"iiiiiiiiiii",
		"iiiiiiiiiii",
		"iiiiioiiiii",
		"iiiiiiiiiii",
		"iiiiiiiiiii",
		"iiiiiiiiiii",
	]],
	[Vector2i(18, 3), [
		">>>>>>>>>>v",
		"^.........v",
		"^..s...s..v",
		"^.........v",
		"^..s...s..v",
		"^.........v",
		"^<<<<<<<<<<",
	]],
	[Vector2i(33, 3), [
		"oooboootooo",
		"o.........o",
		"o..o...o..o",
		"...........",
		"o..o...o..o",
		"o.........o",
		"oooboootooo",
	]],
	[Vector2i(48, 3), [
		"gggggggggg",
		"gggggggggg",
		"gggggggggg",
		"..........",
		"→........←",
		"..........",
		"↑........↓",
	]],
	[Vector2i(3, 11), [
		"P.#G#.P.oto",
		"...........",
		"P...V.P..X.",
	]],
	[Vector2i(3, 15), [
		"A.........B",
		"...........",
		"...........",
		"B.........A",
		"...........",
		"...........",
		".....#.....",
		"C....#....C",
		".....#.....",
		"...........",
		"D.........D",
	]],
	[Vector2i(47, 15), [
		".s.www.s...",
		".s.www.s...",
		".s.www.s...",
		"...........",
		"...........",
		"...www.....",
		"...www.....",
		"...www.....",
		"...wwwwwww.",
		"...wwwwwww.",
		"...wwwwwww.",
	]],
	[Vector2i(3, 31), [
		"...........",
		".#.#.#.#.#.",
		"...........",
		".#.#.#.#.#.",
		"...........",
		".#.#.#.#.#.",
		"...........",
		".#.#.#.#.#.",
		"...........",
	]],
	[Vector2i(18, 31), [
		"...........",
		"..→.....↓..",
		"...........",
		".....L.....",
		"...........",
		"..↑.....←..",
		"...........",
	]],
	[Vector2i(33, 31), [
		"...........",
		">>>>>>>>o..",
		"...........",
		"..X.....J..",
		"...........",
		"L<<<<<<<<..",
		"...........",
	]],
	[Vector2i(48, 31), [
		"ssssssssss",
		"s#s#s#s#ss",
		"ssssssssss",
		"s#s#s#s#ss",
		"ssssssssss",
		"s#s#s#s#ss",
		"ssssssssss",
		"s#s#s#s#ss",
		"ssssssssss",
	]],
]

## The wiring corner's buttons and what they switch: a button opening a
## gate while held, one putting a bridge up and down a press at a time,
## one setting a vent going for a while, and one sending a spawner once
## round its sequence a press.
const LARGE_WIRING := {
	Vector2i(3, 11): { "channel": 1 },
	Vector2i(6, 11): { "channel": 1 },
	Vector2i(9, 11): { "channel": 2, "mode": "toggle" },
	Vector2i(12, 11): { "channel": 2, "wire_mode": "up" },
	Vector2i(3, 13): { "channel": 3, "mode": "timer", "time": 5.0 },
	Vector2i(7, 13): { "channel": 3, "radius": 1.5, "interval": 0.3 },
	Vector2i(9, 13): { "channel": 4 },
	Vector2i(12, 13): { "channel": 4, "wire_mode": "round" },
}

## Mists over the areas: [area, tile].
const LARGE_LAYERS: Array[Array] = [
	[Rect2i(3, 3, 11, 3), LevelData.Tile.SPEED_MIST],
	[Rect2i(3, 31, 11, 9), LevelData.Tile.POISON_MIST],
	[Rect2i(16, 29, 29, 1), LevelData.Tile.SPEED_MIST],
	[Rect2i(18, 11, 11, 3), LevelData.Tile.DAZE_MIST],
	[Rect2i(33, 11, 11, 3), LevelData.Tile.GAS_MIST],
	[Rect2i(48, 11, 10, 3), LevelData.Tile.STORM_MIST],
]


static func create_large() -> LevelData:
	var level := LevelData.new(LARGE_WIDTH, LARGE_HEIGHT)
	level.extra_large = true
	for x in LARGE_WIDTH:
		for y in LARGE_HEIGHT:
			if x == 0 or y == 0 or x == LARGE_WIDTH - 1 or y == LARGE_HEIGHT - 1:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)
	for area: Array in LARGE_AREAS:
		var corner: Vector2i = area[0]
		var rows: Array = area[1]
		for y in rows.size():
			for x in (rows[y] as String).length():
				var tile: int = SYMBOLS[rows[y][x]]
				if tile != LevelData.Tile.EMPTY:
					level.set_tile(corner + Vector2i(x, y), tile)
	for entry in LARGE_LAYERS:
		var rect: Rect2i = entry[0]
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				level.set_tile(Vector2i(x, y), entry[1])
	for pad in LARGE_NETWORK:
		level.set_tile(pad, LevelData.Tile.TELEPORTER, NETWORK_CONFIG)
	_set_spawner_sequences(level, SPAWNER_SEQUENCE)
	_set_bridge_ways(level)
	_set_configs(level, LARGE_WIRING)
	level.set_tile(LARGE_START, LevelData.Tile.SPAWN_1)
	for i in LARGE_DUMMIES.size():
		level.set_tile(LARGE_DUMMIES[i], LevelData.Tile.SPAWN_2 + i)
	return level


## One of every pickup in the hall (see LARGE_ROWS), every other tile,
## centered on the start.
static func spawn_large_powerups(arena: Arena) -> void:
	for kind: String in LARGE_ROWS:
		var types: Array[Powerup.Type] = { "items": ALL_ITEMS, "blessings": ALL_BLESSINGS,
			"powerups": ALL_POWERUPS, "curses": ALL_CURSES }[kind]
		var first := LARGE_START.x - types.size() + 1
		for i in types.size():
			arena.spawn_powerup(Vector2i(first + i * 2, LARGE_ROWS[kind]), types[i])
