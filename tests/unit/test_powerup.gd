extends TestCase

const PowerupScene := preload("res://game/powerup/powerup.tscn")
const PlayerScene := preload("res://game/player/player.tscn")


func _player() -> Player:
	return add_temp(PlayerScene.instantiate())


func _powerup(type: Powerup.Type) -> Powerup:
	var powerup: Powerup = PowerupScene.instantiate()
	powerup.setup(Vector2i(1, 1), type)
	return add_temp(powerup)


func test_drop_weights_add_up_to_one() -> void:
	var total := 0.0
	for entry in Powerup.DROP_WEIGHTS:
		total += entry["weight"]
	assert_almost_eq(total, 1.0)


func test_roll_type_follows_drop_table() -> void:
	var expected := {
		0.0: Powerup.Type.EXTRA_BOMB,
		0.1: Powerup.Type.EXTRA_BOMB,
		0.3: Powerup.Type.FIRE_RANGE,
		0.5: Powerup.Type.SPEED,
		0.6: Powerup.Type.THROW,
		0.7: Powerup.Type.KICK,
		0.8: Powerup.Type.CURSE_SPEED,
		0.9: Powerup.Type.CURSE_INVERT,
		0.97: Powerup.Type.CURSE_BOMBS,
		0.9999: Powerup.Type.CURSE_BOMBS,
	}
	for roll: float in expected:
		assert_eq(Powerup.roll_type(roll), expected[roll], "roll %s" % roll)


func test_the_curse_share_decides_curses_vs_power_ups() -> void:
	var curses_at := func(chance: float) -> int:
		var count := 0
		for i in 1000:
			if Powerup.is_curse(Powerup.roll_type((i + 0.5) / 1000.0, chance)):
				count += 1
		return count
	assert_eq(curses_at.call(0.25), 250, "the default: as the table")
	assert_eq(curses_at.call(0.0), 0, "never a curse")
	assert_eq(curses_at.call(1.0), 1000, "always a curse")
	assert_eq(curses_at.call(0.6), 600)


func test_each_group_keeps_its_proportions() -> void:
	# All curses: speed 10, invert 8, bombs 7 of 25.
	assert_eq(Powerup.roll_type(0.0, 1.0), Powerup.Type.CURSE_SPEED)
	assert_eq(Powerup.roll_type(0.39, 1.0), Powerup.Type.CURSE_SPEED)
	assert_eq(Powerup.roll_type(0.41, 1.0), Powerup.Type.CURSE_INVERT)
	assert_eq(Powerup.roll_type(0.73, 1.0), Powerup.Type.CURSE_BOMBS)
	# No curses: extra bomb 20, fire 20, speed 15, throw 10, kick 10 of 75.
	assert_eq(Powerup.roll_type(0.26, 0.0), Powerup.Type.EXTRA_BOMB)
	assert_eq(Powerup.roll_type(0.27, 0.0), Powerup.Type.FIRE_RANGE)
	assert_eq(Powerup.roll_type(0.9999, 0.0), Powerup.Type.KICK)


func test_crates_drop_by_the_setting() -> void:
	GameSettings.powerup_share = 0
	GameSettings.curse_drop_chance = 100
	GameSettings.blessing_drop_chance = 0
	GameSettings.item_drop_chance = 0
	GameSettings.powerup_drop_chance = 1.0
	var arena: Arena = add_temp(preload("res://game/arena/arena.tscn").instantiate())
	arena.build(TestCase.level_from_rows(["#####", "#sss#", "#####"]))
	for x in range(1, 4):
		arena._on_soft_block_destroyed(Vector2i(x, 1))
	assert_eq(arena.powerups.size(), 3)
	for powerup: Powerup in arena.powerups.values():
		assert_true(Powerup.is_curse(powerup.type), "only curses at 100%")


func test_every_type_has_display_info() -> void:
	for type in Powerup.Type.values():
		assert_true(Powerup.INFO.has(type), Powerup.Type.keys()[type])


func test_is_curse() -> void:
	assert_true(Powerup.is_curse(Powerup.Type.CURSE_INVERT))
	assert_false(Powerup.is_curse(Powerup.Type.KICK))


