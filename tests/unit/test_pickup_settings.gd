extends TestCase
## The match rules for pickups (the Pickups tab): how long they lie about,
## what fire does to them, crates holding several, the most anyone can have,
## kicking and throwing, the blessings', curses' and items' own rules, and
## what everyone starts a round with.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const GameScene := preload("res://game/game.tscn")

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.bomb_move_delay = 0.03
	GameSettings.bomb_fly_delay = 0.03


func _build(rows: Array[String] = ["#########", "#.......#", "#.......#", "#.......#", "#########"],
		at := Vector2i(1, 1)) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	arena.seed_random(9)
	player = _add_player(at, 1)


func _add_player(at: Vector2i, id: int) -> Player:
	var added: Player = PlayerScene.instantiate()
	added.player_id = id
	added.arena = arena
	add_temp(added)
	added.spawn_at(at)
	arena.register_player(added)
	added.apply_starting_stats()
	return added


func _until_landed() -> bool:
	for i in 200:
		if arena._flying_powerups.is_empty():
			return true
		await get_tree().process_frame
	return false


# --- On the floor --------------------------------------------------------------------

func test_each_kind_lies_on_the_floor_its_own_time() -> void:
	GameSettings.powerup_lifetime = 0.3
	GameSettings.curse_lifetime = 0.0
	_build()
	var plain := arena.spawn_powerup(Vector2i(3, 2), Powerup.Type.KICK)
	var curse := arena.spawn_powerup(Vector2i(5, 2), Powerup.Type.CURSE_INVERT)
	await wait_seconds(0.5)
	assert_false(is_instance_valid(plain) and not plain.is_queued_for_deletion(), "vanished")
	assert_false(arena.powerups.has(Vector2i(3, 2)))
	assert_eq(arena.powerups.get(Vector2i(5, 2)), curse, "0: it stays")


func test_new_pickups_can_be_burnt_at_once_without_immunity() -> void:
	GameSettings.powerup_immunity_time = 0.0
	_build()
	var lying := arena.spawn_powerup(Vector2i(3, 2), Powerup.Type.KICK)
	await get_tree().process_frame
	lying.destroy()
	assert_true(lying.is_queued_for_deletion())


func test_fire_can_leave_a_plain_power_up_alone() -> void:
	GameSettings.powerup_when_blasted = GameSettings.CurseWhenBlasted.UNAFFECTED
	_build()
	var lying := arena.spawn_powerup(Vector2i(3, 2), Powerup.Type.KICK)
	lying._is_immune = false
	lying.force_destroy()
	assert_false(lying.is_queued_for_deletion())


# --- Crates ----------------------------------------------------------------------------

func test_a_crate_can_hold_several() -> void:
	GameSettings.powerup_drop_chance = 1.0
	GameSettings.crate_max_pickups = 3
	GameSettings.crate_extra_pickup_chance = 100
	_build()
	arena._on_soft_block_destroyed(Vector2i(4, 2))
	assert_true(arena.powerups.has(Vector2i(4, 2)), "one where it stood")
	assert_eq(arena._flying_powerups.size(), 2, "two more fly out")
	assert_true(await _until_landed())
	assert_eq(arena.powerups.size(), 3)
	for cell: Vector2i in arena.powerups:
		assert_true(Vector2(cell - Vector2i(4, 2)).length() <= Arena.CRATE_DROP_RADIUS, "nearby: %s" % cell)


func test_no_extra_ones_at_0_percent() -> void:
	GameSettings.powerup_drop_chance = 1.0
	GameSettings.crate_max_pickups = 5
	GameSettings.crate_extra_pickup_chance = 0
	_build()
	arena._on_soft_block_destroyed(Vector2i(4, 2))
	assert_eq(arena.powerups.size(), 1)
	assert_true(arena._flying_powerups.is_empty())


