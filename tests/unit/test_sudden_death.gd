extends TestCase
## Sudden death: after a while a round turns nasty - bombs or missiles from
## the sky, or the arena falling into the void.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const GameScene := preload("res://game/game.tscn")

var arena: Arena


func before_each() -> void:
	GameSettings.explosion_duration = 0.2


func _build(rows: Array[String]) -> Arena:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	arena.seed_random(42)
	return arena


func _player_at(cell: Vector2i) -> Player:
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(cell)
	arena.register_player(player)
	return player


func _only(scenario_key: String) -> void:
	for key: String in SuddenDeath.SCENARIO_SETTINGS.values():
		GameSettings.set(key, 0)
	GameSettings.set(scenario_key, 10)


func _sudden_death(time: float) -> SuddenDeath:
	GameSettings.sudden_death_time = time
	var sudden := SuddenDeath.new()
	sudden.setup(arena, true)
	arena.add_child(sudden)
	return sudden


# --- Picking a scenario -----------------------------------------------------------------

func test_scenarios_are_picked_by_their_chances() -> void:
	_only("sudden_death_weight_void")
	for roll in [0.0, 0.5, 0.99]:
		assert_eq(SuddenDeath.pick(roll), SuddenDeath.Scenario.VOID)
	GameSettings.sudden_death_weight_bombs = 10  # now half and half
	assert_eq(SuddenDeath.pick(0.2), SuddenDeath.Scenario.BOMBS)
	assert_eq(SuddenDeath.pick(0.8), SuddenDeath.Scenario.VOID)


func test_no_sudden_death_when_off() -> void:
	GameSettings.sudden_death_time = 0.0
	assert_false(SuddenDeath.is_enabled(), "no time set")
	GameSettings.sudden_death_time = 60.0
	for key: String in SuddenDeath.SCENARIO_SETTINGS.values():
		GameSettings.set(key, 0)
	assert_false(SuddenDeath.is_enabled(), "every scenario at 0%")


func test_it_starts_when_the_clock_runs_out() -> void:
	_build(["#####", "#...#", "#####"])
	_only("sudden_death_weight_missiles")
	var sudden := _sudden_death(0.3)
	var started := []
	sudden.started.connect(func(scenario: int) -> void: started.append(scenario))
	await wait_seconds(0.4)
	assert_true(started.is_empty(), "the clock only runs once the round is on")
	sudden.start_clock()
	await wait_seconds(0.45)
	assert_eq(started, [SuddenDeath.Scenario.MISSILES])
	assert_eq(sudden.time_left, 0.0)


# --- From the sky -------------------------------------------------------------------------

func test_a_bomb_from_the_sky_lands_with_its_own_fuse() -> void:
	_build(["#####", "#...#", "#####"])
	arena.land_sky_bomb(Vector2i(2, 1), 3.5, 4)
	var bomb: Bomb = arena.bombs.get(Vector2i(2, 1))
	assert_not_null(bomb)
	assert_almost_eq(bomb.fuse_time, 3.5, 0.001, "not the players' fuse")
	assert_eq(bomb.explosion_range, 4)


func test_a_bomb_from_the_sky_can_land_on_a_player() -> void:
	_build(["#####", "#...#", "#####"])
	var player := _player_at(Vector2i(2, 1))
	arena.land_sky_bomb(Vector2i(2, 1), 2.0, 1)
	assert_true(arena.bombs.has(Vector2i(2, 1)), "it lies under them")
	assert_true(player.is_alive, "landing doesn't hurt - the blast does")


func test_landing_on_a_bomb_sets_it_off() -> void:
	# A player put a bomb where the crosshair was.
	_build(["#######", "#.....#", "#######"])
	var theirs := arena.place_bomb(Vector2i(3, 1), 1)
	var gone := []
	theirs.exploded.connect(func(_pos: Vector2i, _range: int) -> void: gone.append(true))
	arena.land_sky_bomb(Vector2i(3, 1), 2.0, 2)
	assert_true(arena.is_burning(Vector2i(3, 1)), "went off on impact")
	assert_true(arena.is_burning(Vector2i(5, 1)), "with the falling bomb's range")
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	assert_false(gone.is_empty(), "and set the bomb that was there off")