func test_setup_sets_position_and_visuals() -> void:
	var powerup := _powerup(Powerup.Type.KICK)
	assert_eq(powerup.grid_pos, Vector2i(1, 1))
	assert_eq(powerup.position, Grid.grid_to_world(Vector2i(1, 1)))
	assert_eq(powerup.get_node("Visual/Icon").texture, Powerup.INFO[Powerup.Type.KICK]["icon"])
	assert_eq(powerup.get_node("Visual/Badge").texture, Powerup.BADGE)


func test_curses_use_curse_badge() -> void:
	var powerup := _powerup(Powerup.Type.CURSE_BOMBS)
	assert_eq(powerup.get_node("Visual/Badge").texture, Powerup.CURSE_BADGE)


func test_positive_effects() -> void:
	var player := _player()
	player.max_bombs = 1
	player.bomb_range = 1
	_powerup(Powerup.Type.EXTRA_BOMB).apply_effect(player)
	_powerup(Powerup.Type.FIRE_RANGE).apply_effect(player)
	_powerup(Powerup.Type.SPEED).apply_effect(player)
	_powerup(Powerup.Type.KICK).apply_effect(player)
	_powerup(Powerup.Type.THROW).apply_effect(player)
	assert_eq(player.max_bombs, 2)
	assert_eq(player.bomb_range, 2)
	assert_almost_eq(player.speed_bonus, GameSettings.speed_powerup_bonus)
	_powerup(Powerup.Type.SPEED).apply_effect(player)
	assert_almost_eq(player.speed_bonus, GameSettings.speed_powerup_bonus * 2, 0.0001, "stacks by adding")
	assert_true(player.has_kick)
	assert_true(player.has_throw)


func test_curse_effects() -> void:
	var expected := {
		Powerup.Type.CURSE_SPEED: Player.CurseType.SPEED,
		Powerup.Type.CURSE_INVERT: Player.CurseType.INVERT,
		Powerup.Type.CURSE_BOMBS: Player.CurseType.BOMBS,
	}
	for type: Powerup.Type in expected:
		var player := _player()
		_powerup(type).apply_effect(player)
		assert_eq(player.active_curse, expected[type])


func test_collect_emits_signal_once() -> void:
	var player := _player()
	var powerup := _powerup(Powerup.Type.EXTRA_BOMB)
	var count := [0]
	powerup.collected.connect(func() -> void: count[0] += 1)
	assert_true(powerup.try_collect(player))
	assert_false(powerup.try_collect(player), "can't collect twice")
	assert_eq(count[0], 1)


func test_cursed_player_cannot_pick_up_another_curse() -> void:
	var player := _player()
	player.apply_curse(Player.CurseType.INVERT)
	assert_false(_powerup(Powerup.Type.CURSE_SPEED).try_collect(player))
	assert_eq(player.active_curse, Player.CurseType.INVERT)
	assert_true(_powerup(Powerup.Type.KICK).try_collect(player), "positive power-ups still work")


func test_immune_powerup_survives_explosion_but_not_force_destroy() -> void:
	var powerup := _powerup(Powerup.Type.KICK)
	var destroyed := [false]
	powerup.destroyed.connect(func() -> void: destroyed[0] = true)
	powerup.destroy()
	assert_false(destroyed[0], "immune right after spawning")
	powerup.force_destroy()
	assert_true(destroyed[0])


func test_destroy_works_after_immunity() -> void:
	var powerup := _powerup(Powerup.Type.KICK)
	var destroyed := [false]
	powerup.destroyed.connect(func() -> void: destroyed[0] = true)
	await wait_seconds(GameSettings.powerup_immunity_time + 0.1)
	powerup.destroy()
	assert_true(destroyed[0])


func test_crates_drop_power_ups_by_their_chances() -> void:
	GameSettings.powerup_share = 100
	GameSettings.curse_drop_chance = 0
	GameSettings.blessing_drop_chance = 0
	GameSettings.item_drop_chance = 0
	for entry: Dictionary in Powerup.power_weights():
		GameSettings.set("powerup_%s_weight" % (Powerup.Type.keys()[entry["type"]] as String).to_lower(), 0)
	GameSettings.powerup_kick_weight = 100
	for i in 20:
		assert_eq(Powerup.roll_drop((i + 0.5) / 20.0), Powerup.Type.KICK)
		assert_eq(Powerup.roll_power((i + 0.5) / 20.0), Powerup.Type.KICK, "a lucky crate too")
