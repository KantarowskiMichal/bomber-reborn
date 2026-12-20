extends TestCase
## Holes, ice and conveyors join up with their neighbors; conveyors fed from
## the side curve, and things on them follow the curve.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func _build(rows: Array[String]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))


func _tile(cell: Vector2i) -> Node2D:
	return arena._connected_tiles[cell]


# --- Holes and ice -----------------------------------------------------------------

func test_holes_know_their_hole_neighbors() -> void:
	_build(["oo.", "o..", "..."])
	var corner: Hole = _tile(Vector2i(0, 0))
	assert_eq(corner.neighbors, TileConnections.E | TileConnections.S)
	var single: Hole = _tile(Vector2i(0, 1))
	assert_eq(single.neighbors, TileConnections.N | TileConnections.NE)


func test_holes_change_to_the_void_look_picked() -> void:
	_build(["o."])
	var hole: Hole = _tile(Vector2i(0, 0))
	var before := GameSettings.void_look
	GameSettings.void_look = GameSettings.VoidLook.RECEDING_WALLS
	assert_eq((hole.material as ShaderMaterial).get_shader_parameter("look"), GameSettings.VoidLook.RECEDING_WALLS,
		"a hole already there changes too")
	GameSettings.void_look = before
	assert_eq((hole.material as ShaderMaterial).get_shader_parameter("look"), before)


func test_ice_knows_its_ice_neighbors_but_not_holes() -> void:
	_build(["io", "i."])
	var ice: Ice = _tile(Vector2i(0, 0))
	assert_eq(ice.neighbors, TileConnections.S)


func test_joined_sides_have_no_border() -> void:
	# A hole joined on its right: its surface reaches the tile's right edge,
	# and only the open sides are inset.
	var rect := TileConnections.surface_rect(TileConnections.E, 3.0)
	assert_eq(rect, Rect2(3, 3, Grid.TILE_SIZE - 3, Grid.TILE_SIZE - 6))
	var rounded := TileConnections.outline(0, 3.0, 8.0).size()
	var joined := TileConnections.outline(TileConnections.E, 3.0, 8.0).size()
	assert_true(joined < rounded, "corners on the joined side aren't rounded")


func test_inside_corner_where_the_diagonal_is_open() -> void:
	var mask := TileConnections.E | TileConnections.S
	assert_eq(TileConnections.inside_corners(mask), [Vector2(Grid.TILE_SIZE, Grid.TILE_SIZE)] as Array[Vector2])
	assert_true(TileConnections.inside_corners(mask | TileConnections.SE).is_empty())


# --- Conveyors -----------------------------------------------------------------------

func test_belt_fed_from_the_side_curves() -> void:
	_build([">v", ".v"])
	assert_true(arena.is_conveyor_curve(Vector2i(1, 0)))
	assert_eq(arena.get_conveyor_entry(Vector2i(1, 0)), Vector2i.LEFT)
	assert_false(arena.is_conveyor_curve(Vector2i(1, 1)), "fed from behind: straight")
	assert_false(arena.is_conveyor_curve(Vector2i(0, 0)), "fed by nothing: straight")


func test_belt_fed_from_behind_stays_straight_even_with_a_side_feeder() -> void:
	_build([".v.", ">v.", "..."])
	assert_false(arena.is_conveyor_curve(Vector2i(1, 1)))


func test_belt_ends_know_what_they_join() -> void:
	_build([">>."])
	var first: Conveyor = _tile(Vector2i(0, 0))
	var last: Conveyor = _tile(Vector2i(1, 0))
	assert_false(first.start_joined, "starts with a roller")
	assert_eq(first.end_join, Conveyor.EndJoin.CONTINUES)
	assert_true(last.start_joined)
	assert_eq(last.end_join, Conveyor.EndJoin.ROLLER, "ends with a roller")


func test_belt_into_the_side_of_another_ends_at_its_edge() -> void:
	_build([".v.", ">v.", ".v."])
	var feeder: Conveyor = _tile(Vector2i(0, 1))
	assert_eq(feeder.end_join, Conveyor.EndJoin.SIDE)
	var main: Conveyor = _tile(Vector2i(1, 1))
	assert_true(main.start_joined, "still fed from behind")
	assert_false(main.is_curve())


