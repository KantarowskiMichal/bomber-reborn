extends TestCase
## The curses beyond speed, invert and bombs: blind and paranoia (only on
## the cursed player's own screen - see CurseVisions), EMP, sluggish,
## slippery, autorun, slow reload and leaky pockets - and how crates and
## curse grenades pick curses by the match rules' weights.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP


## Builds an arena from rows and puts Player 1 on the "1" tile.
func _setup(rows: Array[String]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	player = _add_player(1, arena.get_player_spawn_cell(0))


func _add_player(id: int, cell: Vector2i) -> Player:
	var new_player: Player = PlayerScene.instantiate()
	new_player.player_id = id
	new_player.arena = arena
	add_temp(new_player)
	new_player.spawn_at(cell)
	arena.register_player(new_player)
	return new_player


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


# --- Drops ---------------------------------------------------------------------

func test_every_curse_has_a_powerup_icon_and_settings() -> void:
	assert_eq(Powerup.curse_weights().size(), Player.CurseType.size() - 1, "every curse drops")
	for type: Powerup.Type in Powerup._CURSES:
		var curse := Powerup.curse_of(type)
		assert_eq(Powerup.type_for_curse(curse), type)
		assert_true(HudDrawing.CURSE_ICONS.has(curse), "%s has a HUD icon" % Powerup.Type.keys()[type])
		assert_true(PlayerSprite.CURSE_COLORS.has(curse), "and a color")
		assert_true(Player.curse_duration(curse) > 0.0, "and lasts a while")
		assert_true(Audio.has_sound(Powerup.pickup_sound(type)), "and a sound")


func test_crates_drop_curses_by_their_weights() -> void:
	for entry: Dictionary in Powerup.curse_weights():
		GameSettings.set(Powerup.curse_setting(entry["type"], "weight"), 0)
	GameSettings.curse_blind_weight = 30
	GameSettings.curse_emp_weight = 10
	GameSettings.powerup_share = 0
	GameSettings.curse_drop_chance = 100
	GameSettings.blessing_drop_chance = 0
	GameSettings.item_drop_chance = 0
	var blind := 0
	for i in 1000:
		var type := Powerup.roll_drop((i + 0.5) / 1000.0)
		assert_true(type in [Powerup.Type.CURSE_BLIND, Powerup.Type.CURSE_EMP])
		if type == Powerup.Type.CURSE_BLIND:
			blind += 1
	assert_eq(blind, 750, "3 to 1")
	GameSettings.curse_blind_weight = 0
	GameSettings.curse_emp_weight = 0
	assert_false(Powerup.is_curse(Powerup.roll_drop(0.5)), "all at 0: none drop")
	assert_true(Powerup.is_curse(Powerup.roll_curse(0.5)), "a curse grenade still curses")


# --- EMP -------------------------------------------------------------------------

func test_emp_switches_power_ups_off_while_it_lasts() -> void:
	_setup(["1...."])
	GameSettings.starting_max_bombs = 1
	GameSettings.starting_bomb_range = 2
	player.apply_starting_stats()
	player.max_bombs = 4
	player.bomb_range = 5
	player.speed_bonus = GameSettings.speed_powerup_bonus
	player.has_kick = true
	player.has_throw = true
	player.apply_curse(Player.CurseType.EMP)
	assert_eq(player.get_max_bombs(), 1)
	assert_eq(player.get_bomb_range(), 2)
	assert_almost_eq(player.get_speed(), GameSettings.player_speed)
	assert_false(player.can_kick())
	assert_false(player.can_throw())
	assert_eq(player.collected_powerups().size(), 3 + 3 + 1 + 2, "not lost - they'd still drop")
	player._tick_curse(Player.curse_duration(Player.CurseType.EMP) + 0.1)
	assert_eq(player.get_max_bombs(), 4, "back when it wears off")
	assert_eq(player.get_bomb_range(), 5)
	assert_true(player.can_kick())
	assert_true(player.can_throw())


func test_emp_keeps_what_everyone_starts_with() -> void:
	_setup(["1...."])
	GameSettings.starting_has_kick = true
	player.apply_starting_stats()
	player.apply_curse(Player.CurseType.EMP)
	assert_true(player.can_kick())


func test_emp_limits_bombs_placed() -> void:
	_setup(["1...."])
	player.max_bombs = 3
	player.apply_curse(Player.CurseType.EMP)
	var placed := []
	player.bomb_placed.connect(func(cell: Vector2i) -> void:
		placed.append(cell)
		arena.place_player_bomb(player, cell)
		player.increment_bomb_count())
	player.use_bomb_action()
	player.spawn_at(Vector2i(2, 0))
	player.use_bomb_action()
	assert_eq(placed.size(), 1, "one bomb, as they started")
	assert_eq(arena.bombs[Vector2i(0, 0)].explosion_range, GameSettings.starting_bomb_range)


# --- Sluggish, slippery, autorun, slow reload ---------------------------------

func test_sluggish_sets_a_slow_fixed_speed() -> void:
	_setup(["1"])
	GameSettings.curse_sluggish_speed = 1.5
	player.speed_bonus = 3.0
	player.apply_curse(Player.CurseType.SLUGGISH)
	assert_almost_eq(player.get_speed(), 1.5)
	player.add_curse(Player.CurseType.SPEED)
	assert_almost_eq(player.get_speed(), GameSettings.curse_speed, 0.0001, "the newer one wins")


func test_slippery_makes_every_floor_ice() -> void:
	GameSettings.hold_to_move = false  # (a tap: one press sends them sliding)
	_setup(["1.....#"])
	player.apply_curse(Player.CurseType.SLIPPERY)
	player.grid_move(Vector2.ZERO, Vector2i.RIGHT)
	assert_true(player.is_sliding, "slides on plain floor")
	for i in 10:
		player._move_timer = 0.0
		player.grid_move(Vector2.ZERO, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(5, 0), "all the way to the wall")
	assert_false(player.is_sliding)


func test_autorun_keeps_going_and_turns() -> void:
	GameSettings.hold_to_move = false
	_setup(["1....", ".....", "....."])
	player.apply_curse(Player.CurseType.AUTORUN)
	player.facing_direction = Vector2i.RIGHT
	for i in 2:
		player._move_timer = 0.0
		player.grid_move(Vector2.ZERO, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(2, 0), "on without a key held")
	player._move_timer = 0.0
	player.grid_move(Vector2.ZERO, Vector2i.DOWN)
	player._move_timer = 0.0
	player.grid_move(Vector2.ZERO, Vector2i.ZERO)
	assert_eq(player.grid_pos, Vector2i(2, 2), "a key turns them - and on they go")


func test_autorun_in_free_movement() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_setup(["1...."])
	player.apply_curse(Player.CurseType.AUTORUN)
	player.facing_direction = Vector2i.RIGHT
	var start := player.position.x
	player._handle_free_movement(0.1)
	assert_true(player.position.x > start, "moves with no input")


func test_slow_reload_slows_bomb_slots() -> void:
	_setup(["1"])
	GameSettings.bomb_reload_time = 2.0
	GameSettings.curse_slow_reload_factor = 4.0
	player.increment_bomb_count()
	player.apply_curse(Player.CurseType.SLOW_RELOAD)
	player._tick_bomb_reloads(2.0)
	assert_eq(player.current_bombs, 1, "not back yet")
	assert_almost_eq(player.get_bomb_reload_progress()[0], 0.25)
	player.clear_curses()
	player._tick_bomb_reloads(1.5)
	assert_eq(player.current_bombs, 0, "normal speed once it's gone")


# --- Leaky pockets ---------------------------------------------------------------

func test_leaky_pockets_pop_power_ups_out_nearby() -> void:
	_setup([".......", "...1...", "......."])
	player.apply_starting_stats()
	player.max_bombs += 2
	GameSettings.curse_leaky_interval = 1.0
	player.apply_curse(Player.CurseType.LEAKY)
	player._leak_powerups(0.5)
	assert_eq(player.max_bombs, GameSettings.starting_max_bombs + 2, "not yet")
	player._leak_powerups(0.5)
	assert_eq(player.max_bombs, GameSettings.starting_max_bombs + 1, "one popped out")
	assert_eq(arena._flying_powerups.size(), 1)
	var target: Vector2i = arena._flying_powerups.keys()[0]
	assert_ne(target, player.grid_pos, "not back onto them")
	assert_true(Vector2(target - player.grid_pos).length() <= GameSettings.curse_leaky_radius, "nearby")
	assert_eq((arena._flying_powerups[target] as Powerup).type, Powerup.Type.EXTRA_BOMB)
	player._leak_powerups(1.0)
	player._leak_powerups(1.0)
	assert_eq(player.max_bombs, GameSettings.starting_max_bombs, "never below where they started")


# --- Blind and paranoia: this screen only ------------------------------------------

func test_blind_darkens_only_the_cursed_players_own_screen() -> void:
	_setup(["1......"])
	var other := _add_player(2, Vector2i(6, 0))
	other.peer = 99  # another machine's
	other.apply_curse(Player.CurseType.BLIND)
	await _frames(3)
	assert_eq(arena.visions.darkness, 0.0, "their screen, not ours")
	player.apply_curse(Player.CurseType.BLIND)
	await wait_seconds(0.5)
	assert_eq(arena.visions.darkness, 1.0, "ours goes dark")
	assert_eq(arena.visions.screen_players(), [player] as Array[Player], "lit round our own player only")


func test_blind_on_a_shared_screen_darkens_it_for_everyone_on_it() -> void:
	_setup(["1......"])
	var other := _add_player(2, Vector2i(6, 0))
	other.apply_curse(Player.CurseType.BLIND)
	await wait_seconds(0.5)
	assert_eq(arena.visions.darkness, 1.0)
	assert_eq(arena.visions.screen_players().size(), 2, "a light round each of us")
	other.clear_curses()
	await wait_seconds(0.5)
	assert_eq(arena.visions.darkness, 0.0, "light again when it wears off")


func test_paranoia_shows_fake_bombs_that_harm_nothing() -> void:
	GameSettings.curse_paranoia_interval = 0.1
	GameSettings.bomb_fuse_time = 0.3
	_setup(["s.....", "..1...", "......"])
	player.apply_curse(Player.CurseType.PARANOIA)
	await wait_seconds(0.25)
	assert_false(arena.visions._fakes.is_empty(), "fake bombs appear")
	assert_true(arena.bombs.is_empty(), "nothing real")
	await wait_seconds(0.8)
	assert_true(player.is_alive, "their fire hurts nobody")
	assert_eq(arena.get_cell_type(Vector2i(0, 0)), Arena.CellType.SOFT_BLOCK, "and breaks nothing")
	player.clear_curses()
	await wait_seconds(0.6)
	assert_true(arena.visions._fakes.is_empty(), "gone with the curse")


func test_paranoia_of_another_machines_player_shows_nothing_here() -> void:
	GameSettings.curse_paranoia_interval = 0.1
	_setup(["......", "..1...", "......"])
	player.peer = 99
	player.apply_curse(Player.CurseType.PARANOIA)
	await wait_seconds(0.3)
	assert_true(arena.visions._fakes.is_empty())


func test_slippery_is_slipperier_than_ice_in_free_movement() -> void:
	GameSettings.movement_mode = GameSettings.MovementMode.FREE
	_setup(["1...i", ".....", ".....", "....."])
	var ice_player := _add_player(2, Vector2i(4, 0))
	for p: Player in [player, ice_player]:
		p.velocity = Vector2(0, 300)
	player.apply_curse(Player.CurseType.SLIPPERY)
	player.free_move(Vector2.ZERO, 0.1)
	ice_player.free_move(Vector2.ZERO, 0.1)
	assert_true(player.velocity.y > ice_player.velocity.y, "keeps more of its speed than on ice")
	assert_true(player.velocity.y > 0.0, "still sliding with no input")


func test_blind_darkness_is_opaque_away_from_the_players() -> void:
	_setup(["1......"])
	player.apply_curse(Player.CurseType.BLIND)
	await wait_seconds(0.5)
	assert_eq(CurseVisions.DARK_COLOR.a, 1.0, "nothing shows through")
	assert_eq(arena.visions._material.get_shader_parameter("strength"), 1.0)
