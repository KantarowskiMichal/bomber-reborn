extends TestCase
## Items (see Player.ItemType, ItemUser, Gadgets): picked up one at a time
## (GameSettings.item_when_holding, item_when_blasted), used with the
## interact button - after a ghost or chomper is done with it.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.explosion_duration = 0.2
	GameSettings.bomb_fuse_time = 10.0


func _build(rows: Array[String] = ["#########", "#.......#", "#.......#", "#.......#", "#########"],
		at := Vector2i(1, 1)) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	arena.seed_random(3)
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


func _give(item: Player.ItemType, who: Player = null) -> void:
	(who if who else player).items.take(item)


func _item_on_floor(cell: Vector2i, type: Powerup.Type) -> Powerup:
	var powerup := arena.spawn_powerup(cell, type)
	powerup._is_immune = false
	return powerup


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


# --- Holding ------------------------------------------------------------------

func test_a_share_of_drops_are_items() -> void:
	var weights := Powerup.item_weights()
	assert_eq(weights.size(), 14)
	var items := 0
	for i in 1000:
		if Powerup.is_item(Powerup.roll_type((i + 0.5) / 1000.0, 0.25, 0.1, Powerup.blessing_weights(), 0.1, weights)):
			items += 1
	assert_eq(items, 100, "10%")


func test_picking_one_up_holds_it() -> void:
	_build()
	_item_on_floor(Vector2i(2, 1), Powerup.Type.ITEM_SHOCKWAVE)
	player.try_move(Vector2i.RIGHT)
	await _frames(2)
	assert_eq(player.items.held, Player.ItemType.SHOCKWAVE)


func test_holding_one_leaves_others_by_default() -> void:
	_build()
	_give(Player.ItemType.DECOY)
	var other := _item_on_floor(Vector2i(2, 1), Powerup.Type.ITEM_SMOKE)
	arena._offer_powerup(player, other)
	assert_eq(player.items.held, Player.ItemType.DECOY)
	assert_false(other.is_queued_for_deletion())


func test_holding_one_can_swap_it() -> void:
	GameSettings.item_when_holding = GameSettings.ItemWhenHolding.REPLACE_KNOCK_OLD
	_build()
	_give(Player.ItemType.DECOY)
	arena._offer_powerup(player, _item_on_floor(Vector2i(2, 1), Powerup.Type.ITEM_SMOKE))
	assert_eq(player.items.held, Player.ItemType.SMOKE)
	var flying: Array = arena._flying_powerups.values()
	assert_eq((flying[0] as Powerup).type, Powerup.Type.ITEM_DECOY, "the old one flies off")


func test_fire_on_an_item_follows_its_rule() -> void:
	GameSettings.item_when_blasted = GameSettings.CurseWhenBlasted.UNAFFECTED
	_build()
	var item := _item_on_floor(Vector2i(3, 1), Powerup.Type.ITEM_MINE)
	item.force_destroy()
	assert_false(item.is_queued_for_deletion())


# --- The interact button ---------------------------------------------------------

func test_interact_ends_a_chomper_before_using_the_item() -> void:
	_build()
	_give(Player.ItemType.SHOCKWAVE)
	player.apply_blessing(Player.BlessingType.CHOMP)
	player.use_interact()
	assert_false(player.has_blessing(Player.BlessingType.CHOMP), "chomping's over")
	assert_eq(player.items.held, Player.ItemType.SHOCKWAVE, "the item's still there")
	player.use_interact()
	assert_eq(player.items.held, Player.ItemType.NONE, "now it's used")


# --- Each item --------------------------------------------------------------------

func test_a_mega_bomb_has_fire_across_the_arena_through_everything() -> void:
	_build()
	_give(Player.ItemType.MEGA_BOMB)
	player.use_interact()
	var bomb: Bomb = arena.bombs[player.grid_pos]
	assert_eq(bomb.explosion_range, 9)
	assert_true(bomb.super_bomb and bomb.pierce)
	assert_eq(player.items.held, Player.ItemType.NONE)