func test_a_missile_explodes_where_it_lands() -> void:
	_build(["#######", "#.....#", "#######"])
	var player := _player_at(Vector2i(4, 1))
	arena.explode_at(Vector2i(3, 1), 1)
	assert_true(arena.is_burning(Vector2i(3, 1)))
	assert_true(arena.is_burning(Vector2i(4, 1)))
	assert_false(arena.is_burning(Vector2i(5, 1)), "range 1")
	await get_tree().process_frame
	assert_false(player.is_alive)


func test_drops_aim_at_open_tiles_and_land() -> void:
	_build(["#######", "#..s..#", "#.#.#.#", "#.....#", "#######"])
	_only("sudden_death_weight_missiles")
	GameSettings.sky_missile_warning_time = 0.4
	GameSettings.sky_missile_interval = 0.2
	GameSettings.sky_missile_count = 3
	var sudden := _sudden_death(0.05)
	sudden.start_clock()
	await wait_seconds(0.9)  # starts, waits a moment, aims
	var drops := sudden.get_children().filter(func(child: Node) -> bool: return child is SkyDrop)
	assert_true(drops.size() >= 3, "three at a time: %d" % drops.size())
	for drop: SkyDrop in drops:
		assert_true(arena.get_cell_type(drop.cell) == Arena.CellType.EMPTY, "aimed at open floor: %s" % drop.cell)
	var cells := drops.map(func(drop: SkyDrop) -> Vector2i: return drop.cell)
	await wait_seconds(0.5)
	assert_true(cells.any(func(cell: Vector2i) -> bool: return arena.is_burning(cell)), "they went off as they landed")


func test_drops_come_faster_and_bigger() -> void:
	_build(["#########", "#.......#", "#.......#", "#########"])
	_only("sudden_death_weight_bombs")
	GameSettings.sky_bomb_interval = 1.0
	GameSettings.sky_bomb_speedup = 50.0
	GameSettings.sky_bomb_count = 1
	GameSettings.sky_bomb_more_every = 0.1
	var sudden := _sudden_death(0.0)
	sudden.begin(SuddenDeath.Scenario.BOMBS)
	sudden._update_drops(0.7)  # past the first wait: one drop
	assert_eq(sudden._drop_interval, 0.5, "the next comes sooner")
	assert_true(sudden._per_drop > 1, "and brings more")


func test_bombs_and_missiles_from_the_sky_have_their_own_settings() -> void:
	_build(["#########", "#.......#", "#.......#", "#########"])
	GameSettings.sky_bomb_interval = 1.0
	GameSettings.sky_bomb_count = 2
	GameSettings.sky_missile_interval = 3.0
	GameSettings.sky_missile_count = 5
	var bombs := _sudden_death(0.0)
	bombs.begin(SuddenDeath.Scenario.BOMBS)
	assert_eq(bombs._drop_interval, 1.0)
	assert_eq(bombs._per_drop, 2)
	var missiles := _sudden_death(0.0)
	missiles.begin(SuddenDeath.Scenario.MISSILES)
	assert_eq(missiles._drop_interval, 3.0)
	assert_eq(missiles._per_drop, 5)


func test_the_old_shared_sky_settings_go_to_both() -> void:
	var path := "user://test_old_sky_settings.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value(GameSettings.SECTION, "sky_drop_count", 4)
	cfg.set_value(GameSettings.SECTION, "sky_warning_time", 2.5)
	cfg.save(path)
	GameSettings.load_settings(path)
	DirAccess.remove_absolute(path)
	assert_eq(GameSettings.sky_bomb_count, 4)
	assert_eq(GameSettings.sky_missile_count, 4)
	assert_eq(GameSettings.sky_missile_warning_time, 2.5)
	var rules := LevelData.level_settings({ "sky_drop_interval": 0.5 })
	assert_eq(rules, { "sky_bomb_interval": 0.5, "sky_missile_interval": 0.5 }, "a level's own rules too")


