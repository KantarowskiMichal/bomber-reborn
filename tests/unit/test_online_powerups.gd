extends TestCase
## Power-ups on an online client: the host's copy of a knocked-away
## power-up lands first, so the host can send it on, pull it with a magnet
## or say it's gone while the client's copy is still on its way down. The
## client's copy must follow - never left lying as a pickup only it sees,
## never a freed one left in the arena's books.

const ArenaScene := preload("res://game/arena/arena.tscn")

const FROM := Vector2i(1, 2)
const CELL := Vector2i(4, 1)

var arena: Arena


func before_each() -> void:
	super.before_each()
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#.....#", "#.....#", "#######"]))
	arena.authority = false  # an online client


## The host threw a power-up onto CELL: the client's copy flies there.
func _thrown_onto_cell() -> Powerup:
	arena.apply_event("powerup_knock", { "cell": Arena.NO_EXIT, "from": Grid.grid_to_world(FROM),
		"to": CELL, "type": Powerup.Type.SPEED })
	return arena._flying_powerups[CELL]


func _until_landed() -> bool:
	for i in 300:
		if arena._flying_powerups.is_empty():
			return true
		await get_tree().process_frame
	return false


func _live_powerups() -> Array:
	return arena.get_children().filter(func(child: Node) -> bool:
		return child is Powerup and not child.is_queued_for_deletion())


func test_gone_while_ours_is_still_coming_down() -> void:
	var ours := _thrown_onto_cell()
	arena.apply_event("powerup_gone", { "cell": CELL })
	ours.landed.emit(CELL)  # its flight ending in the same frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(arena.powerups.has(CELL), "nothing left in the books")
	assert_true(_live_powerups().is_empty())
	# Fire there later is fine (it used to act on the freed one).
	arena.apply_event("explosion", { "id": 0, "center": Vector2i(3, 1), "range": 2 })


func test_a_landing_that_comes_after_its_removal_is_ignored() -> void:
	var ours := _thrown_onto_cell()
	ours.queue_free()
	arena._on_powerup_landed(CELL, ours)
	assert_false(arena.powerups.has(CELL))


func test_sent_on_while_ours_is_still_coming_down() -> void:
	var ours := _thrown_onto_cell()
	# The host's landed there first, and was knocked on to (5, 2).
	arena.apply_event("powerup_knock", { "cell": CELL, "from": Grid.grid_to_world(CELL),
		"to": Vector2i(5, 2), "type": Powerup.Type.SPEED })
	assert_true(await _until_landed())
	await get_tree().process_frame
	assert_false(arena.powerups.has(CELL), "no pickup left behind only we can see")
	assert_eq(arena.powerups.get(Vector2i(5, 2)), ours, "ours changed course")
	assert_eq(_live_powerups().size(), 1)


func test_pulled_by_a_magnet_while_ours_is_still_coming_down() -> void:
	var player := add_temp(preload("res://game/player/player.tscn").instantiate()) as Player
	player.arena = arena
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	var ours := _thrown_onto_cell()
	arena.apply_event("powerup_magnet", { "cell": CELL, "player": player.get_player_id() })
	assert_eq(ours.pulled_by(), player)
	assert_false(arena._flying_powerups.has(CELL))
	for i in 300:
		if not is_instance_valid(ours) or ours.is_queued_for_deletion():
			break
		await get_tree().process_frame
	await get_tree().process_frame
	assert_false(arena.powerups.has(CELL), "not left lying where it was pulled from")
	assert_true(_live_powerups().is_empty(), "the host says who got it")


func test_a_stale_entry_is_let_go_of() -> void:
	var lying := arena._add_powerup(CELL, Powerup.Type.SPEED)
	lying.free()
	assert_null(arena.powerup_at(CELL))
	assert_false(arena.powerups.has(CELL))
	assert_ne(arena.get_cell_type(CELL), Arena.CellType.POWERUP)
