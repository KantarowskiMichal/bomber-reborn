extends TestCase
## Blessings: good for a while (GameSettings.blessing_<name>_duration).
## Dropped by crates (blessing_drop_chance, each by its weight), with their own
## rules for a blessed player touching another and for fire hitting one on
## the floor - and what each one does (see Player.BlessingType).

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

const STEP := 1.0 / 60.0

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.explosion_duration = 0.2
	for type: Player.BlessingType in Player.BlessingType.values().slice(1):
		_duration(type, 30.0)
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.starting_max_bombs = 1
	GameSettings.starting_bomb_range = 1


func _build(rows: Array[String] = ["#########", "#.......#", "#.......#", "#.......#", "#########"],
		at := Vector2i(1, 1)) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	player = _add_player(at, 1)


func _add_player(at: Vector2i, id: int) -> Player:
	var added: Player = PlayerScene.instantiate()
	added.player_id = id
	added.arena = arena
	add_temp(added)
	added.spawn_at(at)
	arena.register_player(added)
	added.apply_starting_stats()
	added.bomb_placed.connect(func(cell: Vector2i) -> void:
		var bomb := arena.place_player_bomb(added, cell)
		if bomb and not added.has_blessing(Player.BlessingType.FRENZY):
			added.increment_bomb_count())
	return added


func _duration(type: Player.BlessingType, seconds: float) -> void:
	GameSettings.set("blessing_%s_duration" % (Player.BlessingType.keys()[type] as String).to_lower(), seconds)


func _bless(type: Player.BlessingType, who: Player = null) -> void:
	(who if who else player).apply_blessing(type)


## A blessing lying on `cell`, no longer immune.
func _on_floor(cell: Vector2i, type := Powerup.Type.BLESS_LUCKY) -> Powerup:
	var powerup := arena.spawn_powerup(cell, type)
	powerup._is_immune = false
	return powerup


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


# --- Drops ---------------------------------------------------------------------

func test_a_share_of_drops_are_blessings() -> void:
	var all := Powerup.blessing_weights()
	assert_eq(all.size(), 13, "all of them, equally likely by default")
	var blessed := 0
	for i in 1000:
		if Powerup.is_blessing(Powerup.roll_type((i + 0.5) / 1000.0, 0.25, 0.10, all)):
			blessed += 1
	assert_eq(blessed, 100, "10%")
	assert_false(Powerup.is_blessing(Powerup.roll_type(0.99, 0.25, 0.10, [])), "none switched on: none drop")
	assert_eq(Powerup.roll_type(0.5), Powerup.roll_type(0.5, 0.25, 0.0), "no blessings: the table as it was")


func test_each_blessing_drops_by_its_weight() -> void:
	for entry: Dictionary in Powerup.blessing_weights():
		GameSettings.set(Powerup.blessing_setting(entry["type"], "weight"), 0)
	GameSettings.blessing_ghost_weight = 30
	GameSettings.blessing_magnet_weight = 10
	GameSettings.powerup_share = 0
	GameSettings.curse_drop_chance = 0
	GameSettings.blessing_drop_chance = 100
	GameSettings.item_drop_chance = 0
	var ghosts := 0
	for i in 1000:
		var type := Powerup.roll_drop((i + 0.5) / 1000.0)
		assert_true(type in [Powerup.Type.BLESS_GHOST, Powerup.Type.BLESS_MAGNET])
		if type == Powerup.Type.BLESS_GHOST:
			ghosts += 1
	assert_eq(ghosts, 750, "3 to 1")
	GameSettings.blessing_ghost_weight = 0
	GameSettings.blessing_magnet_weight = 0
	assert_false(Powerup.is_blessing(Powerup.roll_drop(0.5)), "all at 0: none drop")


func test_each_curse_and_blessing_lasts_its_own_time() -> void:
	_build()
	GameSettings.curse_invert_duration = 4.0
	GameSettings.curse_speed_duration = 7.0
	_duration(Player.BlessingType.FRENZY, 12.0)
	player.apply_curse(Player.CurseType.INVERT)
	assert_almost_eq(player.get_curse_time_left(), 4.0)
	player.apply_curse(Player.CurseType.SPEED)
	assert_almost_eq(player.get_curse_time_left(), 7.0)
	_bless(Player.BlessingType.FRENZY)
	assert_almost_eq(player.get_blessing_time_left(), 12.0)


