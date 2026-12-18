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
	assert_eq(weights.size(), 16)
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
	# The crosshair moves at the item's own speed, smoothly.
	player.items.steer(Vector2.RIGHT, 7.0 / GameSettings.item_orbital_aim_speed)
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



func test_the_shockwave_can_throw_bombs() -> void:
	GameSettings.item_shockwave_push = GameSettings.ShockwavePush.THROW
	_build()
	player.spawn_at(Vector2i(4, 2))
	var right := arena.place_bomb(Vector2i(5, 2), 1)
	_give(Player.ItemType.SHOCKWAVE)
	player.use_interact()
	assert_true(right.is_flying and not right.is_lobbed, "thrown")
	assert_false(arena.has_bomb_at(Vector2i(5, 2)), "off the ground")


func test_the_shockwave_can_lob_bombs_over_walls() -> void:
	GameSettings.item_shockwave_push = GameSettings.ShockwavePush.LOB
	GameSettings.bomb_throw_distance = 3
	_build(["#########", "#...#...#", "#.......#", "#########"])
	player.spawn_at(Vector2i(2, 1))
	var right := arena.place_bomb(Vector2i(3, 1), 1)
	var below := arena.place_bomb(Vector2i(2, 2), 1)
	_give(Player.ItemType.SHOCKWAVE)
	player.use_interact()
	assert_true(right.is_lobbed, "lobbed")
	assert_eq(arena._lob_landings.find_key(right), Vector2i(6, 1), "the farthest it can go, over the wall")
	assert_false(below.is_lobbed, "below it: only wall - nowhere to come down, so it stays")
	assert_true(arena.has_bomb_at(Vector2i(2, 2)))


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


func test_a_decoy_carries_its_owners_hud() -> void:
	GameSettings.show_player_hud = true
	GameSettings.player_hud_position = GameSettings.HudPosition.ABOVE_PLAYER
	_build()
	_give(Player.ItemType.DECOY)
	player.use_interact()
	var decoy: Decoy = arena.gadgets.decoys()[0]
	var hud: PlayerHud = decoy.get_node("Hud")
	assert_eq(hud.player, player, "their numbers")
	await get_tree().process_frame
	assert_true(hud.visible)
	GameSettings.player_hud_position = GameSettings.HudPosition.SCREEN_CORNERS
	await get_tree().process_frame
	assert_false(hud.visible, "only with the HUD above players")


func test_a_decoy_is_see_through_to_its_owner_alone() -> void:
	_build()
	var other := _add_player(Vector2i(5, 3), 2)
	other.peer = 2  # (on a machine of its own)
	_give(Player.ItemType.DECOY)
	player.use_interact()
	var decoy: Decoy = arena.gadgets.decoys()[0]
	assert_true(decoy.is_seen_through(), "their own screen: see-through")
	assert_almost_eq(decoy._look.modulate.a, Decoy.OWN_ALPHA)
	other.peer = player.peer  # (now the screen's shared)
	assert_false(decoy.is_seen_through(), "the other player would see it too")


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


func test_a_mega_bomb_fuse_of_0_is_the_players_bombs() -> void:
	GameSettings.bomb_fuse_time = 1.7
	GameSettings.item_mega_bomb_fuse = 0.0
	_build()
	_give(Player.ItemType.MEGA_BOMB)
	player.use_interact()
	assert_almost_eq(arena.bombs[player.grid_pos].fuse_time, 1.7)
	GameSettings.item_mega_bomb_fuse = 4.0
	_give(Player.ItemType.MEGA_BOMB)
	player.spawn_at(Vector2i(3, 2))
	player.use_interact()
	assert_almost_eq(arena.bombs[Vector2i(3, 2)].fuse_time, 4.0, 0.0001, "its own")


func test_a_mine_range_of_0_is_its_owners_fire_range() -> void:
	GameSettings.item_mine_range = 0
	_build()
	player.bomb_range = 3
	_give(Player.ItemType.MINE)
	player.use_interact()
	assert_eq(arena.gadgets.mine_at(Vector2i(1, 1)).fire_range, 3, "the owner's, when placed")
	player.bomb_range = 1
	arena.gadgets._detonate_mine(Vector2i(1, 1))
	assert_true(arena.is_burning(Vector2i(4, 1)), "three tiles")
	assert_false(arena.is_burning(Vector2i(5, 1)))
	GameSettings.item_mine_range = 2
	player.spawn_at(Vector2i(1, 3))
	_give(Player.ItemType.MINE)
	player.use_interact()
	assert_eq(arena.gadgets.mine_at(Vector2i(1, 3)).fire_range, 2, "the setting's")


func test_a_decoy_speed_of_0_is_its_players() -> void:
	GameSettings.item_decoy_speed = 0.0
	_build()
	player.speed_bonus = 2.0
	_give(Player.ItemType.DECOY)
	player.use_interact()
	var decoy: Decoy = arena.gadgets.decoys()[0]
	assert_almost_eq(decoy.speed(), player.get_speed())
	GameSettings.item_decoy_speed = 1.5
	assert_almost_eq(decoy.speed(), 1.5)