func test_the_laser_is_a_beam_from_the_sky_that_drifts_where_steered() -> void:
	GameSettings.item_laser_speed = 4.0
	GameSettings.item_laser_grip = 1.0
	_build(["#########", "#..s...#", "#.......#", "#########"])
	var victim := _add_player(Vector2i(5, 2), 2)
	_give(Player.ItemType.LASER)
	player.use_interact()
	assert_true(player.items.is_lasering() and player.items.holds_still())
	assert_eq(player.items.laser_pos, player.position, "it strikes where they stand")
	player.items.update(GameSettings.item_laser_warning + 0.01)
	assert_true(player.is_alive, "never its owner")
	# Pushed right, it picks up speed slowly (it drifts).
	player.items.steer(Vector2.RIGHT, 0.1)
	var first_step := player.items.laser_pos.x - player.position.x
	assert_true(first_step > 0.0 and first_step < 4.0 * Grid.TILE_SIZE * 0.1 * 0.5, "slow to get going: %s" % first_step)
	for i in 40:
		player.items.steer(Vector2.RIGHT, 0.05)
		player.items.update(0.0)
	assert_ne(arena.get_cell_type(Vector2i(3, 1)), Arena.CellType.SOFT_BLOCK, "burnt the crate on its way")
	player.items.laser_pos = victim.position
	player.items.update(0.0)
	assert_false(victim.is_alive, "burnt")
	player.items.update(GameSettings.item_laser_time)
	assert_false(player.items.is_lasering(), "burnt out")


func test_the_laser_leaves_a_scorched_trail() -> void:
	_build()
	_give(Player.ItemType.LASER)
	player.use_interact()
	var beam: LaserBeam = player.items._beam
	beam.warning = 0.0
	for i in 5:
		beam.position += Vector2(10, 0)
		beam._process(0.016)
	assert_true(beam._scorch.size() >= 4)


func test_an_orbital_strike_rains_missiles_where_its_aimed() -> void:
	GameSettings.item_orbital_delay = 0.1
	GameSettings.item_orbital_missiles = 3
	GameSettings.item_orbital_radius = 0.5
	_build(["###########", "#.........#", "###########"])
	var victim := _add_player(Vector2i(8, 1), 2)
	_give(Player.ItemType.ORBITAL)
	player.use_interact()
	assert_true(player.items.is_aiming())
	# The crosshair moves at their own speed, smoothly.
	player.items.steer(Vector2.RIGHT, 7.0 / player.get_speed())
	assert_eq(Grid.world_to_grid(player.items.aim), Vector2i(8, 1))
	assert_almost_eq(player.items.aim.x, Grid.grid_to_world(Vector2i(8, 1)).x, 0.5)
	player.use_interact()
	assert_eq(player.items.held, Player.ItemType.NONE)
	await wait_seconds(1.2)
	assert_false(victim.is_alive, "hit")


func test_the_panic_button_jumps_to_safety_and_shields() -> void:
	_build()
	arena.fill_mist(Vector2i(7, 3), LevelData.Tile.POISON_MIST)
	_give(Player.ItemType.PANIC)
	for i in 20:
		_give(Player.ItemType.PANIC)
		player.spawn_at(Vector2i(1, 1))
		player.use_interact()
		assert_ne(player.grid_pos, Vector2i(7, 3), "never into the poison")
	assert_true(player.is_invulnerable())
	arena.explode_at(player.grid_pos, 0)
	await _frames(2)
	assert_true(player.is_alive, "can't be hurt for a moment")


func test_the_teleport_jumps_only_where_you_can_stand() -> void:
	_build(["#######", "#..#..#", "#######"])
	_give(Player.ItemType.TELEPORT)
	player.use_interact()
	player.items.aim = Grid.grid_to_world(Vector2i(3, 1))
	player.use_interact()
	assert_eq(player.grid_pos, Vector2i(1, 1), "not into a wall")
	assert_true(player.items.is_aiming(), "still aiming")
	player.items.cancel_aim()
	assert_eq(player.items.held, Player.ItemType.TELEPORT, "put away: still theirs")
	player.use_interact()
	player.items.aim = Grid.grid_to_world(Vector2i(5, 1))
	player.use_interact()
	assert_eq(player.grid_pos, Vector2i(5, 1))


func test_a_remote_bomb_goes_off_when_told() -> void:
	_build()
	_give(Player.ItemType.REMOTE_BOMB)
	player.use_interact()
	var bomb: Bomb = arena.bombs[Vector2i(1, 1)]
	assert_true(bomb.remote)
	await wait_seconds(0.2)
	assert_false(bomb.has_exploded(), "no fuse")
	assert_true(player.items.is_busy())
	player.use_interact()
	assert_true(bomb.has_exploded())
	assert_eq(player.items.held, Player.ItemType.NONE)


func test_a_remote_bomb_gets_a_fuse_when_its_owner_dies() -> void:
	_build()
	_give(Player.ItemType.REMOTE_BOMB)
	player.use_interact()
	var bomb: Bomb = arena.bombs[Vector2i(1, 1)]
	player.kill()
	assert_false(bomb.remote)
	assert_almost_eq(bomb.fuse_left(), GameSettings.bomb_fuse_time, 0.1)