func test_blessed_players_can_be_made_curse_proof() -> void:
	GameSettings.blessed_ignore_curses = true
	_build()
	_bless(Player.BlessingType.FRENZY)
	var curse := _on_floor(Vector2i(2, 1), Powerup.Type.CURSE_SPEED)
	arena._offer_powerup(player, curse)
	assert_false(player.has_active_curse(), "it doesn't stick")
	assert_true(is_instance_valid(curse) and not curse.is_queued_for_deletion(), "left there by default")
	var carrier := _add_player(Vector2i(1, 1), 2)
	carrier.apply_curse(Player.CurseType.INVERT)
	arena._spread_curses()
	assert_false(player.has_active_curse(), "nor can they catch one")
	GameSettings.impervious_touch = GameSettings.ImperviousTouch.DESTROY
	arena._offer_powerup(player, curse)
	assert_true(curse.is_queued_for_deletion(), "or it burns up")


func test_cursed_players_can_be_made_blessing_proof() -> void:
	GameSettings.cursed_ignore_blessings = true
	GameSettings.impervious_touch = GameSettings.ImperviousTouch.KNOCK_AWAY
	_build()
	player.apply_curse(Player.CurseType.INVERT)
	arena._offer_powerup(player, _on_floor(Vector2i(2, 1)))
	assert_false(player.has_active_blessing())
	assert_eq(arena._flying_powerups.size(), 1, "knocked away")


# --- Picking them up -------------------------------------------------------------

func test_picking_one_up_blesses_for_a_while() -> void:
	_build()
	_duration(Player.BlessingType.MAX_FIRE, 0.3)
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.BLESS_MAX_FIRE)
	player.try_move(Vector2i.RIGHT)
	await _frames(2)
	assert_true(player.has_blessing(Player.BlessingType.MAX_FIRE))
	await wait_seconds(0.4)
	assert_false(player.has_active_blessing(), "worn off")


func test_already_blessed_leaves_it_by_default() -> void:
	_build()
	_bless(Player.BlessingType.FRENZY)
	var powerup := _on_floor(Vector2i(2, 1))
	arena._offer_powerup(player, powerup)
	assert_eq(player.blessings.keys(), [Player.BlessingType.FRENZY])
	assert_true(is_instance_valid(powerup) and not powerup.is_queued_for_deletion(), "still lying there")


func test_already_blessed_can_stack_or_replace() -> void:
	_build()
	GameSettings.blessing_when_blessed = GameSettings.CurseWhenCursed.STACK
	_bless(Player.BlessingType.FRENZY)
	arena._offer_powerup(player, _on_floor(Vector2i(2, 1)))
	assert_eq(player.blessings.keys(), [Player.BlessingType.FRENZY, Player.BlessingType.LUCKY])
	GameSettings.blessing_when_blessed = GameSettings.CurseWhenCursed.REPLACE
	arena._offer_powerup(player, _on_floor(Vector2i(3, 1), Powerup.Type.BLESS_PIERCE))
	assert_eq(player.blessings.keys(), [Player.BlessingType.PIERCE], "the old ones are gone")


func test_replacing_can_knock_the_old_one_away() -> void:
	_build()
	GameSettings.blessing_when_blessed = GameSettings.CurseWhenCursed.REPLACE_KNOCK_OLD
	_bless(Player.BlessingType.FRENZY)
	arena._offer_powerup(player, _on_floor(Vector2i(2, 1)))
	assert_eq(player.blessings.keys(), [Player.BlessingType.LUCKY])
	var flying: Array = arena._flying_powerups.values()
	assert_eq(flying.size(), 1)
	assert_eq((flying[0] as Powerup).type, Powerup.Type.BLESS_FRENZY, "the old one flies off")


