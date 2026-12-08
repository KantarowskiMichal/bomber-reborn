class_name TestLevel
## The "Test Arena" sandbox: a large, open level with an area for every kind
## of tile, two rows with one of each power-up and curse, and two rows with
## one of each blessing. Handy for trying mechanics quickly.
##
##   left:   ice, sticky goo, and a lane with kick arrows at both ends
##   middle: a belt loop, a warp field between crates, crates and pillars
##   right:  holes, two crossed teleporter pairs, an L-shaped warp field
##           between another pair of pads
##   bottom corners: bomb launchers
##   layered on top (LAYERS): speed mist over the ice, poison mist over the
##   crates round the middle pillar, and ice under the crates by the warp
## Players start in the default spots (corners and edges), which are open.

## Drawing key: # wall, s crate, . floor, o hole, i ice, g goo, w warp,
## ^ v < > belts, ↑ ↓ ← → kick arrows, A B C D teleporter pads, L launchers.
const ROWS: Array[String] = [
	"#############################",
	"#...........................#",
	"#...........................#",
	"#...........................#",
	"#..iiiiiii.>>>>>>v.ooo.ooo..#",
	"#..iiiiiii.^.....v.o.....o..#",
	"#..iiiiiii.^<<<<<<.ooo.ooo..#",
	"#...........................#",
	"#..ggggggg.s.www.s.A.....B..#",
	"#..ggggggg.s.www.s..........#",
	"#..ggggggg.s.www.s.B.....A..#",
	"#...........................#",
	"#..→.....←.ss.#.ss.C.www.C..#",
	"#..........s.....s...w......#",
	"#..↑.....↓.ss.#.ss.D.....D..#",
	"#...........................#",
	"#...........................#",
	"#....L.................L....#",
	"#############################",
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

const WIDTH := 29
const HEIGHT := 19

const ALL_POWERUPS: Array[Powerup.Type] = [
	Powerup.Type.EXTRA_BOMB,
	Powerup.Type.KICK,
	Powerup.Type.FIRE_RANGE,
	Powerup.Type.SPEED,
	Powerup.Type.THROW,
	Powerup.Type.CURSE_SPEED,
	Powerup.Type.CURSE_INVERT,
	Powerup.Type.CURSE_BOMBS,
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


## Tiles laid in another layer over (or under) what ROWS draws: [area, tile].
const LAYERS: Array[Array] = [
	[Rect2i(3, 4, 7, 3), LevelData.Tile.SPEED_MIST],
	[Rect2i(11, 12, 7, 3), LevelData.Tile.POISON_MIST],
	[Rect2i(11, 8, 1, 3), LevelData.Tile.ICE],
	[Rect2i(17, 8, 1, 3), LevelData.Tile.ICE],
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
	return level


## Places one of each power-up and curse in a row near the top and near
## the bottom, in the middle - and one of each blessing in a row next to
## each (nearer the middle).
static func spawn_powerups(arena: Arena) -> void:
	_spawn_row(arena, ALL_POWERUPS, [2, HEIGHT - 3])
	_spawn_row(arena, ALL_BLESSINGS, [3, HEIGHT - 4])


## One of each of `types`, every other tile, centered, on each row in `rows`
## - not on a player's start tile (that one is left out).
static func _spawn_row(arena: Arena, types: Array[Powerup.Type], rows: Array) -> void:
	var first := (WIDTH - types.size() * 2) / 2 + 1
	var starts := arena.get_spawn_cells(8)
	for y: int in rows:
		for i in types.size():
			var pos := Vector2i(first + i * 2, y)
			if arena.get_cell_type(pos) == Arena.CellType.EMPTY and pos not in starts:
				arena.spawn_powerup(pos, types[i])
