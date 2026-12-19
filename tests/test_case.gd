class_name TestCase
extends Node
## Base class for unit tests. Put test scripts in res://tests/unit/, name them
## test_*.gd, extend TestCase and write methods starting with "test_".
##
##   extends TestCase
##
##   func test_addition() -> void:
##       assert_eq(1 + 1, 2)
##
## before_each()/after_each() run around every test. Nodes created with
## add_temp() are freed after each test. Tests may use `await`.

var _failures: Array[String] = []
var _temp_nodes: Array[Node] = []


func before_each() -> void:
	pass


func after_each() -> void:
	pass


## Adds node to the scene tree (so _ready runs) and frees it after the test.
func add_temp(node: Node) -> Node:
	add_child(node)
	_temp_nodes.append(node)
	return node


## Builds a LevelData from text rows, one character per tile:
##   # hard  s soft  o hole  i ice  ^ v < > conveyors  1-8 spawns  . empty
##   + speed mist  x poison mist  z daze mist  % gas mist  ! storm mist
##   b brittle bridge  t timed bridge  X bomb spawner  V gas vent  P button  G gate
## `over`: more rows laid on top, in the other layers (. = nothing) - e.g.
## "+" over "s" for a crate in speed mist, "i" over "s" for a crate on ice.
static func level_from_rows(rows: Array[String], over: Array[String] = []) -> LevelData:
	var symbols := {
		".": LevelData.Tile.EMPTY, "#": LevelData.Tile.HARD_BLOCK, "s": LevelData.Tile.SOFT_BLOCK,
		"o": LevelData.Tile.HOLE, "i": LevelData.Tile.ICE,
		"^": LevelData.Tile.CONVEYOR_UP, "v": LevelData.Tile.CONVEYOR_DOWN,
		"<": LevelData.Tile.CONVEYOR_LEFT, ">": LevelData.Tile.CONVEYOR_RIGHT,
		"1": LevelData.Tile.SPAWN_1, "2": LevelData.Tile.SPAWN_2,
		"3": LevelData.Tile.SPAWN_3, "4": LevelData.Tile.SPAWN_4,
		"5": LevelData.Tile.SPAWN_5, "6": LevelData.Tile.SPAWN_6,
		"7": LevelData.Tile.SPAWN_7, "8": LevelData.Tile.SPAWN_8,
		"↑": LevelData.Tile.ARROW_UP, "↓": LevelData.Tile.ARROW_DOWN,
		"←": LevelData.Tile.ARROW_LEFT, "→": LevelData.Tile.ARROW_RIGHT,
		"g": LevelData.Tile.STICKY, "w": LevelData.Tile.WARP,
		"A": LevelData.Tile.TELEPORTER, "B": LevelData.Tile.TELEPORTER_2,
		"C": LevelData.Tile.TELEPORTER_3, "D": LevelData.Tile.TELEPORTER_4,
		"L": LevelData.Tile.LAUNCHER, "J": LevelData.Tile.PLAYER_LAUNCHER,
		"+": LevelData.Tile.SPEED_MIST, "x": LevelData.Tile.POISON_MIST,
		"z": LevelData.Tile.DAZE_MIST, "%": LevelData.Tile.GAS_MIST, "!": LevelData.Tile.STORM_MIST,
		"b": LevelData.Tile.BRITTLE_BRIDGE, "t": LevelData.Tile.TIMED_BRIDGE, "X": LevelData.Tile.BOMB_SPAWNER,
		"V": LevelData.Tile.GAS_VENT, "P": LevelData.Tile.BUTTON, "G": LevelData.Tile.GATE,
	}
	var level := LevelData.new(rows[0].length(), rows.size())
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			level.set_tile(Vector2i(x, y), symbols[rows[y][x]])
	for y in range(over.size()):
		for x in range(over[y].length()):
			if over[y][x] != ".":
				level.set_tile(Vector2i(x, y), symbols[over[y][x]])
	return level


## Waits a number of seconds of game time.
func wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Walks `player` one tile `direction`-wards, as if that key were held (in
## steps of 1/60 s, no frames passing): on until they're in the next tile
## and at its middle - or sent elsewhere on the way in (a warp field, a
## teleporter pad), or no longer getting anywhere (a wall, a bomb), or dead.
## True if they got into another tile.
static func walk_tile(player: Player, direction: Vector2i, max_steps := 240) -> bool:
	const STEP := 1.0 / 60.0
	var start := player.grid_pos
	var target := start + direction
	var center := Grid.grid_to_world(target)
	var stuck := 0
	for i in max_steps:
		if not player.is_alive:
			break
		if player.grid_pos != start and player.grid_pos != target:
			break  # sent on elsewhere
		var to_go := (center - player.position).dot(Vector2(direction))
		if player.grid_pos == target and to_go <= 0.01:
			break
		# Slows down for the last bit, so it ends up right in the middle.
		var speed := float(Grid.TILE_SIZE) * player.get_speed() * STEP
		var push := clampf(to_go / speed, 0.05, 1.0) if player.grid_pos == target else 1.0
		var before := player.position
		player.walk(Vector2(direction) * push, STEP)
		stuck = stuck + 1 if player.position.distance_to(before) < 0.01 else 0
		if stuck >= 3:
			break
	return player.grid_pos != start


# =============================================================================
# ASSERTIONS
# =============================================================================

func assert_true(condition: bool, message: String = "") -> void:
	if not condition:
		_fail("expected true", message)


func assert_false(condition: bool, message: String = "") -> void:
	if condition:
		_fail("expected false", message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if not _values_equal(actual, expected):
		_fail("expected %s, got %s" % [_str(expected), _str(actual)], message)


func assert_ne(actual: Variant, not_expected: Variant, message: String = "") -> void:
	if _values_equal(actual, not_expected):
		_fail("did not expect %s" % _str(actual), message)


func assert_almost_eq(actual: float, expected: float, tolerance: float = 0.0001, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		_fail("expected %s ± %s, got %s" % [expected, tolerance, actual], message)


func assert_null(value: Variant, message: String = "") -> void:
	if value != null:
		_fail("expected null, got %s" % _str(value), message)


func assert_not_null(value: Variant, message: String = "") -> void:
	if value == null:
		_fail("expected a value, got null", message)


func assert_has(container: Variant, value: Variant, message: String = "") -> void:
	if not value in container:
		_fail("expected %s to contain %s" % [_str(container), _str(value)], message)


func assert_does_not_have(container: Variant, value: Variant, message: String = "") -> void:
	if value in container:
		_fail("expected %s not to contain %s" % [_str(container), _str(value)], message)


func fail(message: String) -> void:
	_fail("failed", message)


# =============================================================================
# RUNNER HOOKS (used by test_runner.gd)
# =============================================================================

func _begin_test() -> void:
	_failures.clear()


func _end_test() -> Array[String]:
	for node in _temp_nodes:
		if is_instance_valid(node):
			node.free()
	_temp_nodes.clear()
	return _failures.duplicate()


func _fail(reason: String, message: String) -> void:
	_failures.append(reason if message == "" else "%s - %s" % [message, reason])


static func _values_equal(a: Variant, b: Variant) -> bool:
	var numeric := [TYPE_INT, TYPE_FLOAT]
	if typeof(a) != typeof(b):
		return typeof(a) in numeric and typeof(b) in numeric and a == b
	return a == b


static func _str(value: Variant) -> String:
	if value is String:
		return "\"%s\"" % value
	return str(value)