func test_curse_rules_dont_apply_to_blessings() -> void:
	_build()
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.STACK
	_bless(Player.BlessingType.FRENZY)
	arena._offer_powerup(player, _on_floor(Vector2i(2, 1)))
	assert_eq(player.blessings.size(), 1, "the blessing rule (leave it) decides")
	player.apply_curse(Player.CurseType.INVERT)
	assert_true(player.has_active_blessing() and player.has_active_curse(), "a curse and a blessing at once")


func test_fire_on_a_blessing_follows_its_own_rule() -> void:
	_build()
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.UNAFFECTED
	var blessing := _on_floor(Vector2i(4, 1))
	blessing.force_destroy()
	assert_true(blessing.is_queued_for_deletion(), "destroyed by default")
	GameSettings.blessing_when_blasted = GameSettings.CurseWhenBlasted.UNAFFECTED
	var other := _on_floor(Vector2i(5, 1))
	other.force_destroy()
	assert_false(other.is_queued_for_deletion(), "not affected")


# --- Chomper ---------------------------------------------------------------------

func test_a_chomper_eats_players_it_touches() -> void:
	_build()
	var other := _add_player(Vector2i(3, 1), 2)
	_bless(Player.BlessingType.CHOMP)
	assert_true(arena.is_chomper_hunting(other), "they're shown as hunted")
	assert_false(arena.is_chomper_hunting(player))
	arena._chomp()
	assert_true(other.is_alive, "not touching yet")
	player.try_move(Vector2i.RIGHT)
	other.position = player.position + Vector2(30, 0)
	arena._chomp()
	assert_false(other.is_alive, "eaten")
	assert_true(player.is_alive)


func test_chompers_dont_eat_each_other_or_ghosts() -> void:
	_build()
	var chomper := _add_player(Vector2i(1, 1), 2)
	var ghost := _add_player(Vector2i(1, 1), 3)
	_bless(Player.BlessingType.CHOMP)
	_bless(Player.BlessingType.CHOMP, chomper)
	_bless(Player.BlessingType.GHOST, ghost)
	arena._chomp()
	assert_true(chomper.is_alive and ghost.is_alive and player.is_alive)


# --- Ghost -----------------------------------------------------------------------

func test_a_ghost_floats_through_walls_and_crates() -> void:
	_build(["#######", "#.s#..#", "#######"])
	_bless(Player.BlessingType.GHOST)
	assert_true(player.try_move(Vector2i.RIGHT), "into the crate")
	player._move_timer = 0.0
	assert_true(player.try_move(Vector2i.RIGHT), "into the wall")
	assert_eq(player.grid_pos, Vector2i(3, 1))
	assert_true(player.try_move(Vector2i.UP), "the outer wall too")
	assert_false(player.try_move(Vector2i.UP), "but not out of the arena")


func test_a_ghost_floats_through_walls_moving_freely() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build(["#######", "#..#..#", "#######"])
	player.spawn_at(Vector2i(2, 1))
	_bless(Player.BlessingType.GHOST)
	for i in 60:
		player.free_move(Vector2.RIGHT, STEP)
	assert_true(player.grid_pos.x >= 4, "through the wall: %s" % player.grid_pos)


func test_nothing_hurts_a_ghost() -> void:
	_build(["#######", "#..o..#", "#######"])
	_bless(Player.BlessingType.GHOST)
	arena.explode_at(Vector2i(1, 1), 1)
	await _frames(3)
	assert_true(player.is_alive, "fire")
	player.try_move(Vector2i.RIGHT)
	player._move_timer = 0.0
	player.try_move(Vector2i.RIGHT)
	assert_eq(player.grid_pos, Vector2i(3, 1))
	assert_true(player.is_alive, "over a hole")


func test_a_ghost_cant_drop_bombs_or_pick_things_up() -> void:
	_build()
	_bless(Player.BlessingType.GHOST)
	player.use_bomb_action()
	assert_false(arena.has_bomb_at(player.grid_pos), "no bombs")
	var powerup := arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.EXTRA_BOMB)
	player.try_move(Vector2i.RIGHT)
	await _frames(2)
	assert_true(is_instance_valid(powerup) and not powerup.is_queued_for_deletion(), "floats over it")
	assert_eq(player.max_bombs, 1)


