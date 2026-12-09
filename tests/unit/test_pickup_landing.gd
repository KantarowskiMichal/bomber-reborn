extends TestCase
## Bombs and pickups on the same tile: a bomb can be put, lobbed or thrown
## onto a pickup (it lies on top); pickups never land on one another - only
## under a bomb if there's nowhere else - and with nowhere at all, they're
## lost (burnt) rather than left hanging.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.bomb_move_delay = 0.03


func _build(rows: Array[String]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	arena.seed_random(5)


func _until_landed() -> bool:
	for i in 200:
		if arena._flying_powerups.is_empty():
			return true
		await get_tree().process_frame
	return false


# --- Bombs on pickups ----------------------------------------------------------------

func test_a_player_can_put_a_bomb_on_a_pickup_they_dont_take() -> void:
	GameSettings.item_when_holding = GameSettings.ItemWhenHolding.IGNORE
	_build(["#####", "#...#", "#####"])
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(2, 1))
	arena.register_player(player)
	player.apply_starting_stats()
	player.items.take(Player.ItemType.SMOKE)  # (hands full: they leave the one lying there)
	var lying := arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.ITEM_LASER)
	arena._apply_cells_to_players()
	assert_true(arena.powerups.has(Vector2i(2, 1)), "not taken")
	assert_true(arena.can_place_bomb(player.grid_pos), "a bomb can go on it")
	assert_not_null(arena.place_player_bomb(player, player.grid_pos))
	assert_eq(arena.powerups.get(Vector2i(2, 1)), lying, "the pickup lies under it")
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.BOMB)


func test_a_pickup_shows_again_once_the_bomb_on_it_is_gone() -> void:
	_build(["######", "#....#", "######"])
	arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.KICK)
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	await wait_seconds(0.2)
	assert_false(arena.has_bomb_at(Vector2i(1, 1)), "kicked off it")
	assert_eq(arena.get_cell_type(Vector2i(1, 1)), Arena.CellType.POWERUP, "the pickup's tile again")


func test_a_lobbed_bomb_lands_on_a_pickup() -> void:
	_build(["#######", "#L....#", "#######"])
	var lying := arena.spawn_powerup(Vector2i(4, 1), Powerup.Type.FIRE_RANGE)
	assert_has(arena.launch_targets(Vector2i(1, 1)), Vector2i(4, 1))
	assert_true(arena.is_sky_target(Vector2i(4, 1)), "bombs from the sky can come down there too")
	var bomb := arena.place_bomb(Vector2i(3, 1), 1)
	arena._take_bomb(Vector2i(3, 1), bomb)
	arena.on_bomb_lob_landed(bomb, Vector2i(4, 1))
	assert_eq(arena.bombs.get(Vector2i(4, 1)), bomb, "lies there")
	assert_eq(arena.powerups.get(Vector2i(4, 1)), lying, "on top of the pickup - not burnt")


func test_a_launcher_with_nowhere_to_shoot_keeps_the_bomb() -> void:
	_build(["####", "#LL#", "####"])
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	arena._take_bomb(Vector2i(2, 1), bomb)
	bomb.grid_pos = Vector2i(1, 1)
	arena.place_bomb(Vector2i(2, 1), 1)  # the only other tile: taken
	arena.on_bomb_lob_landed(bomb, Vector2i(1, 1))
	assert_eq(arena.bombs.get(Vector2i(1, 1)), bomb, "lies in the launcher, on the grid")
	assert_false(bomb.is_lobbed)


# --- Pickups landing -----------------------------------------------------------------

func test_pickups_never_land_on_pickups() -> void:
	_build(["######", "#....#", "######"])
	for x in range(1, 4):
		arena.spawn_powerup(Vector2i(x, 1), Powerup.Type.KICK)
	assert_eq(arena.powerup_landing_spots(Arena.NO_EXIT), [Vector2i(4, 1)] as Array[Vector2i], "the one free tile")
	arena.place_bomb(Vector2i(4, 1), 1)
	assert_eq(arena.powerup_landing_spots(Arena.NO_EXIT), [Vector2i(4, 1)] as Array[Vector2i],
		"nowhere else: under the bomb")
	arena.spawn_powerup(Vector2i(4, 1), Powerup.Type.SPEED)
	assert_true(arena.powerup_landing_spots(Arena.NO_EXIT).is_empty(), "every tile has one")


