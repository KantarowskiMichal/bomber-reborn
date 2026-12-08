class_name TestLevel
## The "Test Arena" sandbox: a large, open level with an area for every kind
## of tile, two rows each with one of every power-up, every curse, every
## blessing and every item. Handy for trying mechanics quickly.
##
## Four columns of areas in three bands, open lanes all round and between:
##   top:     ice under speed mist, a belt loop, holes, an ice rink with a
##            hole in the middle
##   middle:  sticky goo and a lane with kick arrows at both ends; a warp
##            field between crates on ice, and crates in poison mist round
##            a pillar; two crossed teleporter pairs and an L-shaped warp
##            field between another pair; a classic grid of pillars and
##            crates
##   bottom:  a pillar maze in poison mist; a ring of kick arrows round a
##            launcher (bombs go round and round); a belt into a hole and a
##            belt into a launcher; a race track round a wall in speed mist
##   the lane under the bottom band: three pads that send you to one of the
##            others at random (NETWORK)
## Players start in the default spots (corners and edges), which are open.
## The two lanes across the middle (CURSE_ROWS) hold the curses.

## Drawing key: # wall, s crate, . floor, o hole, i ice, g goo, w warp,
## ^ v < > belts, ↑ ↓ ← → kick arrows, A B C D teleporter pads, L launchers.
const ROWS: Array[String] = [
	"#####################################",
	"#...................................#",
	"#...................................#",
	"#...................................#",
	"#...................................#",
	"#..iiiiiii.>>>>>>v.ooo.ooo.iiiiiii..#",
	"#..iiiiiii.^.....v.o.....o.iiioiii..#",
	"#..iiiiiii.^<<<<<<.ooo.ooo.iiiiiii..#",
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
	"#...................................#",
	"#...................................#",
	"#...................................#",
	"#####################################",
]

const SYMBOLS := {
	".": LevelData.Tile.EMPTY, "#": LevelData.Tile.HARD_BLOCK, "s": LevelData.Tile.SOFT_BLOCK,
	"o": LevelData.Tile.HOLE, "i": LevelData.Tile.ICE, "g": LevelData.Tile.STICKY, "w": LevelData.Tile.WARP,
	"^": LevelData.Tile.CONVEYOR_UP, "v": LevelData.Tile.CONVEYOR_DOWN,
	"<": LevelData.Tile.CONVEYOR_LEFT, ">": LevelData.Tile.CONVEYOR_RIGHT,
	"↑": LevelData.Tile.ARROW_UP, "↓": LevelData.Tile.ARROW_DOWN,
	"←": LevelData.Tile.ARROW_LEFT, "→": LevelData.Tile.ARROW_RIGHT,
	"A": LevelData.Tile.TELEPORTER, "B": LevelData.Tile.TELEPORTER_2,
	"C": LevelData.Tile.TELEPORTER_3, "D": LevelData.Tile.TELEPORTER_4,
	"L": LevelData.Tile.LAUNCHER,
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
]

const ALL_ITEMS: Array[Powerup.Type] = [
	Powerup.Type.ITEM_MEGA_BOMB, Powerup.Type.ITEM_LASER, Powerup.Type.ITEM_ORBITAL, Powerup.Type.ITEM_PANIC,
	Powerup.Type.ITEM_TELEPORT, Powerup.Type.ITEM_REMOTE_BOMB, Powerup.Type.ITEM_MINE, Powerup.Type.ITEM_SWAP,
	Powerup.Type.ITEM_SHOCKWAVE, Powerup.Type.ITEM_CURSE_GRENADE, Powerup.Type.ITEM_DECOY, Powerup.Type.ITEM_PORTAL,
	Powerup.Type.ITEM_SMOKE, Powerup.Type.ITEM_VOID_BOMB,
]


## Tiles laid in another layer over (or under) what ROWS draws: [area, tile].
const LAYERS: Array[Array] = [
	[Rect2i(3, 5, 7, 3), LevelData.Tile.SPEED_MIST],
	[Rect2i(11, 13, 7, 3), LevelData.Tile.POISON_MIST],
	[Rect2i(11, 9, 1, 3), LevelData.Tile.ICE],
	[Rect2i(17, 9, 1, 3), LevelData.Tile.ICE],
	[Rect2i(3, 17, 7, 3), LevelData.Tile.POISON_MIST],
	[Rect2i(27, 17, 7, 3), LevelData.Tile.SPEED_MIST],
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
	return level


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
## launcher), goes a tile further in.
static func _spawn_row(arena: Arena, types: Array[Powerup.Type], rows: Array) -> void:
	var first := (WIDTH - types.size() * 2) / 2 + 1
	var starts := arena.get_spawn_cells(8)
	for y: int in rows:
		for i in types.size():
			var pos := Vector2i(first + i * 2, y)
			if pos in starts or arena.get_cell_type(pos) != Arena.CellType.EMPTY:
				pos.y += 1 if y < HEIGHT / 2 else -1
			if arena.get_cell_type(pos) == Arena.CellType.EMPTY and pos not in starts:
				arena.spawn_powerup(pos, types[i])