func test_bombs_slide_through_a_ghost() -> void:
	_build()
	_bless(Player.BlessingType.GHOST)
	assert_true(arena.can_bomb_move_to(player.grid_pos))


func test_the_ghost_ends_solid_on_a_floor_tile() -> void:
	_build(["#######", "#..#..#", "#######"])
	_duration(Player.BlessingType.GHOST, 0.2)
	_bless(Player.BlessingType.GHOST)
	player.try_move(Vector2i.RIGHT)
	await wait_seconds(0.3)
	assert_false(player.is_ghost())
	assert_true(player.is_alive, "on floor: fine")


func test_the_ghost_ending_inside_a_wall_kills() -> void:
	_build(["#######", "#..#..#", "#######"])
	_duration(Player.BlessingType.GHOST, 0.2)
	_bless(Player.BlessingType.GHOST)
	player.try_move(Vector2i.RIGHT)
	player._move_timer = 0.0
	player.try_move(Vector2i.RIGHT)
	assert_false(player.can_become_solid())
	await wait_seconds(0.3)
	assert_false(player.is_alive, "stuck in the wall")


func test_the_ghost_ending_over_a_hole_falls() -> void:
	_build(["#######", "#.o...#", "#######"])
	_duration(Player.BlessingType.GHOST, 0.2)
	_bless(Player.BlessingType.GHOST)
	player.try_move(Vector2i.RIGHT)
	await wait_seconds(0.3)
	assert_false(player.is_alive)


func test_interact_ends_the_ghost_early_where_its_safe() -> void:
	_build(["#######", "#..#..#", "#######"])
	_bless(Player.BlessingType.GHOST)
	player.try_move(Vector2i.RIGHT)
	player._move_timer = 0.0
	player.try_move(Vector2i.RIGHT)
	player.use_interact()
	assert_true(player.is_ghost(), "in a wall: not now")
	player._move_timer = 0.0
	player.try_move(Vector2i.RIGHT)
	player.use_interact()
	assert_false(player.is_ghost(), "on the floor: solid again")
	assert_true(player.is_alive)


# --- Fire ------------------------------------------------------------------------

func test_max_fire_reaches_across_the_arena() -> void:
	_build()
	_bless(Player.BlessingType.MAX_FIRE)
	player.use_bomb_action()
	assert_eq((arena.bombs[player.grid_pos] as Bomb).explosion_range, 9)


func test_piercing_fire_goes_through_crates() -> void:
	_build(["#########", "#..s.s..#", "#########"])
	player.bomb_range = 5
	_bless(Player.BlessingType.PIERCE)
	player.use_bomb_action()
	(arena.bombs[player.grid_pos] as Bomb).trigger_explosion()
	await _frames(1)
	for x in range(2, 7):
		assert_true(arena.is_burning(Vector2i(x, 1)), "burning at %d" % x)


func test_lucky_fire_always_gets_a_power_up_from_crates() -> void:
	GameSettings.powerup_drop_chance = 0.0
	GameSettings.blocks_break_when_fire_ends = false
	GameSettings.blessing_lucky_blessings = false  # (power-ups only, so the kind is known)
	GameSettings.blessing_lucky_items = false
	_build(["#######", "#.s...#", "#######"])
	_bless(Player.BlessingType.LUCKY)
	player.use_bomb_action()
	(arena.bombs[player.grid_pos] as Bomb).trigger_explosion()
	await wait_seconds(0.15)  # (the fire finds the crate in a physics step)
	assert_eq(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.POWERUP, "the crate dropped one")
	var dropped: Powerup = arena.powerups[Vector2i(2, 1)]
	assert_false(Powerup.is_curse(dropped.type) or Powerup.is_blessing(dropped.type), "a power-up")


# --- Bombs ---------------------------------------------------------------------