func test_a_pickup_coming_down_on_another_goes_on_elsewhere() -> void:
	_build(["######", "#....#", "######"])
	arena.throw_powerup(Powerup.Type.KICK, Grid.grid_to_world(Vector2i(1, 1)), Vector2i(3, 1))
	var first := arena.spawn_powerup(Vector2i(3, 1), Powerup.Type.SPEED)  # got there first
	assert_true(await _until_landed())
	assert_eq(arena.powerups.get(Vector2i(3, 1)), first, "still the one that was there")
	assert_eq(arena.powerups.size(), 2, "the other landed somewhere else")


func test_with_nowhere_to_land_a_pickup_is_lost() -> void:
	_build(["####", "#..#", "####"])
	arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.KICK)
	arena.throw_powerup(Powerup.Type.SPEED, Grid.grid_to_world(Vector2i(1, 1)), Vector2i(2, 1))
	var last := arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.THROW)  # took the last tile
	assert_true(await _until_landed())
	assert_eq(arena.powerups.size(), 2, "lost")
	assert_eq(arena.powerups.get(Vector2i(2, 1)), last)
	arena.throw_powerup(Powerup.Type.SPEED, Vector2.ZERO, arena._pick_landing_spot(Arena.NO_EXIT))
	assert_true(arena._flying_powerups.is_empty(), "nothing thrown: nowhere to go")


func test_knocked_out_of_fire_with_nowhere_to_go_it_burns() -> void:
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.KNOCK_AWAY
	_build(["####", "#..#", "####"])
	var curse := arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.CURSE_INVERT)
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.KICK)
	curse._is_immune = false
	curse.force_destroy()
	assert_true(curse.is_queued_for_deletion(), "burnt after all")
	assert_false(arena.powerups.has(Vector2i(1, 1)))


func test_a_pickup_can_lie_under_a_bomb() -> void:
	_build(["####", "#..#", "####"])
	arena.place_bomb(Vector2i(1, 1), 1)
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.KICK)
	arena.throw_powerup(Powerup.Type.SPEED, Grid.grid_to_world(Vector2i(2, 1)),
		arena._pick_landing_spot(Vector2i(2, 1)))
	assert_true(await _until_landed())
	assert_true(arena.powerups.has(Vector2i(1, 1)), "under the bomb")
	assert_eq(arena.get_cell_type(Vector2i(1, 1)), Arena.CellType.BOMB, "the bomb's tile still")


# --- Blink and the panic button ------------------------------------------------------

func test_blink_lands_on_a_pickup_only_if_nowhere_else_never_a_curse() -> void:
	_build(["######", "#....#", "######"])
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.CURSE_INVERT)
	arena.spawn_powerup(Vector2i(3, 1), Powerup.Type.KICK)
	for i in 20:
		assert_eq(arena.blink_target(player), Vector2i(4, 1), "the free tile first")
	arena.spawn_powerup(Vector2i(4, 1), Powerup.Type.ITEM_SMOKE)
	var landed := {}
	for i in 40:
		landed[arena.blink_target(player)] = true
	assert_eq(landed.keys().size(), 2, "on the kick or the item: %s" % [landed.keys()])
	assert_false(landed.has(Vector2i(2, 1)), "never the curse")
	arena.powerups[Vector2i(3, 1)].queue_free()
	arena._on_powerup_removed(Vector2i(3, 1))
	arena.powerups[Vector2i(4, 1)].queue_free()
	arena._on_powerup_removed(Vector2i(4, 1))
	arena.spawn_powerup(Vector2i(3, 1), Powerup.Type.CURSE_SPEED)
	arena.spawn_powerup(Vector2i(4, 1), Powerup.Type.CURSE_BOMBS)
	assert_eq(arena.blink_target(player), Arena.NO_EXIT, "only curses: nowhere")
