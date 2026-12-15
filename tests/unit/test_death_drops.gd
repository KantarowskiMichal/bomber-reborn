extends TestCase
## A player dies: their power-ups go with them, or a share of them flies off
## (GameSettings.death_drops, death_drop_percent) in a high arc - onto tiles
## around where they died, or all over the arena.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.starting_max_bombs = 1
	GameSettings.starting_bomb_range = 1
	GameSettings.starting_has_kick = false
	GameSettings.starting_has_throw = false
	GameSettings.speed_powerup_bonus = 1.0


## A 9x9 open arena, the player in the middle - with 3 extra bombs, 2 more
## fire, 1 speed and kick: 7 power-ups picked up.
func _build() -> void:
	var rows: Array[String] = ["###########"]
	for i in 9:
		rows.append("#.........#")
	rows.append("###########")
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(5, 5))
	arena.register_player(player)
	player.apply_starting_stats()
	player.max_bombs += 3
	player.bomb_range += 2
	player.speed_bonus += 1.0
	player.has_kick = true


func _until_landed() -> bool:
	for i in 200:
		if arena._flying_powerups.is_empty():
			return true
		await get_tree().process_frame
	return false


func test_the_power_ups_picked_up() -> void:
	_build()
	var collected := player.collected_powerups()
	assert_eq(collected.size(), 7)
	assert_eq(collected.count(Powerup.Type.EXTRA_BOMB), 3)
	assert_eq(collected.count(Powerup.Type.FIRE_RANGE), 2)
	assert_eq(collected.count(Powerup.Type.SPEED), 1)
	assert_eq(collected.count(Powerup.Type.KICK), 1)
	assert_eq(collected.count(Powerup.Type.THROW), 0)
	GameSettings.starting_has_kick = true
	assert_eq(player.collected_powerups().count(Powerup.Type.KICK), 0, "started with it: not picked up")


func test_power_ups_go_with_the_player() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.NONE
	_build()
	player.kill()
	assert_true(arena._flying_powerups.is_empty())


func test_all_scatter_around_where_they_died() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_percent = 100
	GameSettings.death_drop_radius = 2.5
	_build()
	player.kill()
	assert_eq(arena._flying_powerups.size(), 7, "all of them, in the air")
	for powerup: Powerup in arena._flying_powerups.values():
		assert_true(powerup.is_flying())
		assert_eq(powerup.position, Grid.grid_to_world(Vector2i(5, 5)), "from where they died")
	assert_true(await _until_landed())
	assert_eq(arena.powerups.size(), 7, "lying there now")
	for cell: Vector2i in arena.powerups:
		assert_true(Vector2(cell - Vector2i(5, 5)).length() <= GameSettings.death_drop_radius, "near: %s" % cell)


func test_a_share_scatters_all_over_the_arena_at_radius_0() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_radius = 0.0  # anywhere
	GameSettings.death_drop_percent = 50
	_build()
	player.kill()
	assert_eq(arena._flying_powerups.size(), 4, "half of 7, rounded")
	assert_true(await _until_landed())
	assert_eq(arena.powerups.size(), 4)
	var types := arena.powerups.values().map(func(p: Powerup) -> Powerup.Type: return p.type)
	for type: Powerup.Type in types:
		assert_false(Powerup.is_curse(type))


func test_nothing_flies_off_at_zero_percent() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_percent = 0
	_build()
	player.kill()
	assert_true(arena._flying_powerups.is_empty())


func test_leaving_the_round_isnt_dying() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_percent = 100
	_build()
	player.leave_round()
	assert_true(arena._flying_powerups.is_empty())


func test_only_the_host_drops_them() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_percent = 100
	_build()
	arena.authority = false  # a client: the host sends the drops
	player.kill()
	assert_true(arena._flying_powerups.is_empty())


func test_nearby_drops_go_farther_when_theres_no_room_close() -> void:
	_build()
	for x in range(1, 10):
		for y in range(1, 10):
			if Vector2(Vector2i(x, y) - Vector2i(5, 5)).length() <= Arena.NEARBY_DROP_RADIUS:
				arena.place_bomb(Vector2i(x, y), 1)
	var spot := arena._pick_landing_spot_near(Vector2i(5, 5))
	assert_ne(spot, Arena.NO_EXIT)
	assert_almost_eq(Vector2(spot - Vector2i(5, 5)).length(), sqrt(8.0), 0.001, "the nearest free ones (2, 2) away")


func test_they_scatter_within_the_radius_set() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_percent = 100
	GameSettings.death_drop_radius = 1.0
	_build()
	player.kill()
	assert_true(await _until_landed())
	for cell: Vector2i in arena.powerups:
		assert_true(Vector2(cell - Vector2i(5, 5)).length() <= 1.5, "next to them, or the nearest room: %s" % cell)


func test_the_old_all_over_the_arena_choice_is_scatter_anywhere() -> void:
	var path := "user://test_old_death_drops.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value(GameSettings.SECTION, "death_drops", 2)
	cfg.save(path)
	GameSettings.load_settings(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(GameSettings.death_drops, GameSettings.DeathDrops.SCATTER)
	assert_eq(GameSettings.death_drop_radius, 0.0)


func test_items_they_carried_scatter_with_the_setting() -> void:
	GameSettings.item_capacity = 2
	_build()
	player.items.take(Player.ItemType.SMOKE)
	player.items.take(Player.ItemType.DECOY)
	GameSettings.item_drop_on_death = true
	player.kill()
	assert_true(await _until_landed())
	var types := arena.powerups.values().map(func(p: Powerup) -> Powerup.Type: return p.type)
	assert_has(types, Powerup.Type.ITEM_SMOKE)
	assert_has(types, Powerup.Type.ITEM_DECOY)