func test_lucky_crates_drop_the_kinds_allowed() -> void:
	GameSettings.blessing_lucky_powerups = false
	GameSettings.blessing_lucky_blessings = false
	GameSettings.blessing_lucky_items = false
	GameSettings.blessing_lucky_curses = true
	for i in 50:
		assert_true(Powerup.is_curse(Powerup.roll_lucky((i + 0.5) / 50.0)), "only curses")
	GameSettings.blessing_lucky_curses = false
	for i in 50:
		assert_false(Powerup.is_curse(Powerup.roll_lucky((i + 0.5) / 50.0)), "none allowed: plain power-ups")


# --- Power-ups -------------------------------------------------------------------------

func test_power_ups_stop_at_the_most_anyone_can_have() -> void:
	GameSettings.max_bombs_cap = 2
	GameSettings.bomb_range_cap = 2
	GameSettings.speed_powerups_cap = 1
	_build()
	for type: Powerup.Type in [Powerup.Type.EXTRA_BOMB, Powerup.Type.FIRE_RANGE, Powerup.Type.SPEED]:
		for i in 3:
			var powerup: Powerup = Powerup.new()
			powerup.type = type
			powerup.apply_effect(player)
			powerup.free()
	assert_eq(player.max_bombs, 2)
	assert_eq(player.bomb_range, 2)
	assert_almost_eq(player.speed_bonus, GameSettings.speed_powerup_bonus)


func test_a_kick_sends_a_bomb_no_further_than_set() -> void:
	GameSettings.kick_distance = 2
	_build()
	var bomb := arena.place_bomb(Vector2i(2, 2), 1)
	arena.kick_bomb(Vector2i(2, 2), Vector2i.RIGHT, GameSettings.kick_distance)
	await wait_seconds(0.5)
	assert_eq(bomb.grid_pos, Vector2i(4, 2), "two tiles")
	assert_false(bomb.is_moving)


func test_kicked_bombs_can_slide_under_players() -> void:
	_build()
	_add_player(Vector2i(4, 2), 2)
	assert_false(arena.can_bomb_move_to(Vector2i(4, 2)), "stops at them")
	GameSettings.kick_through_players = true
	assert_true(arena.can_bomb_move_to(Vector2i(4, 2)), "slides on under them")


func test_thrown_bombs_can_come_in_on_the_other_side() -> void:
	GameSettings.bomb_throw_distance = 3
	GameSettings.throw_wraps = true
	_build()
	var bomb := arena.place_bomb(Vector2i(6, 2), 1)
	arena.throw_bomb(Vector2i(6, 2), Vector2i.RIGHT)
	await wait_seconds(0.6)
	assert_false(bomb.is_flying)
	assert_eq(bomb.grid_pos, Vector2i(2, 2), "7, then over the wall to 1, then 2")
	GameSettings.throw_wraps = false
	var other := arena.place_bomb(Vector2i(6, 1), 1)
	arena.throw_bomb(Vector2i(6, 1), Vector2i.RIGHT)
	await wait_seconds(0.6)
	assert_eq(other.grid_pos, Vector2i(7, 1), "off: comes down at the wall")


# --- Curses ----------------------------------------------------------------------------

func test_curse_visions_show_on_every_screen_when_screens_are_shared() -> void:
	_build()
	var other := _add_player(Vector2i(5, 2), 2)
	assert_true(arena.visions.shows_everyones(), "one machine: everyone's")
	other.peer = 7
	assert_false(arena.visions.shows_everyones(), "each on their own: their own")
	GameSettings.curse_visions_everyone = true
	assert_true(arena.visions.shows_everyones(), "unless the rules say everyone's")


func test_an_emp_can_switch_off_blessings_and_items() -> void:
	_build()
	player.add_blessing(Player.BlessingType.MAGNET)
	player.add_blessing(Player.BlessingType.GHOST)
	player.items.take(Player.ItemType.SMOKE)
	player.add_curse(Player.CurseType.EMP)
	assert_true(player.has_blessing(Player.BlessingType.MAGNET), "off by default: blessings work")
	GameSettings.curse_emp_blessings_items = true
	assert_false(player.has_blessing(Player.BlessingType.MAGNET), "switched off")
	assert_true(player.is_ghost(), "but a ghost stays one")
	player.items.interact()
	assert_eq(player.items.held, Player.ItemType.SMOKE, "can't be used")


