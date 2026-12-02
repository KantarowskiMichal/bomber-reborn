class_name TestLevel
## The "Test Arena" sandbox: a large, open level with every special tile and two
## rows containing one of each power-up. Handy for trying mechanics quickly.

const WIDTH := 21
const HEIGHT := 15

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


static func create() -> LevelData:
	var level := LevelData.new(WIDTH, HEIGHT)

	# Border walls and sparse pillars (every 4 tiles, not near the edges).
	for x in range(WIDTH):
		for y in range(HEIGHT):
			var on_border := x == 0 or x == WIDTH - 1 or y == 0 or y == HEIGHT - 1
			var is_pillar := x % 4 == 0 and y % 4 == 0 and x > 2 and y > 2
			if on_border or is_pillar:
				level.set_tile(Vector2i(x, y), LevelData.Tile.HARD_BLOCK)

	# A few soft block clusters.
	for origin in [Vector2i(5, 5), Vector2i(13, 5), Vector2i(5, 10), Vector2i(13, 10)]:
		for x in range(origin.x, origin.x + 3):
			for y in range(origin.y, origin.y + 2):
				if level.get_tile(Vector2i(x, y)) == LevelData.Tile.EMPTY:
					level.set_tile(Vector2i(x, y), LevelData.Tile.SOFT_BLOCK)

	# Ice strip (center-left) and hole strip (center-right).
	for x in range(5, 8):
		level.set_tile(Vector2i(x, 7), LevelData.Tile.ICE)
	for x in range(14, 17):
		level.set_tile(Vector2i(x, 7), LevelData.Tile.HOLE)

	# One lone conveyor of each direction.
	level.set_tile(Vector2i(3, 5), LevelData.Tile.CONVEYOR_UP)
	level.set_tile(Vector2i(17, 5), LevelData.Tile.CONVEYOR_DOWN)
	level.set_tile(Vector2i(10, 2), LevelData.Tile.CONVEYOR_RIGHT)
	level.set_tile(Vector2i(10, 12), LevelData.Tile.CONVEYOR_LEFT)

	# Clockwise conveyor loop in the center:
	#   → → ↓
	#   ↑   ↓
	#   ↑   ↓
	#   ↑   ↓
	#   ↑ ← ←
	level.set_tile(Vector2i(9, 5), LevelData.Tile.CONVEYOR_RIGHT)
	level.set_tile(Vector2i(10, 5), LevelData.Tile.CONVEYOR_RIGHT)
	for y in range(5, 9):
		level.set_tile(Vector2i(11, y), LevelData.Tile.CONVEYOR_DOWN)
	level.set_tile(Vector2i(11, 9), LevelData.Tile.CONVEYOR_LEFT)
	level.set_tile(Vector2i(10, 9), LevelData.Tile.CONVEYOR_LEFT)
	for y in range(6, 10):
		level.set_tile(Vector2i(9, y), LevelData.Tile.CONVEYOR_UP)

	return level


## Places one of each power-up in a row near the top and near the bottom.
static func spawn_powerups(arena: Arena) -> void:
	for y in [2, HEIGHT - 3]:
		for i in range(ALL_POWERUPS.size()):
			var pos := Vector2i(3 + i * 2, y)
			if arena.get_cell_type(pos) == Arena.CellType.EMPTY:
				arena.spawn_powerup(pos, ALL_POWERUPS[i])