# --- The void -----------------------------------------------------------------------------

func test_a_tile_falls_into_the_void() -> void:
	_build(["#####", "#.s.#", "#####"])
	arena.make_void(Vector2i(2, 1))
	assert_true(arena.is_hole(Vector2i(2, 1)))
	assert_false(arena._soft_blocks.has(Vector2i(2, 1)), "the crate went with it")
	assert_false(arena.can_become_void(Vector2i(0, 1)), "the outer wall stays")
	assert_false(arena.can_become_void(Vector2i(2, 1)), "already gone")


func test_whatever_is_on_the_tile_falls_too() -> void:
	_build(["######", "#....#", "######"])
	var player := _player_at(Vector2i(1, 1))
	arena.place_bomb(Vector2i(3, 1), 1)
	arena.spawn_powerup(Vector2i(4, 1), Powerup.Type.KICK)
	GameSettings.void_escape_time = 1.0
	arena.make_void(Vector2i(1, 1))
	arena.make_void(Vector2i(3, 1))
	arena.make_void(Vector2i(4, 1))
	assert_true(player.is_alive, "a moment to step off first")
	player._tick_void_escape(1.01)
	assert_false(player.is_alive, "too slow: the player fell")
	assert_false(arena.bombs.has(Vector2i(3, 1)), "the bomb dropped in")
	assert_false(arena.powerups.has(Vector2i(4, 1)), "the power-up is lost")


func test_stepping_off_a_falling_tile_in_time() -> void:
	GameSettings.void_escape_time = 1.0
	_build(["######", "#....#", "######"])
	var player := _player_at(Vector2i(1, 1))
	arena.make_void(Vector2i(1, 1))
	player._tick_void_escape(0.5)
	assert_true(walk_tile(player, Vector2i.RIGHT))
	player._tick_void_escape(1.0)
	assert_true(player.is_alive, "made it off")
	walk_tile(player, Vector2i.LEFT)
	assert_false(player.is_alive, "back on it later: a hole like any other")


func test_with_no_time_to_escape_they_fall_at_once() -> void:
	GameSettings.void_escape_time = 0.0
	_build(["######", "#....#", "######"])
	var player := _player_at(Vector2i(1, 1))
	arena.make_void(Vector2i(1, 1))
	assert_false(player.is_alive)


func test_the_bouncer_hops_anywhere_at_random() -> void:
	_build(["############", "#..........#", "#..........#", "############"])
	_only("sudden_death_weight_void")
	var sudden := SuddenDeath.new()
	sudden.setup(arena, true)
	arena.add_child(sudden)
	sudden.scenario = SuddenDeath.Scenario.VOID
	sudden._bouncer = VoidBouncer.new()
	arena.add_child(sudden._bouncer)
	sudden._bouncer.cell = Vector2i(1, 1)
	var far := false
	for i in 200:
		sudden._hop_to_next(false)
		var target: Vector2i = sudden._bouncer._target
		if absi(target.x - 1) + absi(target.y - 1) > 4:
			far = true
			break
	assert_true(far, "far tiles too, not only near ones")


func _void_bouncer_at(cell: Vector2i) -> SuddenDeath:
	_only("sudden_death_weight_void")
	var sudden := SuddenDeath.new()
	sudden.setup(arena, true)
	arena.add_child(sudden)
	sudden.scenario = SuddenDeath.Scenario.VOID
	sudden._bouncer = VoidBouncer.new()
	arena.add_child(sudden._bouncer)
	sudden._bouncer.cell = cell
	return sudden


