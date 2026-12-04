class_name ArenaGenerator
## Builds random "classic" arenas as LevelData. Pure logic - no nodes - so it
## can be unit tested with a seeded RandomNumberGenerator.
##
## Layout:
## - a border of hard blocks,
## - hard block pillars at every even (x, y),
## - a small safe zone around every spawn point,
## - soft blocks everywhere else (by chance), and a sprinkle of holes, ice and
##   conveyors in the gaps.

const HOLE_CHANCE := 0.05
const ICE_CHANCE := 0.08
const CONVEYOR_CHANCE := 0.06

const _CONVEYOR_TILES: Array[int] = [
	LevelData.Tile.CONVEYOR_UP,
	LevelData.Tile.CONVEYOR_DOWN,
	LevelData.Tile.CONVEYOR_LEFT,
	LevelData.Tile.CONVEYOR_RIGHT,
]


## Generates a level. Spawn tiles are not placed - the arena then uses its
## default spawn cells (see Arena.default_spawn_cells). spawn_count is how
## many of those get a safe zone; the four corners always do, so 2-4 player
## games get the same layouts as before.
static func generate(
		width: int = LevelData.DEFAULT_WIDTH,
		height: int = LevelData.DEFAULT_HEIGHT,
		soft_block_chance: float = 0.7,
		rng: RandomNumberGenerator = null,
		spawn_count: int = 4) -> LevelData:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var level := LevelData.new(width, height)
	var safe_zones := spawn_safe_zones(width, height, maxi(spawn_count, 4))

	for x in range(width):
		for y in range(height):
			var pos := Vector2i(x, y)
			if is_border(pos, width, height) or is_pillar(pos):
				level.set_tile(pos, LevelData.Tile.HARD_BLOCK)
			elif pos in safe_zones:
				continue
			elif rng.randf() < soft_block_chance:
				level.set_tile(pos, LevelData.Tile.SOFT_BLOCK)
			else:
				level.set_tile(pos, _roll_special_tile(rng))
	return level


## Tiles kept empty so players can move and drop their first bomb safely:
## each spawn cell plus its open neighbours (in a corner, an L of three tiles).
static func spawn_safe_zones(w: int, h: int, spawn_count: int = 4) -> Array[Vector2i]:
	var zones: Array[Vector2i] = []
	for spawn in Arena.default_spawn_cells(w, h, spawn_count):
		zones.append(spawn)
		for direction: Vector2i in Grid.DIRECTIONS:
			var cell := spawn + direction
			if not is_border(cell, w, h) and not is_pillar(cell) and cell not in zones:
				zones.append(cell)
	return zones


static func is_border(pos: Vector2i, w: int, h: int) -> bool:
	return pos.x == 0 or pos.x == w - 1 or pos.y == 0 or pos.y == h - 1


static func is_pillar(pos: Vector2i) -> bool:
	return pos.x % 2 == 0 and pos.y % 2 == 0


static func _roll_special_tile(rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	if roll < HOLE_CHANCE:
		return LevelData.Tile.HOLE
	if roll < HOLE_CHANCE + ICE_CHANCE:
		return LevelData.Tile.ICE
	if roll < HOLE_CHANCE + ICE_CHANCE + CONVEYOR_CHANCE:
		return _CONVEYOR_TILES[rng.randi() % _CONVEYOR_TILES.size()]
	return LevelData.Tile.EMPTY