func test_belt_into_a_curve_continues() -> void:
	_build([">v", ".."])
	assert_eq((_tile(Vector2i(0, 0)) as Conveyor).end_join, Conveyor.EndJoin.CONTINUES)
	assert_true((_tile(Vector2i(1, 0)) as Conveyor).start_joined)


func test_arrows_stay_on_their_own_belt() -> void:
	# A belt running into another's side: its arrows stop at its own edge.
	_build([".v.", ">v.", ".v."])
	var feeder: Conveyor = _tile(Vector2i(0, 1))
	var span := feeder.arrow_span()
	for lateral in [-23.0, 0.0, 23.0]:
		var point := Conveyor.path_point(span.y, lateral, feeder.direction, feeder.entry)
		assert_true(point.x <= Grid.TILE_SIZE + 0.01, "nothing over the other belt: %s" % point)
	# A belt ending on its own: arrows stop at its roller.
	var end: Conveyor = _tile(Vector2i(1, 2))
	span = end.arrow_span()
	for lateral in [-23.0, 0.0, 23.0]:
		var point := Conveyor.path_point(span.y, lateral, end.direction, end.entry)
		assert_true(point.y <= Grid.TILE_SIZE - Conveyor.ROLLER_WIDTH * 0.5 + 0.01, "cut off under the roller: %s" % point)
	# Running on into the next belt: arrows go a bit over into it.
	var middle: Conveyor = _tile(Vector2i(1, 1))
	assert_eq(middle.arrow_span().y, Grid.TILE_SIZE + Conveyor.JOIN_OVERLAP)


func test_flow_goes_round_the_curve() -> void:
	_build([">v", ".."])
	var corner := Grid.grid_to_world_corner(Vector2i(1, 0))
	var half := Grid.TILE_SIZE * 0.5
	assert_true(arena.get_conveyor_flow(corner + Vector2(1, half)).distance_to(Vector2.RIGHT) < 0.05, "coming in")
	assert_true(arena.get_conveyor_flow(corner + Vector2(half, Grid.TILE_SIZE - 1)).distance_to(Vector2.DOWN) < 0.05, "going out")
	var middle := arena.get_conveyor_flow(corner + Conveyor.path_point(Conveyor.path_length(Vector2i.DOWN, Vector2i.LEFT) * 0.5,
		0.0, Vector2i.DOWN, Vector2i.LEFT))
	assert_true(middle.distance_to(Vector2(1, 1).normalized()) < 0.05, "halfway: diagonal")
	assert_eq(arena.get_conveyor_flow(Grid.grid_to_world(Vector2i(0, 1))), Vector2.ZERO, "off the belt")


func test_riding_a_curve_keeps_to_the_middle() -> void:
	_build([">v", ".."])
	var corner := Grid.grid_to_world_corner(Vector2i(1, 0))
	var half := Grid.TILE_SIZE * 0.5
	var point := corner + Vector2(0.5, half)  # just in, in the middle of the belt
	var length := Conveyor.path_length(Vector2i.DOWN, Vector2i.LEFT)
	for i in 50:
		point = arena.move_along_conveyor(point, length / 50.0)
	assert_true(point.distance_to(corner + Vector2(half, Grid.TILE_SIZE)) < 1.5,
		"comes out of the middle of the bottom side: %s" % (point - corner))


func test_player_on_a_curve_is_pushed_round_it() -> void:
	_build([">v", ".."])
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	var corner := Grid.grid_to_world_corner(Vector2i(1, 0))
	player.spawn_at(Vector2i(1, 0))
	player.position = corner + Conveyor.path_point(Conveyor.path_length(Vector2i.DOWN, Vector2i.LEFT) * 0.5,
		0.0, Vector2i.DOWN, Vector2i.LEFT)
	var push := player._conveyor_push()
	assert_true(push.normalized().distance_to(Vector2(1, 1).normalized()) < 0.05, "diagonal, along the curve")