## Free movement: it never pushes into a wall, and it isn't always in the
## middle of its tile (as it would be going tile to tile).
func test_in_free_movement_a_decoy_moves_freely() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	GameSettings.item_decoy_time = 60.0
	_build(["#########", "#.......#", "#.#.#.#.#", "#.......#", "#.#.#.#.#", "#.......#", "#########"])
	_give(Player.ItemType.DECOY)
	player.use_interact()
	var decoy: Decoy = arena.gadgets.decoys()[0]
	var r := GameSettings.player_hitbox_size * 0.5
	var start := decoy.position
	var off_middle := 0
	var cells := {}
	for i in 1200:
		decoy._process(1.0 / 60.0)
		cells[decoy.cell] = true
		for x in arena.width:
			for y in arena.height:
				if not arena.is_tile_walkable(Vector2i(x, y)):
					var rect := Rect2(Vector2(x, y) * Grid.TILE_SIZE, Vector2.ONE * Grid.TILE_SIZE)
					var nearest := decoy.position.clamp(rect.position, rect.end)
					assert_true(decoy.position.distance_to(nearest) > r - 0.5, "out of the wall at %s" % Vector2i(x, y))
		var middle := Grid.grid_to_world(decoy.cell)
		if minf(absf(decoy.position.x - middle.x), absf(decoy.position.y - middle.y)) > 3.0:
			off_middle += 1
	assert_true(decoy.position.distance_to(start) > 0.0 or cells.size() > 1, "it moved")
	assert_true(cells.size() >= 6, "got about: %d tiles" % cells.size())
	assert_true(off_middle > 30, "off the middle line now and then: %d frames" % off_middle)


func test_a_supply_drop_calls_pickups_in_next_to_them() -> void:
	GameSettings.item_supply_drop_count = 3
	_build()
	player.spawn_at(Vector2i(4, 2))
	_give(Player.ItemType.SUPPLY_DROP)
	player.use_interact()
	var cells: Array = arena.airdrops.incoming().map(func(drop: ParachuteDrop) -> Vector2i: return drop.cell)
	assert_eq(cells.size(), 3)
	for cell: Vector2i in cells:
		assert_true(Vector2(cell - Vector2i(4, 2)).length() <= 1.5, "next to them: %s" % cell)
		assert_false(Powerup.is_curse((arena.airdrops._incoming[cell] as ParachuteDrop).type))
	assert_eq(player.items.held, Player.ItemType.NONE, "used up")
	await wait_seconds(ParachuteDrop.FALL_TIME + 0.2)
	assert_eq(arena.powerups.size(), 3, "down")


func test_a_gas_vent_puffs_gas_round_them_for_a_while() -> void:
	GameSettings.item_gas_vent_time = 0.6
	GameSettings.item_gas_vent_interval = 0.1
	GameSettings.item_gas_vent_amount = 2
	GameSettings.item_gas_vent_radius = 1.0
	_build()
	player.spawn_at(Vector2i(4, 2))
	arena.start_vents()
	_give(Player.ItemType.GAS_VENT)
	player.use_interact()
	assert_true(arena.is_gas_vent(Vector2i(4, 2)), "put down where they stand")
	assert_eq(player.items.held, Player.ItemType.NONE, "used up")
	await wait_seconds(0.4)
	assert_eq(arena.get_mist(Vector2i(4, 2)), LevelData.Tile.GAS_MIST)
	assert_eq(arena.get_mist(Vector2i(4, 1)), LevelData.Tile.GAS_MIST, "and round them")
	assert_eq(arena.get_mist(Vector2i(6, 2)), LevelData.Tile.EMPTY, "no further than its radius")
	await wait_seconds(0.4)
	assert_false(arena.is_gas_vent(Vector2i(4, 2)), "its time's up")
	assert_eq(arena.get_mist(Vector2i(4, 2)), LevelData.Tile.GAS_MIST, "the gas stays")


func test_a_gas_vent_only_goes_on_plain_floor() -> void:
	_build(["#########", "#.i.....#", "#.......#", "#########"], Vector2i(2, 1))
	_give(Player.ItemType.GAS_VENT)
	player.use_interact()
	assert_false(arena.is_gas_vent(Vector2i(2, 1)))
	assert_eq(player.items.held, Player.ItemType.GAS_VENT, "not used up")


func test_a_supply_drop_with_nowhere_to_land_isnt_used() -> void:
	_build(["###", "#.#", "###"])
	player.spawn_at(Vector2i(1, 1))
	_give(Player.ItemType.SUPPLY_DROP)
	player.use_interact()
	assert_eq(player.items.held, Player.ItemType.SUPPLY_DROP)