func test_frenzy_has_no_bomb_limit() -> void:
	_build()
	_bless(Player.BlessingType.FRENZY)
	for x in range(1, 5):
		player.spawn_at(Vector2i(x, 1))
		player.use_bomb_action()
	assert_eq(arena.bombs.size(), 4)
	assert_eq(player.current_bombs, 0, "no slots used")


func test_time_stop_holds_everyone_elses_fuses_and_slows_them() -> void:
	_build()
	var other := _add_player(Vector2i(5, 3), 2)
	var speed := other.get_speed()
	var mine := arena.place_bomb(Vector2i(1, 2), 1, Color.WHITE, -1.0, &"bomb_place", 1)
	var theirs := arena.place_bomb(Vector2i(5, 2), 1, Color.WHITE, -1.0, &"bomb_place", 2)
	var sky := arena.place_bomb(Vector2i(3, 3), 1)
	_bless(Player.BlessingType.TIME_STOP)
	await _frames(2)
	assert_false(mine.is_fuse_paused(), "ours ticks on")
	assert_true(theirs.is_fuse_paused() and sky.is_fuse_paused(), "the rest are held")
	var held := theirs.fuse_left()
	await wait_seconds(0.2)
	assert_almost_eq(theirs.fuse_left(), held, 0.001)
	assert_almost_eq(other.get_speed(), speed * 0.5, 0.001, "they're slower")
	assert_almost_eq(player.get_speed(), GameSettings.player_speed, 0.001, "we aren't")
	player.end_blessing(Player.BlessingType.TIME_STOP)
	await _frames(2)
	assert_false(theirs.is_fuse_paused(), "ticking again")
	assert_almost_eq(theirs.fuse_left(), held, 0.1, "from where it was")


func test_juggernaut_smashes_crates_it_walks_into() -> void:
	_build(["#######", "#.s...#", "#######"])
	_bless(Player.BlessingType.JUGGERNAUT)
	assert_true(player.try_move(Vector2i.RIGHT))
	assert_eq(player.grid_pos, Vector2i(1, 1), "the step was the smash")
	assert_ne(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.SOFT_BLOCK, "smashed")


func test_juggernaut_smashes_crates_moving_freely() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build(["#######", "#.s...#", "#######"])
	_bless(Player.BlessingType.JUGGERNAUT)
	for i in 30:
		player.free_move(Vector2.RIGHT, STEP)
	assert_ne(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.SOFT_BLOCK)


func test_juggernaut_kicks_without_kick() -> void:
	_build()
	_bless(Player.BlessingType.JUGGERNAUT)
	var bomb := arena.place_bomb(Vector2i(2, 1), 1)
	player.try_move(Vector2i.RIGHT)
	assert_true(bomb.is_moving, "kicked")


func test_a_sapper_defuses_other_players_bombs_and_walks_on() -> void:
	_build()
	_bless(Player.BlessingType.SAPPER)
	var theirs := arena.place_bomb(Vector2i(2, 1), 1, Color.WHITE, -1.0, &"bomb_place", 2)
	assert_true(player.try_move(Vector2i.RIGHT))
	assert_eq(player.grid_pos, Vector2i(2, 1), "walked onto its tile")
	assert_true(theirs.is_defused())
	assert_false(arena.has_bomb_at(Vector2i(2, 1)))
	var exploded := [false]
	theirs.exploded.connect(func(_cell: Vector2i, _range: int) -> void: exploded[0] = true)
	theirs.trigger_explosion()
	assert_false(exploded[0], "it never goes off")


func test_a_sappers_own_bombs_stay_solid() -> void:
	_build()
	_bless(Player.BlessingType.SAPPER)
	arena.place_bomb(Vector2i(2, 1), 1, Color.WHITE, -1.0, &"bomb_place", 1)
	assert_false(player.try_move(Vector2i.RIGHT))
	assert_false((arena.bombs[Vector2i(2, 1)] as Bomb).is_defused())