func test_the_bouncer_hops_only_so_far_when_set() -> void:
	GameSettings.void_hop_distance = 2
	_build(["##############", "#............#", "#............#", "#............#", "##############"])
	var sudden := _void_bouncer_at(Vector2i(6, 2))
	for i in 100:
		sudden._bouncer.cell = Vector2i(6, 2)
		sudden._hop_to_next(false)
		var target: Vector2i = sudden._bouncer._target
		assert_true(Vector2(target - Vector2i(6, 2)).length() <= 2.001, "%s is within 2 tiles" % target)


func test_with_nothing_near_left_the_bouncer_goes_anywhere() -> void:
	GameSettings.void_hop_distance = 1
	# (Within 1 tile there's only the outer wall and a hole.)
	_build(["##########", "#.o......#", "##########"])
	var sudden := _void_bouncer_at(Vector2i(1, 1))
	for i in 20:
		sudden._bouncer.cell = Vector2i(1, 1)
		sudden._hop_to_next(false)
		assert_true(sudden._bouncer._target.x >= 3, "still hops - further, then")


func test_the_bouncer_breaks_tiles_where_it_lands() -> void:
	_build(["#######", "#.....#", "#.....#", "#######"])
	_only("sudden_death_weight_void")
	GameSettings.void_interval = 0.15
	var sudden := _sudden_death(0.0)
	sudden.begin(SuddenDeath.Scenario.VOID)
	await wait_seconds(1.6)  # drops in, then hops
	var holes := 0
	for x in arena.width:
		for y in arena.height:
			if arena.is_hole(Vector2i(x, y)):
				holes += 1
	assert_true(holes >= 3, "tiles fell away: %d" % holes)


func test_it_stops_when_the_round_is_decided() -> void:
	_build(["#######", "#.....#", "#.....#", "#######"])
	var sudden := _sudden_death(0.0)
	GameSettings.void_interval = 0.15
	sudden.begin(SuddenDeath.Scenario.VOID)
	await wait_seconds(1.0)
	arena.freeze_round()
	await get_tree().process_frame
	var holes := _count_holes()
	await wait_seconds(0.6)
	assert_eq(_count_holes(), holes, "nothing more falls away")


func _count_holes() -> int:
	var holes := 0
	for x in arena.width:
		for y in arena.height:
			if arena.is_hole(Vector2i(x, y)):
				holes += 1
	return holes


# --- In a game ----------------------------------------------------------------------------

func test_the_game_shows_the_clock_and_the_banner() -> void:
	GameSettings.round_countdown = false
	GameSettings.sudden_death_time = 0.3
	_only("sudden_death_weight_bombs")
	var game: Game = add_temp(GameScene.instantiate())
	var hud: SuddenDeathHud = game.get_node("SuddenDeathHud")
	await get_tree().process_frame
	assert_true(hud._clock.text.begins_with("0:0"), hud._clock.text)
	await wait_seconds(0.5)
	assert_true(hud.is_banner_showing(), "SUDDEN DEATH banner")
	assert_true(hud._clock.text.contains("SUDDEN DEATH"), hud._clock.text)


func test_the_arena_stays_clear_of_the_clock() -> void:
	GameSettings.round_countdown = false
	GameSettings.sudden_death_time = 60.0
	var game: Game = add_temp(GameScene.instantiate())
	var hud: SuddenDeathHud = game.get_node("SuddenDeathHud")
	await get_tree().process_frame
	await get_tree().process_frame
	var camera: Camera2D = game.get_node("Camera2D")
	var view := game.get_viewport_rect().size
	# The arena's top edge is at y = 0 (arena pixels).
	var arena_top_on_screen := view.y * 0.5 - camera.get_screen_center_position().y * camera.zoom.y
	assert_true(arena_top_on_screen >= hud.get_bottom(), "arena top %.1f, clock bottom %.1f" % [arena_top_on_screen, hud.get_bottom()])
	var arena_bottom_on_screen := arena_top_on_screen + game._arena.get_pixel_size().y * camera.zoom.y
	assert_true(arena_bottom_on_screen <= view.y + 0.5, "and still all on screen")


