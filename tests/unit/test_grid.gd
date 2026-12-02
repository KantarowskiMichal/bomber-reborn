extends TestCase


func test_grid_to_world_returns_tile_center() -> void:
	assert_eq(Grid.grid_to_world(Vector2i(0, 0)), Vector2(32, 32))
	assert_eq(Grid.grid_to_world(Vector2i(2, 3)), Vector2(160, 224))


func test_grid_to_world_corner_returns_top_left() -> void:
	assert_eq(Grid.grid_to_world_corner(Vector2i(0, 0)), Vector2.ZERO)
	assert_eq(Grid.grid_to_world_corner(Vector2i(2, 3)), Vector2(128, 192))


func test_world_to_grid_finds_containing_tile() -> void:
	assert_eq(Grid.world_to_grid(Vector2(0, 0)), Vector2i(0, 0))
	assert_eq(Grid.world_to_grid(Vector2(63.9, 64)), Vector2i(0, 1))
	assert_eq(Grid.world_to_grid(Vector2(130, 70)), Vector2i(2, 1))


func test_world_and_grid_round_trip() -> void:
	for cell in [Vector2i(0, 0), Vector2i(1, 5), Vector2i(12, 10), Vector2i(28, 22)]:
		assert_eq(Grid.world_to_grid(Grid.grid_to_world(cell)), cell)
		assert_eq(Grid.world_to_grid(Grid.grid_to_world_corner(cell)), cell)


func test_grid_size_to_world() -> void:
	assert_eq(Grid.grid_size_to_world(13, 11), Vector2(832, 704))


func test_directions_are_four_unit_vectors() -> void:
	assert_eq(Grid.DIRECTIONS.size(), 4)
	for dir in Grid.DIRECTIONS:
		assert_eq(absi(dir.x) + absi(dir.y), 1)
