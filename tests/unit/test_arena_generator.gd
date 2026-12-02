extends TestCase

const W := 13
const H := 11


func _generate(chance: float, seed_value: int = 1) -> LevelData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return ArenaGenerator.generate(W, H, chance, rng)


func _is_structural(pos: Vector2i) -> bool:
	return ArenaGenerator.is_border(pos, W, H) or ArenaGenerator.is_pillar(pos)


func test_same_seed_gives_same_level() -> void:
	assert_eq(_generate(0.7, 42).to_dict(), _generate(0.7, 42).to_dict())


func test_borders_and_pillars_are_hard_blocks() -> void:
	var level := _generate(0.7)
	for x in range(W):
		for y in range(H):
			var pos := Vector2i(x, y)
			if _is_structural(pos):
				assert_eq(level.get_tile(pos), LevelData.Tile.HARD_BLOCK, str(pos))


func test_spawn_corners_are_always_clear() -> void:
	var level := _generate(1.0)
	var zones := ArenaGenerator.spawn_safe_zones(W, H)
	assert_eq(zones.size(), 12)
	for pos in zones:
		assert_eq(level.get_tile(pos), LevelData.Tile.EMPTY, str(pos))


func test_full_density_fills_every_free_tile_with_soft_blocks() -> void:
	var level := _generate(1.0)
	var zones := ArenaGenerator.spawn_safe_zones(W, H)
	for x in range(W):
		for y in range(H):
			var pos := Vector2i(x, y)
			if not _is_structural(pos) and pos not in zones:
				assert_eq(level.get_tile(pos), LevelData.Tile.SOFT_BLOCK, str(pos))


func test_zero_density_places_no_soft_blocks() -> void:
	var level := _generate(0.0)
	for x in range(W):
		for y in range(H):
			assert_ne(level.get_tile(Vector2i(x, y)), LevelData.Tile.SOFT_BLOCK)


func test_generated_levels_have_no_spawn_tiles() -> void:
	assert_true(_generate(0.5).get_spawn_points().is_empty())


func test_only_known_tiles_are_generated() -> void:
	var allowed := [
		LevelData.Tile.EMPTY, LevelData.Tile.HARD_BLOCK, LevelData.Tile.SOFT_BLOCK,
		LevelData.Tile.HOLE, LevelData.Tile.ICE, LevelData.Tile.CONVEYOR_UP,
		LevelData.Tile.CONVEYOR_DOWN, LevelData.Tile.CONVEYOR_LEFT, LevelData.Tile.CONVEYOR_RIGHT,
	]
	for seed_value in range(5):
		var level := _generate(0.3, seed_value)
		for x in range(W):
			for y in range(H):
				assert_has(allowed, level.get_tile(Vector2i(x, y)))