func test_in_a_match_the_clock_is_in_the_score_bar() -> void:
	GameSettings.round_countdown = false
	GameSettings.sudden_death_time = 60.0
	MatchState.start(["res://levels/classic.json"] as Array[String], 3, false)
	var game: Game = add_temp(GameScene.instantiate())
	var hud: SuddenDeathHud = game.get_node("SuddenDeathHud")
	var bar: Control = game.get_node("ScoreHud/Bar")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(hud._clock.get_parent(), bar, "in the bar")
	assert_true(hud._clock.is_visible_in_tree())
	assert_false(hud._pill.visible, "no pill of its own")
	assert_almost_eq(hud._clock.get_global_rect().get_center().x, bar.get_global_rect().get_center().x, 1.0, "centered")
	# The arena's top edge (y = 0) is below the bar.
	var camera: Camera2D = game.get_node("Camera2D")
	var arena_top_on_screen := game.get_viewport_rect().size.y * 0.5 - camera.get_screen_center_position().y * camera.zoom.y
	assert_true(arena_top_on_screen >= bar.get_global_rect().end.y, "the arena starts under the bar")
	GameSettings.show_round_clock = false
	await get_tree().process_frame
	assert_false(hud._clock.is_visible_in_tree(), "the setting hides it")


func test_no_sudden_death_in_the_test_arena() -> void:
	var game: Game = add_temp(preload("res://game/test_game.tscn").instantiate())
	assert_null(game.get_node_or_null("SuddenDeathHud"))


# --- The snail ------------------------------------------------------------------------

## A sudden death already under way with `scenario`.
func _started(scenario: SuddenDeath.Scenario) -> SuddenDeath:
	var sudden := _sudden_death(100.0)
	sudden.begin(scenario)
	return sudden


func test_the_snail_comes_for_the_nearest_player_and_eats_them() -> void:
	_build(["#########", "#.......#", "#.......#", "#.......#", "#########"])
	var near := _player_at(Vector2i(2, 2))
	var far := _player_at(Vector2i(7, 3))
	var sudden := _started(SuddenDeath.Scenario.SNAIL)
	var snail: Snail = sudden._snail
	assert_not_null(snail)
	var start := snail.position
	sudden._snail.position = Grid.grid_to_world(Vector2i(1, 1))
	sudden._update_snail(0.1)
	assert_true(snail.position.distance_to(near.position) < Grid.grid_to_world(Vector2i(1, 1)).distance_to(near.position),
		"towards the nearest")
	for i in 200:
		sudden._update_snail(0.05)
		if not near.is_alive:
			break
	assert_false(near.is_alive, "eaten")
	assert_true(far.is_alive)
	assert_ne(start, Vector2.ZERO)


func test_the_snail_starts_far_from_everyone_and_speeds_up() -> void:
	_build(["#########", "#.......#", "#.......#", "#.......#", "#########"])
	_player_at(Vector2i(1, 1))
	GameSettings.snail_speed = 1.0
	GameSettings.snail_acceleration = 0.5
	var sudden := _started(SuddenDeath.Scenario.SNAIL)
	assert_eq(sudden._snail.position, Grid.grid_to_world(Vector2i(8, 4)), "the far corner of the edge")
	sudden._update_snail(1.0)
	assert_almost_eq(sudden._snail_speed, 1.5, 0.001)


func test_ghosts_are_safe_from_the_snail() -> void:
	_build(["#######", "#.....#", "#######"])
	var ghost := _player_at(Vector2i(3, 1))
	ghost.apply_blessing(Player.BlessingType.GHOST)
	var sudden := _started(SuddenDeath.Scenario.SNAIL)
	sudden._snail.position = ghost.position
	sudden._update_snail(0.1)
	assert_true(ghost.is_alive)