func test_a_mine_goes_off_under_someone_else() -> void:
	GameSettings.item_mine_range = 0
	_build()
	var other := _add_player(Vector2i(4, 1), 2)
	_give(Player.ItemType.MINE)
	player.use_interact()
	assert_not_null(arena.gadgets.mine_at(Vector2i(1, 1)))
	arena.gadgets._check_mines()
	assert_not_null(arena.gadgets.mine_at(Vector2i(1, 1)), "not under its owner")
	other.spawn_at(Vector2i(1, 1))
	arena.gadgets._check_mines()
	assert_null(arena.gadgets.mine_at(Vector2i(1, 1)), "boom")
	assert_true(arena.is_burning(Vector2i(1, 1)))


func test_a_mine_gets_its_owner_once_theyve_stepped_off_if_set() -> void:
	GameSettings.item_mine_range = 0
	_build()
	GameSettings.item_mine_hurts_owner = true
	_give(Player.ItemType.MINE)
	player.use_interact()
	player.spawn_at(Vector2i(2, 1))
	arena.gadgets._check_mines()
	player.spawn_at(Vector2i(1, 1))
	arena.gadgets._check_mines()
	assert_null(arena.gadgets.mine_at(Vector2i(1, 1)), "stepped back on")
	GameSettings.item_mine_hurts_owner = false
	_give(Player.ItemType.MINE)
	player.spawn_at(Vector2i(3, 1))
	player.use_interact()
	player.spawn_at(Vector2i(4, 1))
	arena.gadgets._check_mines()
	player.spawn_at(Vector2i(3, 1))
	arena.gadgets._check_mines()
	assert_not_null(arena.gadgets.mine_at(Vector2i(3, 1)), "off: never its owner")


func test_mines_hide_except_on_a_shared_screen() -> void:
	_build()
	var other := _add_player(Vector2i(4, 1), 2)
	_give(Player.ItemType.MINE)
	player.use_interact()
	var mine := arena.gadgets.mine_at(Vector2i(1, 1))
	GameSettings.item_mine_shared_look = GameSettings.MineLook.FAINT
	assert_almost_eq(mine.visibility(), 0.18, 0.001, "both play here: faint")
	GameSettings.item_mine_shared_look = GameSettings.MineLook.FULL
	assert_eq(mine.visibility(), 1.0)
	other.peer = 7  # (online: another machine's)
	assert_eq(mine.visibility(), 0.75, "just its owner here: they see it")
	player.peer = 8
	other.peer = Net.local_peer_id()
	assert_eq(mine.visibility(), 0.0, "just someone else here: hidden")


func test_the_swap_ray_trades_places_with_the_player_ahead() -> void:
	GameSettings.item_swap_time = 0.1
	_build()
	var behind := _add_player(Vector2i(1, 3), 2)
	var ahead := _add_player(Vector2i(6, 2), 3)
	player.spawn_at(Vector2i(2, 2))
	player.facing_direction = Vector2i.RIGHT
	behind.spawn_at(Vector2i(1, 2))
	assert_eq(player.items.swap_target(), ahead, "in front, not behind")
	_give(Player.ItemType.SWAP)
	player.use_interact()
	await wait_seconds(0.2)
	assert_eq(player.grid_pos, Vector2i(6, 2))
	assert_eq(ahead.grid_pos, Vector2i(2, 2))
	assert_true(player.is_invulnerable() and ahead.is_invulnerable())


func test_the_shockwave_kicks_bombs_away() -> void:
	_build()
	player.spawn_at(Vector2i(4, 2))
	var right := arena.place_bomb(Vector2i(5, 2), 1)
	var up := arena.place_bomb(Vector2i(4, 1), 1)
	_give(Player.ItemType.SHOCKWAVE)
	player.use_interact()
	assert_true(right.is_moving, "the one on the right, off right")
	assert_false(up.is_moving, "the one above: against the wall, nowhere to go")


func test_a_curse_grenade_curses_the_nearest_player() -> void:
	_build()
	var near := _add_player(Vector2i(3, 1), 2)
	var far := _add_player(Vector2i(7, 3), 3)
	_give(Player.ItemType.CURSE_GRENADE)
	player.use_interact()
	await wait_seconds(0.8)
	assert_true(near.has_active_curse())
	assert_false(far.has_active_curse())