func test_a_sapper_defuses_bombs_it_touches_moving_freely() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build()
	_bless(Player.BlessingType.SAPPER)
	var theirs := arena.place_bomb(Vector2i(3, 1), 1, Color.WHITE, -1.0, &"bomb_place", 2)
	for i in 30:
		player.free_move(Vector2.RIGHT, STEP)
		arena._defuse_for_sappers()
	assert_true(theirs.is_defused())
	assert_true(player.position.x > Grid.grid_to_world(Vector2i(2, 1)).x, "walked on over it")


# --- Blink and magnet ------------------------------------------------------------

func test_blink_saves_from_fire_while_it_lasts() -> void:
	_build()
	_bless(Player.BlessingType.BLINK)
	player.use_bomb_action()
	assert_true(arena.has_bomb_at(Vector2i(1, 1)), "the bomb button drops bombs as usual")
	(arena.bombs[Vector2i(1, 1)] as Bomb).trigger_explosion()
	await _frames(2)
	assert_true(player.is_alive, "teleported out of the fire")
	assert_ne(player.grid_pos, Vector2i(1, 1))
	assert_false(arena.is_burning(player.grid_pos))
	assert_true(arena.has_escape_route(player.grid_pos), "with a way round a corner")
	arena.explode_at(player.grid_pos, 1)
	await _frames(2)
	assert_true(player.is_alive, "again - as long as it lasts")
	player.end_blessing(Player.BlessingType.BLINK)
	arena.explode_at(player.grid_pos, 1)
	await _frames(2)
	assert_false(player.is_alive, "then fire gets them")


func test_an_escape_route_turns_a_corner() -> void:
	_build(["#######", "#.....#", "#######"])
	assert_false(arena.has_escape_route(Vector2i(3, 1)), "a corridor: only a straight line")
	_build(["#######", "#.....#", "#.#####", "#######"])
	assert_true(arena.has_escape_route(Vector2i(2, 1)), "left, then down")
	assert_false(arena.has_escape_route(Vector2i(4, 1)))


func test_a_chomper_drops_no_bombs() -> void:
	_build()
	_bless(Player.BlessingType.CHOMP)
	player.use_bomb_action()
	assert_false(arena.has_bomb_at(player.grid_pos))


func test_a_ghost_cant_become_solid_in_a_warp_field() -> void:
	_build(["#######", "#.w...#", "#######"])
	_bless(Player.BlessingType.GHOST)
	player.try_move(Vector2i.RIGHT)
	assert_false(player.can_become_solid())
	player.use_interact()
	assert_true(player.is_ghost(), "not there")


func test_a_ghost_ending_on_a_teleporter_pad_goes_through() -> void:
	_build(["#######", "#.A.A.#", "#######"])
	_bless(Player.BlessingType.GHOST)
	player.try_move(Vector2i.RIGHT)
	player.use_interact()
	assert_false(player.is_ghost())
	assert_eq(player.grid_pos, Vector2i(4, 1), "sent on to the other pad")


func test_magnet_pulls_power_ups_but_not_curses() -> void:
	GameSettings.blessing_magnet_radius = 3.0
	_build()
	_bless(Player.BlessingType.MAGNET)
	arena.spawn_powerup(Vector2i(3, 1), Powerup.Type.FIRE_RANGE)
	var curse := arena.spawn_powerup(Vector2i(1, 3), Powerup.Type.CURSE_SPEED)
	var far := arena.spawn_powerup(Vector2i(7, 3), Powerup.Type.EXTRA_BOMB)
	arena._pull_to_magnets()
	assert_false(arena.powerups.has(Vector2i(3, 1)), "off the floor, flying")
	await wait_seconds(0.8)
	assert_eq(player.bomb_range, 2, "picked up")
	assert_true(arena.powerups.has(Vector2i(1, 3)) and arena.powerups[Vector2i(1, 3)] == curse, "curses stay")
	assert_true(arena.powerups.has(Vector2i(7, 3)) and arena.powerups[Vector2i(7, 3)] == far, "too far")


# --- Looks and feel ----------------------------------------------------------