# --- Tag --------------------------------------------------------------------------------

func test_tag_passes_on_and_everyone_tagged_dies_at_the_end() -> void:
	GameSettings.tag_time = 10.0
	GameSettings.tag_back_delay = 0.0
	_build(["#########", "#.......#", "#########"])
	var players: Array[Player] = [_player_at(Vector2i(1, 1)), _player_at(Vector2i(4, 1)), _player_at(Vector2i(7, 1))]
	for i in players.size():
		players[i].player_id = i + 1
	var sudden := _started(SuddenDeath.Scenario.TAG)
	var free := arena.get_player_by_id(sudden._tag.free_id)
	assert_has(players, free, "someone's free")
	var tagged: Player = players[0] if free != players[0] else players[1]
	tagged.position = free.position + Vector2(10, 0)
	sudden._update_tag()
	assert_eq(sudden._tag.free_id, tagged.get_player_id(), "tagged them: free now")
	sudden._tag.time_left = 0.0
	sudden._update_tag()
	for player in players:
		assert_eq(player.is_alive, player == tagged, "Player %d" % player.get_player_id())


func test_tag_starts_over_when_someone_comes_back_on_a_spare_life() -> void:
	GameSettings.tag_time = 10.0
	_build(["#######", "#.....#", "#######"])
	var a := _player_at(Vector2i(1, 1))
	var b := _player_at(Vector2i(5, 1))
	a.player_id = 1
	b.player_id = 2
	b.lives = 2
	var sudden := _started(SuddenDeath.Scenario.TAG)
	sudden._tag_free(1, 0.0, 0.0)
	sudden._update_tag()
	assert_true(b.is_respawning, "tagged at the end: lost a life")
	assert_eq(sudden._tag.free_id, 1, "the free one stays free")
	assert_almost_eq(sudden._tag.time_left, 10.0, 0.001, "the clock starts over")
	b.respawn_at(Vector2i(5, 1))
	b.invulnerable_time = 0.0
	sudden._tag.time_left = 0.0
	sudden._update_tag()
	assert_false(b.is_in_round(), "tagged again at the end: out")


func test_no_tag_backs_straight_away() -> void:
	GameSettings.tag_back_delay = 1.0
	_build(["#######", "#.....#", "#######"])
	var a := _player_at(Vector2i(1, 1))
	var b := _player_at(Vector2i(2, 1))
	a.player_id = 1
	b.player_id = 2
	var sudden := _started(SuddenDeath.Scenario.TAG)
	sudden._tag_free(1, 10.0, 0.0)
	b.position = a.position
	sudden._update_tag()
	assert_eq(sudden._tag.free_id, 2)
	sudden._update_tag()
	assert_eq(sudden._tag.free_id, 2, "not tagged back at once")


func test_if_the_free_player_dies_someone_else_is_freed() -> void:
	_build(["#######", "#.....#", "#######"])
	var a := _player_at(Vector2i(1, 1))
	var b := _player_at(Vector2i(5, 1))
	a.player_id = 1
	b.player_id = 2
	var sudden := _started(SuddenDeath.Scenario.TAG)
	sudden._tag_free(1, 10.0, 0.0)
	a.kill()
	sudden._update_tag()
	assert_eq(sudden._tag.free_id, 2)


# --- The deadly fog ------------------------------------------------------------------

