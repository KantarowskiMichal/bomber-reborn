extends TestCase
## Bombs on an online client: the host's snapshots move them (see
## Arena.apply_bomb_snapshot). A thrown one spins in the air and, coming
## down, lands as the host's does - upright.

const ArenaScene := preload("res://game/arena/arena.tscn")

const CELL := Vector2i(2, 1)

var arena: Arena


func before_each() -> void:
	super.before_each()
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#.....#", "#.....#", "#######"]))
	arena.authority = false  # an online client


## The host put a bomb down on CELL: the client's copy of it.
func _host_bomb() -> Bomb:
	arena.apply_event("bomb", { "id": 1, "cell": CELL, "range": 2, "color": Color.BLACK, "fuse": 30.0 })
	return arena._replica_bombs[1]


func _snapshot(height: float, flying: bool) -> void:
	arena.apply_bomb_snapshot({ 1: [Grid.grid_to_world(CELL), height, flying] })


func test_a_thrown_bomb_spins_in_the_air() -> void:
	var bomb := _host_bomb()
	_snapshot(20.0, true)
	await wait_seconds(0.1)
	assert_true(bomb.is_flying)
	assert_almost_eq(bomb.get_height(), 20.0, 0.01, "as high as the host says")
	assert_false(is_zero_approx(bomb._visual.rotation), "spinning")


func test_a_thrown_bomb_lands_upright() -> void:
	var bomb := _host_bomb()
	_snapshot(20.0, true)
	await wait_seconds(0.1)
	bomb._visual.rotation = 2.0  # (wherever the spin got to)
	_snapshot(0.0, false)
	await wait_seconds(0.2)
	assert_false(bomb.is_flying)
	assert_almost_eq(bomb.get_height(), 0.0, 0.01, "on the ground")
	assert_almost_eq(angle_difference(bomb._visual.rotation, 0.0), 0.0, 0.01, "upright again")


func test_the_next_snapshots_keep_it_upright() -> void:
	var bomb := _host_bomb()
	_snapshot(20.0, true)
	await wait_seconds(0.1)
	bomb._visual.rotation = 4.0
	_snapshot(3.0, false)  # (the host's still settling)
	await wait_seconds(0.05)
	_snapshot(0.0, false)
	await wait_seconds(0.2)
	assert_almost_eq(angle_difference(bomb._visual.rotation, 0.0), 0.0, 0.01, "upright")
	assert_almost_eq(bomb.get_height(), 0.0, 0.01)


func test_where_a_snapshot_put_it_before_we_were_told_of_it_counts() -> void:
	var kicked_to := Grid.grid_to_world(CELL + Vector2i(2, 0))
	arena.apply_bomb_snapshot({ 1: [kicked_to, 0.0, false] })  # (snapshots don't wait for events)
	var bomb := _host_bomb()
	assert_eq(bomb.replica_target, kicked_to, "the host won't send it again: it's been got")


func test_the_host_bombs_show_where_their_fire_will_reach() -> void:
	GameSettings.bomb_blast_warning = GameSettings.BlastWarning.ALWAYS
	_host_bomb()
	var tints := arena.blast_warning.tints()
	assert_true(tints.has(CELL), "its own tile")
	assert_true(tints.has(CELL + Vector2i(2, 0)), "as far as its range")
	assert_false(tints.has(CELL + Vector2i(3, 0)), "no further")
