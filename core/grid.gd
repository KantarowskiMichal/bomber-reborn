class_name Grid
## Grid geometry shared by every gameplay system.
##
## The arena is a grid of square tiles. Grid coordinates are Vector2i(column, row)
## with (0, 0) in the top-left corner. World coordinates are pixels.
##
## This is a static helper class (never instantiated) - call it as Grid.grid_to_world(...).

## Side length of one tile in pixels.
const TILE_SIZE := 64

## The four cardinal directions, in the order explosions spread.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]


## Returns the world position of the CENTER of a tile.
## Use this for things that are centered on their tile (players, bombs, powerups).
static func grid_to_world(grid_pos: Vector2i) -> Vector2:
	return Vector2(
		grid_pos.x * TILE_SIZE + TILE_SIZE * 0.5,
		grid_pos.y * TILE_SIZE + TILE_SIZE * 0.5
	)


## Returns the world position of the TOP-LEFT corner of a tile.
## Use this for tile scenes whose origin is their corner (blocks, ice, holes...).
static func grid_to_world_corner(grid_pos: Vector2i) -> Vector2:
	return Vector2(grid_pos.x * TILE_SIZE, grid_pos.y * TILE_SIZE)


## Returns the tile that contains the given world position.
static func world_to_grid(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		int(world_pos.x) / TILE_SIZE,
		int(world_pos.y) / TILE_SIZE
	)


## Returns the pixel size of a grid with the given number of tiles.
static func grid_size_to_world(width: int, height: int) -> Vector2:
	return Vector2(width * TILE_SIZE, height * TILE_SIZE)
