extends TestCase
## Parachute drops (Airdrops): every so often during the round a pickup
## comes down by parachute onto a random free tile.

const ArenaScene := preload("res://game/arena/arena.tscn")

var arena: Arena


func before_each() -> void:
	super.before_each()
	GameSettings.powerup_immunity_time = 0.0


func _build(rows: Array[String] = ["#######", "#.....#", "#.....#", "#######"]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))


func test_a_called_in_drop_lands_as_a_pickup() -> void:
	_build()
	arena.airdrops.call_in(Vector2i(3, 1), Powerup.Type.KICK)
	assert_eq(arena.airdrops.incoming().size(), 1, "on its way")
	assert_false(arena.powerups.has(Vector2i(3, 1)), "not down yet")
	await wait_seconds(ParachuteDrop.FALL_TIME + 0.2)
	assert_true(arena.powerups.has(Vector2i(3, 1)), "down")
	assert_eq((arena.powerups[Vector2i(3, 1)] as Powerup).type, Powerup.Type.KICK)
	assert_true(arena.airdrops.incoming().is_empty())


func test_a_drop_on_a_tile_taken_meanwhile_lands_next_to_it() -> void:
	_build()
	arena.airdrops.call_in(Vector2i(3, 1), Powerup.Type.KICK)
	arena.place_bomb(Vector2i(3, 1), 1, Color.WHITE, 10.0)
	await wait_seconds(ParachuteDrop.FALL_TIME + 0.2)
	assert_false(arena.powerups.has(Vector2i(3, 1)))
	assert_eq(arena.powerups.size(), 1, "on a free tile nearby")


func test_drops_come_every_so_often_once_the_round_is_on() -> void:
	GameSettings.airdrop_interval = 1.0
	GameSettings.airdrop_randomness = 0.0
	_build()
	await wait_seconds(1.3)
	assert_true(arena.airdrops.incoming().is_empty(), "not before the round starts")
	arena.airdrops.start()
	await wait_seconds(1.3)
	assert_eq(arena.airdrops.incoming().size(), 1)


func test_no_drops_with_the_interval_at_zero() -> void:
	GameSettings.airdrop_interval = 0.0
	_build()
	arena.airdrops.start()
	await wait_seconds(1.5)
	assert_true(arena.airdrops.incoming().is_empty())


func test_two_drops_dont_aim_at_one_tile() -> void:
	_build(["#####", "#...#", "#####"])
	arena.airdrops.call_in(Vector2i(1, 1))
	arena.airdrops.call_in(Vector2i(2, 1))
	assert_eq(arena.airdrops.landing_spots(), [Vector2i(3, 1)] as Array[Vector2i])


func test_no_curses_come_down_unless_allowed() -> void:
	GameSettings.powerup_share = 0
	GameSettings.blessing_drop_chance = 0
	GameSettings.item_drop_chance = 0
	GameSettings.curse_drop_chance = 100
	for i in 20:
		assert_false(Powerup.is_curse(Powerup.roll_airdrop(i / 20.0)))
	GameSettings.airdrop_curses = true
	assert_true(Powerup.is_curse(Powerup.roll_airdrop(0.5)))