# --- Blessings -------------------------------------------------------------------------

func test_blink_ends_once_its_escapes_are_used() -> void:
	GameSettings.blessing_blink_charges = 1
	_build()
	player.add_blessing(Player.BlessingType.BLINK)
	assert_eq(player.blink_charges, 1)
	arena.explode_at(Vector2i(1, 1), 0)
	arena._apply_cells_to_players()
	assert_true(player.is_alive, "blinked away")
	assert_false(player.has_blessing(Player.BlessingType.BLINK), "used up")


func test_max_fire_and_frenzy_can_add_a_set_amount() -> void:
	GameSettings.blessing_max_fire_range = 2
	GameSettings.blessing_frenzy_bombs = 1
	_build()
	player.add_blessing(Player.BlessingType.MAX_FIRE)
	assert_eq(arena.place_player_bomb(player, Vector2i(1, 1)).explosion_range, player.bomb_range + 2)
	player.add_blessing(Player.BlessingType.FRENZY)
	for i in player.max_bombs:
		player._bomb_reloads.append(10.0)  # (all their own bombs out)
	player.spawn_at(Vector2i(2, 1))
	player.bomb_placed.connect(func(cell: Vector2i) -> void:
		arena.place_player_bomb(player, cell)
		player._bomb_reloads.append(10.0))
	assert_true(player._try_place_bomb(), "one more than they have")
	player.spawn_at(Vector2i(3, 1))
	assert_false(player._try_place_bomb(), "but no more")


func test_a_ghost_can_pick_things_up() -> void:
	_build()
	player.add_blessing(Player.BlessingType.GHOST)
	var lying := arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.KICK)
	arena._apply_cells_to_players()
	assert_false(lying.is_queued_for_deletion(), "floats over it")
	GameSettings.blessing_ghost_pickups = true
	arena._apply_cells_to_players()
	assert_true(player.has_kick, "picked up")


func test_chomper_rules() -> void:
	_build()
	player.add_blessing(Player.BlessingType.CHOMP)
	assert_true(player._chomps_instead(), "no bombs")
	GameSettings.blessing_chomp_bombs = true
	assert_false(player._chomps_instead(), "bombs too")
	GameSettings.blessing_chomp_can_end = false
	player.use_interact()
	assert_true(player.has_blessing(Player.BlessingType.CHOMP), "can't end it early")
	GameSettings.blessing_chomp_can_end = true
	player.use_interact()
	assert_false(player.has_blessing(Player.BlessingType.CHOMP), "ended")


func test_a_chomper_can_eat_bombs() -> void:
	_build()
	player.add_blessing(Player.BlessingType.CHOMP)
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	assert_false(walk_tile(player, Vector2i.RIGHT), "a bomb in the way")
	GameSettings.blessing_chomp_eats_bombs = true
	for i in 60:
		if player.grid_pos == Vector2i(2, 1):
			break
		player.walk(Vector2.RIGHT, 1.0 / 60.0)
		arena._eat_bombs_for_chompers()
	assert_eq(player.grid_pos, Vector2i(2, 1), "eaten: on they go")
	assert_true(bomb.is_defused())
	assert_false(arena.has_bomb_at(Vector2i(2, 1)))
	var own := arena.place_bomb(Vector2i(2, 1), 1, Color.WHITE, -1.0, &"bomb_place", 1)
	arena._eat_bombs_for_chompers()
	assert_true(own.is_defused(), "their own too")


func test_blessings_can_spread() -> void:
	_build()
	var other := _add_player(Vector2i(1, 1), 2)
	player.add_blessing(Player.BlessingType.MAGNET)
	arena._spread_blessings()
	assert_false(other.has_active_blessing(), "off by default")
	GameSettings.blessings_spread = true
	arena._spread_blessings()
	assert_true(other.has_blessing(Player.BlessingType.MAGNET))


# --- Items -----------------------------------------------------------------------------