func test_a_decoy_appears_on_you_and_wanders_until_it_pops() -> void:
	GameSettings.item_decoy_time = 0.5
	_build()
	_give(Player.ItemType.DECOY)
	player.use_interact()
	var decoys := arena.gadgets.decoys()
	assert_eq(decoys.size(), 1)
	assert_eq(decoys[0].position, player.position, "right on them")
	await wait_seconds(0.3)
	assert_ne(decoys[0].position, player.position, "wandered off")
	await wait_seconds(0.4)
	assert_true(arena.gadgets.decoys().is_empty(), "popped")


func test_fire_pops_a_decoy() -> void:
	_build()
	_give(Player.ItemType.DECOY)
	player.use_interact()
	var decoy: Decoy = arena.gadgets.decoys()[0]
	arena.explode_at(decoy.cell, 0)
	arena.gadgets._process(0.0)
	assert_true(arena.gadgets.decoys().is_empty())


func test_portals_make_a_pair() -> void:
	_build(["#########", "#.......#", "#########"])
	_give(Player.ItemType.PORTAL)
	player.use_interact()
	assert_true(player.items.is_busy(), "one down")
	player.spawn_at(Vector2i(6, 1))
	player.use_interact()
	assert_eq(player.items.held, Player.ItemType.NONE)
	assert_eq(arena.get_teleporter_id(Vector2i(1, 1)), arena.get_teleporter_id(Vector2i(6, 1)))
	assert_eq(arena.passage_exit(Vector2i(1, 1), Vector2i(2, 1), Vector2i.LEFT, false), Vector2i(6, 1), "in one, out the other")


func test_portals_only_go_on_plain_floor() -> void:
	_build(["#######", "#.i...#", "#######"])
	_give(Player.ItemType.PORTAL)
	player.spawn_at(Vector2i(2, 1))
	player.use_interact()
	assert_false(player.items.is_busy(), "not on ice")


func test_a_smoke_bomb_leaves_a_cloud() -> void:
	_build()
	_give(Player.ItemType.SMOKE)
	player.use_interact()
	assert_true(arena.gadgets.get_children().any(func(child: Node) -> bool: return child is SmokeCloud))


func test_items_that_need_someone_wait_for_someone() -> void:
	_build()
	_give(Player.ItemType.SWAP)
	player.use_interact()
	assert_eq(player.items.held, Player.ItemType.SWAP, "nobody to swap with: kept")
	_give(Player.ItemType.CURSE_GRENADE)
	player.use_interact()
	assert_eq(player.items.held, Player.ItemType.CURSE_GRENADE, "nobody to curse: kept")


func test_a_void_bomb_drags_the_tiles_round_it_into_the_void() -> void:
	GameSettings.void_escape_time = 0.0
	_build(["#######", "#.....#", "#.....#", "#.....#", "#######"])
	var nearby := _add_player(Vector2i(4, 3), 2)
	var away := _add_player(Vector2i(5, 3), 3)
	player.spawn_at(Vector2i(3, 2))
	_give(Player.ItemType.VOID_BOMB)
	player.use_interact()
	var bomb: Bomb = arena.bombs[Vector2i(3, 2)]
	assert_true(bomb.void_bomb)
	player.spawn_at(Vector2i(1, 1))
	bomb.trigger_explosion()
	await _frames(1)
	for x in range(2, 5):
		for y in range(1, 4):
			assert_true(arena.is_hole(Vector2i(x, y)), "%d, %d" % [x, y])
	assert_false(arena.is_hole(Vector2i(1, 1)), "not further")
	assert_false(arena.is_burning(Vector2i(3, 2)), "no fire")
	assert_false(nearby.is_alive, "fell in")
	assert_true(away.is_alive)


func test_a_void_bomb_spares_the_outer_wall() -> void:
	_build(["#####", "#...#", "#####"])
	arena.void_blast(Vector2i(1, 1))
	assert_eq(arena.get_cell_type(Vector2i(0, 1)), Arena.CellType.HARD_BLOCK)
	assert_true(arena.is_hole(Vector2i(1, 1)))


func test_hiding_in_smoke_hides_the_hud_above_you() -> void:
	_build()
	var hud: PlayerHud = player.get_node("Hud")
	assert_true(hud._should_show())
	_give(Player.ItemType.SMOKE)
	player.use_interact()
	await _frames(30)
	assert_false(hud._should_show(), "in the smoke")


func test_big_bombs_boom_bigger() -> void:
	_build()
	var heard: Array[StringName] = []
	var listen := func(sound: StringName, _db: float) -> void: heard.append(sound)
	Audio.played.connect(listen)
	_give(Player.ItemType.MEGA_BOMB)
	player.use_interact()
	(arena.bombs[player.grid_pos] as Bomb).trigger_explosion()
	await _frames(1)
	Audio.played.disconnect(listen)
	assert_has(heard, &"mega_explosion")