func test_a_juggernaut_shakes_the_ground_as_they_walk() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build()
	_bless(Player.BlessingType.JUGGERNAUT)
	var shakes := [0]
	arena.shake_requested.connect(func(_strength: float) -> void: shakes[0] += 1)
	for i in 40:
		player.free_move(Vector2.RIGHT, STEP)
		player._show_state()
	assert_true(shakes[0] >= 2, "a shake every few steps: %d" % shakes[0])
	assert_true(arena.get_children().any(func(child: Node) -> bool: return child is TremorEffect))


func test_a_fire_walker_leaves_burning_footprints() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_build()
	_bless(Player.BlessingType.MAX_FIRE)
	for i in 40:
		player.free_move(Vector2.RIGHT, STEP)
		player._show_state()
	assert_true(arena.get_children().any(func(child: Node) -> bool: return child is FireFootprint))


func test_goo_ripples_stay_in_the_goo() -> void:
	_build(["#######", "#.ggg.#", "#######"])
	var ripple := GooRipple.new()
	ripple.setup(Grid.grid_to_world(Vector2i(2, 1)), 1.0, arena)
	add_temp(ripple)
	assert_true(ripple._in_goo(Vector2(20, 0)), "over the next goo tile")
	assert_false(ripple._in_goo(Vector2(-40, 0)), "not over the floor beside it")


# --- Superbomb ---------------------------------------------------------------

func _superbomb_at(cell: Vector2i, explosion_range: int) -> void:
	_bless(Player.BlessingType.SUPERBOMB)
	player.spawn_at(cell)
	player.bomb_range = explosion_range
	player.use_bomb_action()
	assert_true((arena.bombs[cell] as Bomb).super_bomb)
	(arena.bombs[cell] as Bomb).trigger_explosion()
	await _frames(1)


func test_superbomb_fire_destroys_floors_and_walls() -> void:
	# Ice, goo, a warp field, a belt and a wall in a row - and the void.
	_build(["#########", "#.igw>#.#", "#.A.o.A.#", "#########"])
	await _superbomb_at(Vector2i(1, 1), 5)
	assert_false(arena.is_ice(Vector2i(2, 1)), "ice gone")
	assert_false(arena.is_sticky(Vector2i(3, 1)), "goo gone")
	assert_false(arena.is_warp(Vector2i(4, 1)), "warp field gone")
	assert_eq(arena.get_conveyor_direction(Vector2i(5, 1)), Vector2i.ZERO, "belt gone")
	assert_ne(arena.get_cell_type(Vector2i(6, 1)), Arena.CellType.HARD_BLOCK, "even the wall")
	assert_false(arena.is_burning(Vector2i(7, 1)), "which stopped the fire")
	assert_true(arena.is_tile_walkable(Vector2i(6, 1)), "floor now")


func test_superbomb_fire_spares_the_void_and_takes_pads() -> void:
	_build(["#########", "#.A.o.A.#", "#########"])
	await _superbomb_at(Vector2i(3, 1), 3)
	assert_eq(arena.get_teleporter_id(Vector2i(2, 1)), -1, "the pad's gone")
	assert_true(arena.is_hole(Vector2i(4, 1)), "the void stays")
	assert_eq(arena.get_teleporter_id(Vector2i(6, 1)), -1, "the far pad too (through the void)")


func test_superbomb_fire_breaks_crates_as_usual() -> void:
	GameSettings.blocks_break_when_fire_ends = false
	_build(["#######", "#.s...#", "#######"])
	await _superbomb_at(Vector2i(1, 1), 3)
	await wait_seconds(0.15)
	assert_ne(arena.get_cell_type(Vector2i(2, 1)), Arena.CellType.SOFT_BLOCK, "broken")
	assert_false(arena.is_burning(Vector2i(3, 1)), "and it stopped the fire")


func test_ordinary_fire_leaves_tiles_alone() -> void:
	_build(["#######", "#.ii..#", "#######"])
	player.bomb_range = 3
	player.use_bomb_action()
	(arena.bombs[Vector2i(1, 1)] as Bomb).trigger_explosion()
	await _frames(1)
	assert_true(arena.is_ice(Vector2i(2, 1)))


# --- The power-up versions (for good, no look, no sounds) -------------------------

