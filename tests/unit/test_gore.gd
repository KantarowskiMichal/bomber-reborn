extends TestCase
## Gore: the body stays beaten up until another explosion bursts it into
## blood and guts (or rainbow goo and candy), staining floors, walls and
## crates away from the bomb. Also "bodies stay" mode.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena
var _heard: Array[StringName] = []


func before_each() -> void:
	_heard.clear()
	Audio.played.connect(_on_played)
	GameSettings.explosion_duration = 0.1
	for key: String in DeathEffect.STYLE_SETTINGS.values():
		GameSettings.set(key, 0)
	GameSettings.death_weight_gore = 1


func after_each() -> void:
	Audio.played.disconnect(_on_played)


func _on_played(sound: StringName, _volume_db: float) -> void:
	_heard.append(sound)


func _build(rows: Array[String]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))


## A player at `cell`, killed by a bomb at `bomb_cell` (range 1).
func _kill_at(cell: Vector2i, bomb_cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	arena.register_player(player)
	arena._create_explosion(bomb_cell, 1)
	arena._process(0.0)
	return player


func _effects_of(type: Variant) -> Array:
	return arena._effects.get_children().filter(func(child: Node) -> bool: return is_instance_of(child, type))


## Waits until the first fire is out and the body is lying there.
func _wait_for_body() -> void:
	await wait_seconds(0.1 + DeathEffect.AFTER_FIRE_DELAY + 0.15)


# --- The body ----------------------------------------------------------------------

func test_gore_body_stays_until_hit_again() -> void:
	_build([".....", ".....", "....."])
	var player := _kill_at(Vector2i(2, 1), Vector2i(2, 0))
	assert_false(player.is_alive)
	var body: CorpseEffect = _effects_of(CorpseEffect)[0]
	await _wait_for_body()
	assert_true(body.is_waiting(), "lying there, beaten up")
	await wait_seconds(1.0)
	assert_true(is_instance_valid(body), "and stays")
	assert_true(arena.can_place_bomb(Vector2i(2, 1)), "blocking nothing")

	_heard.clear()
	arena._create_explosion(Vector2i(1, 1), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(body) and not body.is_queued_for_deletion(), "burst")
	assert_has(_heard, &"gore_burst")
	await wait_seconds(0.8)
	assert_true(arena.get_splatter().get_floor_stain_count() > 0, "stains on the floor")
	assert_true(_effects_of(GoreBurst).is_empty(), "the burst itself is over")


func test_spray_goes_away_from_the_bomb() -> void:
	_build([".......", ".......", ".......", ".......", "......."])
	_kill_at(Vector2i(3, 2), Vector2i(3, 1))
	await _wait_for_body()
	arena._create_explosion(Vector2i(2, 2), 1)  # bomb to the left: spray goes right
	await wait_seconds(0.8)
	for cell in arena.get_splatter().get_floor_cells():
		assert_true(cell.x >= 3, "no stain behind the body: %s" % cell)


func test_closer_bomb_sprays_wider_and_further() -> void:
	_build([".........", ".........", ".........", ".........", "........."])
	var body_pos := Grid.grid_to_world(Vector2i(4, 2))
	var near := GoreBurst.create(arena, body_pos, Vector2i(4, 2), Vector2i(3, 2), false, 7)
	var far := GoreBurst.create(arena, body_pos, Vector2i(4, 2), Vector2i(0, 2), false, 7)
	var near_reach := 0.0
	var far_reach := 0.0
	var far_angle := 0.0
	for item in near._flying:
		near_reach = maxf(near_reach, (item["to"] as Vector2).length())
	for item in far._flying:
		var to: Vector2 = item["to"]
		far_reach = maxf(far_reach, to.length())
		if to.length() > 1.0:
			far_angle = maxf(far_angle, absf(to.angle()))
	assert_true(near_reach > far_reach, "%s > %s" % [near_reach, far_reach])
	assert_true(far_angle <= GoreBurst.CONE_FAR + 0.05, "far bomb: a narrow cone")
	assert_true(far_reach <= GoreBurst.MIN_REACH * Grid.TILE_SIZE + 1.0, "lines only go so far")
	near.free()
	far.free()


func test_bomb_under_the_body_sprays_all_around() -> void:
	_build([".......", ".......", ".......", ".......", "......."])
	var burst := GoreBurst.create(arena, Grid.grid_to_world(Vector2i(3, 2)), Vector2i(3, 2), Vector2i(3, 2), false, 3)
	var left := false
	var right := false
	for item in burst._flying:
		var to: Vector2 = item["to"]
		left = left or to.x < -20.0
		right = right or to.x > 20.0
	assert_true(left and right)
	burst.free()


# --- Tile types ----------------------------------------------------------------------

func test_walls_get_their_side_painted_not_the_middle() -> void:
	_build(["...#", "...#", "...#"])
	_kill_at(Vector2i(1, 1), Vector2i(1, 0))
	await _wait_for_body()
	arena._create_explosion(Vector2i(0, 1), 1)  # spray goes right, into the walls
	await wait_seconds(0.8)
	var layer := arena.get_splatter()
	assert_true(layer.get_wall_stain_count() > 0, "the walls got hit")
	for cell in layer.get_floor_cells():
		assert_true(cell.x < 3, "no floor stain inside a wall")
	var wall_left := 3.0 * Grid.TILE_SIZE
	for stain in layer._walls:
		for point: Vector2 in stain["polygon"]:
			assert_true(point.x >= wall_left - 0.01 and point.x < wall_left + Grid.TILE_SIZE * 0.5,
				"only along the wall's left side: %s" % point)


func test_crate_stains_go_when_the_crate_breaks() -> void:
	_build(["...s", "...s", "...s"])
	_kill_at(Vector2i(1, 1), Vector2i(1, 0))
	await _wait_for_body()
	arena._create_explosion(Vector2i(0, 1), 1)
	await wait_seconds(0.8)
	var layer := arena.get_splatter()
	var stained := layer.get_wall_cells()
	assert_false(stained.is_empty(), "the crates got hit")
	var cell: Vector2i = stained[0]
	for child in arena.get_children():
		if child is SoftBlock and child.grid_pos == cell:
			child.destroy()
	assert_does_not_have(layer.get_wall_cells(), cell, "gone with the crate")


func test_nothing_stains_a_hole() -> void:
	_build(["..oo...", "..oo...", "..oo..."])
	_kill_at(Vector2i(1, 1), Vector2i(1, 0))
	await _wait_for_body()
	arena._create_explosion(Vector2i(0, 1), 1)
	await wait_seconds(0.8)
	for cell in arena.get_splatter().get_floor_cells():
		assert_false(arena.is_hole(cell), "stain in a hole at %s" % cell)


# --- Family friendly and "bodies stay" -----------------------------------------------

func test_family_friendly_is_rainbows_and_glitter() -> void:
	GameSettings.gore_family_friendly = true
	_build([".....", ".....", "....."])
	_kill_at(Vector2i(2, 1), Vector2i(2, 0))
	await _wait_for_body()
	_heard.clear()
	arena._create_explosion(Vector2i(1, 1), 1)
	await wait_seconds(0.8)
	assert_has(_heard, &"gore_family")
	assert_does_not_have(_heard, &"gore_burst")
	var layer := arena.get_splatter()
	assert_true(layer._sparkle_count > 0, "glitter")
	for stain in layer._floor:
		var texture: Texture2D = stain["texture"]
		assert_false(GoreBurst.GUTS.has(texture), "no guts")


func test_bodies_stay_then_play_an_animation() -> void:
	GameSettings.bodies_stay = true
	GameSettings.death_weight_gore = 0
	GameSettings.death_weight_dust = 1
	_build([".....", ".....", "....."])
	_kill_at(Vector2i(2, 1), Vector2i(2, 0))
	var body: CorpseEffect = _effects_of(CorpseEffect)[0]
	await _wait_for_body()
	await wait_seconds(0.5)
	assert_true(is_instance_valid(body) and body.is_waiting(), "the body stays")
	arena._create_explosion(Vector2i(1, 1), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_effects_of(DustEffect).size(), 1, "hit again: its animation plays")
	await wait_seconds(0.1 + DeathEffect.AFTER_FIRE_DELAY + 1.8)
	assert_true(arena._effects.get_children().is_empty(), "and it's gone")


func test_bodies_stay_can_end_in_gore() -> void:
	GameSettings.bodies_stay = true
	_build([".....", ".....", "....."])
	_kill_at(Vector2i(2, 1), Vector2i(2, 0))
	await _wait_for_body()
	arena._create_explosion(Vector2i(1, 1), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_effects_of(GoreBurst).size(), 1, "burst right away")


# --- Stains on conveyors -------------------------------------------------------------

## A stain at the center of `cell`.
func _stain_at(cell: Vector2i) -> Dictionary:
	return arena.get_splatter().add_floor(SplatterLayer.DROP, Grid.grid_to_world(cell), 12.0, 0.0, GoreBurst.BLOOD_COLOR)


func test_stains_ride_the_belt() -> void:
	_build([">>>.", "...."])
	var layer := arena.get_splatter()
	var riding := _stain_at(Vector2i(0, 0))
	var still := _stain_at(Vector2i(0, 1))
	var start: Vector2 = riding["pos"]
	layer._process(1.0)
	assert_eq(riding["pos"], start + Vector2.RIGHT * Conveyor.BELT_SPEED, "moves with the belt")
	assert_eq(still["pos"], Grid.grid_to_world(Vector2i(0, 1)), "off the belt: stays put")
	assert_true(riding["color"].a < GoreBurst.BLOOD_COLOR.a, "wearing off")
	assert_eq(still["color"].a, GoreBurst.BLOOD_COLOR.a)


func test_stain_slides_off_the_end_and_stays() -> void:
	_build([">.."])
	var layer := arena.get_splatter()
	layer.belt_speed = Grid.TILE_SIZE  # a tile per second
	var stain := _stain_at(Vector2i(0, 0))
	layer._process(0.6)  # past the end of the belt
	assert_eq(stain["cell"], Vector2i(1, 0))
	var alpha: float = stain["color"].a
	var pos: Vector2 = stain["pos"]
	layer._process(5.0)
	assert_eq(stain["pos"], pos, "stopped on the floor")
	assert_eq(stain["color"].a, alpha, "no longer wearing off")
	assert_eq(layer.get_floor_stain_count(), 1)


func test_stain_stops_at_a_wall_and_wears_off() -> void:
	_build([">#"])
	var layer := arena.get_splatter()
	layer.belt_speed = Grid.TILE_SIZE
	var stain := _stain_at(Vector2i(0, 0))
	layer._process(0.45)
	layer._process(0.45)
	assert_eq(stain["cell"], Vector2i(0, 0), "stuck against the wall")
	assert_true((stain["pos"] as Vector2).x < Grid.TILE_SIZE)
	layer._process(SplatterLayer.WEAR_TIME)
	assert_eq(layer.get_floor_stain_count(), 0, "worn off")


func test_stain_falls_into_a_hole() -> void:
	_build([">o"])
	var layer := arena.get_splatter()
	layer.belt_speed = Grid.TILE_SIZE
	_stain_at(Vector2i(0, 0))
	layer._process(0.6)
	assert_eq(layer.get_floor_stain_count(), 1, "falling")
	layer._process(SplatterLayer.FALL_TIME)
	assert_eq(layer.get_floor_stain_count(), 0, "gone down the hole")


func test_stain_follows_a_turn() -> void:
	_build([">v", ".."])
	var layer := arena.get_splatter()
	layer.belt_speed = Grid.TILE_SIZE * 0.25
	var stain := _stain_at(Vector2i(0, 0))
	for i in 40:
		layer._process(0.25)  # round the curve and off the end
	assert_eq(stain["cell"], Vector2i(1, 1))
	assert_almost_eq((stain["pos"] as Vector2).x, Grid.grid_to_world(Vector2i(1, 1)).x, 1.5,
		"came round the curve in the middle of the belt, not pushed to its side")


func test_glitter_rides_with_its_stain() -> void:
	_build([">>."])
	var layer := arena.get_splatter()
	var stain := _stain_at(Vector2i(0, 0))
	layer.add_sparkle(stain, Vector2(3, 0), 4.0, 0.0)
	layer._process(1.0)
	assert_eq(stain["sparkles"][0]["offset"], Vector2(3, 0), "drawn relative to the stain")
	layer.belt_speed = Grid.TILE_SIZE * 4
	layer._process(SplatterLayer.WEAR_TIME)
	assert_eq(layer._sparkle_count, 0, "gone with its stain")


# --- Bodies on conveyors ---------------------------------------------------------------

## A gore body lying on `cell` (killed by a bomb just below it).
func _body_at(rows: Array[String], cell: Vector2i) -> CorpseEffect:
	GameSettings.conveyor_player_push = 4.0  # tiles per second: quick tests
	_build(rows)
	_kill_at(cell, cell + Vector2i.DOWN)
	return _effects_of(CorpseEffect)[0]


func test_body_rides_the_belt_and_stops_where_it_leaves_it() -> void:
	var body := _body_at([">>>..", "....."], Vector2i(0, 0))
	await _wait_for_body()
	await wait_seconds(1.2)
	assert_eq(body._cell, Vector2i(3, 0), "pushed off the end of the belt")
	var edge := Grid.grid_to_world_corner(Vector2i(3, 0)).x
	assert_true(body.position.x - edge < Grid.TILE_SIZE * 0.25, "stopped just past the belt's end, not pulled to the middle")
	var stopped := body.position
	await wait_seconds(0.3)
	assert_eq(body.position, stopped, "and stays there")


func test_body_stops_against_a_wall() -> void:
	var body := _body_at([">>#", "..."], Vector2i(0, 0))
	await _wait_for_body()
	await wait_seconds(1.0)
	assert_eq(body._cell, Vector2i(1, 0))
	var touching := Grid.grid_to_world_corner(Vector2i(2, 0)).x - GameSettings.player_hitbox_size * 0.5
	assert_almost_eq(body.position.x, touching, 0.5, "against the wall, like a living player")


func test_body_falls_into_a_hole() -> void:
	var body := _body_at([">o.", "..."], Vector2i(0, 0))
	await _wait_for_body()
	await wait_seconds(0.4)
	assert_true(is_instance_valid(body) and body.is_falling(), "dropping in")
	await wait_seconds(CorpseEffect.FALL_TIME + 0.1)
	assert_false(is_instance_valid(body), "gone")


func test_moved_body_still_bursts_where_it_ends_up() -> void:
	var body := _body_at([">>...", "....."], Vector2i(0, 0))
	await _wait_for_body()
	await wait_seconds(0.8)
	assert_eq(body._cell, Vector2i(2, 0))
	arena._create_explosion(Vector2i(2, 1), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_effects_of(GoreBurst).size(), 1, "hit at its new tile")


func test_body_off_the_belt_stays_put() -> void:
	var body := _body_at([".>.", "..."], Vector2i(0, 0))
	await _wait_for_body()
	await wait_seconds(0.5)
	assert_eq(body.position, Grid.grid_to_world(Vector2i(0, 0)))


func test_body_follows_a_curve_in_the_middle_of_the_belt() -> void:
	GameSettings.conveyor_player_push = 4.0
	_build([">v.", ".v.", "..."])
	_kill_at(Vector2i(0, 0), Vector2i(0, 1))
	var body: CorpseEffect = _effects_of(CorpseEffect)[0]
	await _wait_for_body()
	await wait_seconds(1.2)
	assert_eq(body._cell, Vector2i(1, 2), "round the curve, down and off the end")
	assert_almost_eq(body.position.x, Grid.grid_to_world(Vector2i(1, 2)).x, 1.5, "still in the middle")