func test_the_fog_fills_from_the_outside_in() -> void:
	GameSettings.fog_variability = 0
	_build(["#########", "#.......#", "#.......#", "#.......#", "#.......#", "#.......#", "#########"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Ring by ring: the outer floor tiles (depth 1 - 20 of them) all go before
	# any further in.
	for i in 20:
		var cell := SuddenDeath.pick_fog_cell(arena, rng.randf())
		var depth := mini(mini(cell.x, cell.y), mini(arena.width - 1 - cell.x, arena.height - 1 - cell.y))
		assert_eq(depth, 1, "the outer ring first: %s" % cell)
		arena.fill_mist(cell, LevelData.Tile.POISON_MIST)
	var next := SuddenDeath.pick_fog_cell(arena, rng.randf())
	assert_eq(mini(mini(next.x, next.y), mini(arena.width - 1 - next.x, arena.height - 1 - next.y)), 2, "then the next ring")


func test_with_variability_the_fog_reaches_in_early() -> void:
	GameSettings.fog_variability = 100
	_build(["#########", "#.......#", "#.......#", "#.......#", "#.......#", "#.......#", "#########"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var inner_early := false
	for i in 12:
		var cell := SuddenDeath.pick_fog_cell(arena, rng.randf())
		if mini(mini(cell.x, cell.y), mini(arena.width - 1 - cell.x, arena.height - 1 - cell.y)) > 1:
			inner_early = true
		arena.fill_mist(cell, LevelData.Tile.POISON_MIST)
	assert_true(inner_early, "some of it got further in before the edge was full")


func test_the_fog_takes_over_other_mist_and_fills_everything() -> void:
	GameSettings.fog_interval = 0.05
	_build(["#####", "#...#", "#####"])
	arena.fill_mist(Vector2i(2, 1), LevelData.Tile.SPEED_MIST)
	var sudden := _started(SuddenDeath.Scenario.FOG)
	sudden._fog_wait = 0.0
	sudden._update_fog(1.0)
	for x in range(1, 4):
		assert_eq(arena.get_mist(Vector2i(x, 1)), LevelData.Tile.POISON_MIST, "tile %d" % x)
	assert_eq(SuddenDeath.pick_fog_cell(arena, 0.5), Arena.NO_EXIT, "nothing left")


# --- Laser beams ---------------------------------------------------------------------

func test_a_laser_warns_in_the_middle_then_sweeps_and_burns() -> void:
	GameSettings.laser_warning_time = 0.5
	GameSettings.laser_speed = 2.0
	GameSettings.laser_acceleration = 1.0
	_build(["#########", "#.......#", "#.......#", "#.......#", "#########"])
	var player := _player_at(Vector2i(1, 1))
	var sudden := _started(SuddenDeath.Scenario.LASER)
	var beam: LaserBeam = sudden._lasers[0]
	assert_eq(beam.position, Grid.grid_size_to_world(arena.width, arena.height) * 0.5, "in the middle")
	assert_false(beam.is_on(), "warning first")
	var start := beam.position
	sudden._update_lasers(0.1)
	assert_eq(beam.position, start, "doesn't move while warning")
	beam.warning = 0.0
	sudden._update_lasers(0.5)
	assert_ne(beam.position, start, "sweeping")
	assert_almost_eq(beam.speed, 2.5 * Grid.TILE_SIZE, 0.01, "faster")
	beam.position = player.position
	sudden._update_lasers(0.0)
	assert_false(player.is_alive, "burnt")


func test_more_laser_beams_come_unless_its_just_the_one() -> void:
	_build(["#########", "#.......#", "#.......#", "#########"])
	GameSettings.laser_spawn_interval = 2.0
	var sudden := _started(SuddenDeath.Scenario.LASER)
	sudden._update_lasers(2.1)
	assert_eq(sudden._lasers.size(), 2)
	GameSettings.laser_spawn_interval = 0.0
	sudden._update_lasers(10.0)
	assert_eq(sudden._lasers.size(), 2, "0: no more")


func test_lasers_stay_in_the_arena() -> void:
	_build(["#######", "#.....#", "#.....#", "#######"])
	var sudden := _started(SuddenDeath.Scenario.LASER)
	var beam: LaserBeam = sudden._lasers[0]
	beam.warning = 0.0
	var area := Rect2(Vector2.ZERO, Grid.grid_size_to_world(arena.width, arena.height))
	for i in 300:
		sudden._update_lasers(0.05)
		assert_true(area.has_point(beam.position), "inside: %s" % beam.position)