func test_the_fire_power_ups_work_like_the_blessings() -> void:
	_build()
	arena.spawn_powerup(Vector2i(2, 1), Powerup.Type.MAX_FIRE).try_collect(player)
	arena.spawn_powerup(Vector2i(3, 1), Powerup.Type.PIERCE).try_collect(player)
	arena.spawn_powerup(Vector2i(4, 1), Powerup.Type.SUPERBOMB).try_collect(player)
	assert_false(player.has_active_blessing(), "not blessings: no look")
	player.use_bomb_action()
	var bomb: Bomb = arena.bombs[player.grid_pos]
	assert_eq(bomb.explosion_range, 9, "across the arena")
	assert_true(bomb.pierce and bomb.super_bomb)
	assert_has(player.collected_powerups(), Powerup.Type.PIERCE, "dropped when they die")
	player.lose_powerup(Powerup.Type.PIERCE)
	assert_false(player.fire_pierces())


func test_the_fire_power_ups_dont_drop_by_default() -> void:
	for entry: Dictionary in Powerup.power_weights():
		if entry["type"] in [Powerup.Type.PIERCE, Powerup.Type.SUPERBOMB, Powerup.Type.MAX_FIRE]:
			assert_eq(entry["weight"], 0.0)
	GameSettings.powerup_pierce_weight = 10
	assert_true(Powerup.power_weights().any(func(entry: Dictionary) -> bool:
		return entry["type"] == Powerup.Type.PIERCE and entry["weight"] == 10.0))


func test_an_emp_switches_the_fire_power_ups_off() -> void:
	_build()
	player.has_max_fire = true
	player.has_pierce = true
	player.apply_curse(Player.CurseType.EMP)
	player.use_bomb_action()
	var bomb: Bomb = arena.bombs[player.grid_pos]
	assert_eq(bomb.explosion_range, 1)
	assert_false(bomb.pierce)


# --- Force field --------------------------------------------------------------------

func test_a_force_field_keeps_fire_off() -> void:
	_build()
	_bless(Player.BlessingType.FORCE_FIELD)
	var bomb := arena.place_bomb(Vector2i(3, 1), 2, Color.WHITE, -1.0, &"bomb_place", player.get_player_id())
	bomb.trigger_explosion()
	await _frames(2)
	assert_true(arena.is_burning(player.grid_pos))
	assert_true(player.is_alive, "unhurt")


func test_a_force_field_flings_the_others_bombs_away() -> void:
	_build(["###########", "#.........#", "#.........#", "#.........#", "###########"], Vector2i(2, 2))
	var other := _add_player(Vector2i(8, 3), 2)
	_bless(Player.BlessingType.FORCE_FIELD)
	var theirs := arena.place_bomb(Vector2i(3, 3), 1, Color.WHITE, -1.0, &"bomb_place", other.get_player_id())
	var far := arena.place_bomb(Vector2i(5, 2), 1, Color.WHITE, -1.0, &"bomb_place", other.get_player_id())
	var mine := arena.place_bomb(Vector2i(2, 1), 1, Color.WHITE, -1.0, &"bomb_place", player.get_player_id())
	await _frames(2)
	assert_true(theirs.is_lobbed, "next to them (diagonally): flung")
	var landing: Vector2i = arena._lob_landings.find_key(theirs)
	assert_true(absi(landing.x - 2) > 1 or absi(landing.y - 2) > 1, "out of the field's reach")
	assert_false(far.is_lobbed, "out of reach")
	assert_false(mine.is_lobbed, "their own stays")
	assert_true(arena.has_bomb_at(Vector2i(2, 1)))


func test_a_force_field_flings_a_bomb_kicked_into_it() -> void:
	GameSettings.bomb_move_delay = 0.02
	_build(["###########", "#.........#", "###########"], Vector2i(2, 1))
	_bless(Player.BlessingType.FORCE_FIELD)
	var bomb := arena.place_bomb(Vector2i(7, 1), 1)
	arena.kick_bomb(Vector2i(7, 1), Vector2i.LEFT)
	await wait_seconds(0.3)
	assert_true(bomb.is_lobbed)