func test_items_can_be_used_several_times_and_carried_several() -> void:
	GameSettings.item_uses = 2
	GameSettings.item_capacity = 2
	_build()
	player.items.take(Player.ItemType.SHOCKWAVE)
	player.items.take(Player.ItemType.SMOKE)
	assert_true(player.items.is_full())
	assert_eq(player.items.all_items(), [Player.ItemType.SHOCKWAVE, Player.ItemType.SMOKE] as Array[Player.ItemType])
	player.items.interact()
	assert_eq(player.items.held, Player.ItemType.SHOCKWAVE, "one use left")
	player.items.interact()
	assert_eq(player.items.held, Player.ItemType.SMOKE, "used up: the next one")
	assert_eq(player.items.uses_left, 2)
	assert_false(player.items.is_full())


func test_a_remote_bomb_can_go_off_by_itself_too() -> void:
	GameSettings.item_remote_bomb_fuse = 1.5
	_build()
	player.items.take(Player.ItemType.REMOTE_BOMB)
	player.items.interact()
	var bomb: Bomb = arena.bombs[Vector2i(1, 1)]
	assert_almost_eq(bomb.fuse_left(), 1.5, 0.1)
	player.items.interact()
	assert_true(bomb.has_exploded(), "still theirs to set off sooner")


func _crosshair_moves(type: Player.ItemType) -> float:
	player.items.take(type)
	player.items.interact()
	var from := player.items.aim
	player.items.steer(Vector2.RIGHT, 0.1)
	return (player.items.aim.x - from.x) / Grid.TILE_SIZE


func test_each_aimed_item_has_its_own_crosshair_speed() -> void:
	GameSettings.item_teleport_aim_speed = 10.0
	GameSettings.item_orbital_aim_speed = 5.0
	_build()
	assert_almost_eq(_crosshair_moves(Player.ItemType.TELEPORT), 1.0, 0.01)
	player.items.cancel_aim()
	player.items.held = Player.ItemType.NONE
	assert_almost_eq(_crosshair_moves(Player.ItemType.ORBITAL), 0.5, 0.01)


func test_the_crosshair_ignores_the_players_speed() -> void:
	GameSettings.item_teleport_aim_speed = 10.0
	_build()
	player.speed_bonus = 5.0
	assert_almost_eq(_crosshair_moves(Player.ItemType.TELEPORT), 1.0, 0.01)


func test_portals_can_keep_bombs_out() -> void:
	_build()
	arena.add_portal(Vector2i(2, 2), 1500, Color.WHITE)
	assert_eq(arena.bomb_teleporter_id(Vector2i(2, 2)), 1500)
	GameSettings.item_portals_carry_bombs = false
	assert_eq(arena.bomb_teleporter_id(Vector2i(2, 2)), -1)
	assert_eq(arena.get_teleporter_id(Vector2i(2, 2)), 1500, "players still go through")


# --- At the start of each round --------------------------------------------------------

func test_everyone_can_start_a_round_with_pickups() -> void:
	GameSettings.round_countdown = false
	GameSettings.start_curse = Powerup.Type.CURSE_SLUGGISH
	GameSettings.start_blessing = GameSettings.START_RANDOM
	GameSettings.start_item = Powerup.Type.ITEM_SMOKE
	var game: Game = add_temp(GameScene.instantiate())
	await get_tree().process_frame
	for each in game.players:
		assert_true(each.has_curse(Player.CurseType.SLUGGISH))
		assert_true(each.has_active_blessing(), "a random one")
		assert_eq(each.items.held, Player.ItemType.SMOKE)


func test_starting_pickup_choices() -> void:
	var choices := SettingsCatalog.choices_for({ "key": "start_item", "options_from": "start_items" })
	assert_eq(choices[0], [GameSettings.START_NONE, "Nothing"])
	assert_eq(choices[1], [GameSettings.START_RANDOM, "A random one"])
	assert_eq(choices.size(), 2 + 16)
	assert_has(choices, [Powerup.Type.ITEM_SMOKE, "Smoke Bomb"])
