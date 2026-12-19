extends TestCase
## The clone power-up (Powerup.Type.CLONE, Arena.clone_player): another
## body of the same player, next to them, on the same controls. The player's
## out only once every body is; a body lost on the way drops nothing.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const GameScene := preload("res://game/game.tscn")
const EXPANSE := "res://levels/expanse.json"

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.bomb_fuse_time = 10.0
	GameSettings.powerup_immunity_time = 0.0


func _build(rows: Array[String] = ["#######", "#.....#", "#.....#", "#.....#", "#######"]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	player = PlayerScene.instantiate()
	player.player_id = 1
	player.device = "kb_wasd"
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(3, 2))
	arena.register_player(player)
	player.apply_starting_stats()
	player.bomb_placed.connect(func(cell: Vector2i) -> void:
		if arena.place_player_bomb(player, cell):
			player.increment_bomb_count())


func _clone() -> Player:
	arena.spawn_powerup(player.grid_pos, Powerup.Type.CLONE).try_collect(player)
	return player.clones[0] if not player.clones.is_empty() else null


func test_a_clone_appears_next_to_them_as_they_are() -> void:
	_build()
	player.max_bombs = 3
	player.has_kick = true
	player.items.take(Player.ItemType.MINE)
	player.apply_curse(Player.CurseType.INVERT)
	var body := _clone()
	assert_not_null(body)
	assert_true(body.is_clone())
	assert_eq(body.root(), player)
	var offset := body.grid_pos - player.grid_pos
	assert_true(absi(offset.x) <= 1 and absi(offset.y) <= 1 and offset != Vector2i.ZERO, "next to them")
	assert_eq(body.max_bombs, 3, "their power-ups")
	assert_true(body.has_kick)
	assert_eq(body.device, player.device, "the same controls")
	assert_eq(body.player_color, player.player_color)
	assert_eq(body.items.held, Player.ItemType.NONE, "no items of their own yet")
	assert_false(body.has_active_curse())
	assert_has(arena.players, body, "in the arena like any player")


func test_both_bodies_place_bombs_at_once() -> void:
	_build()
	var body := _clone()
	# Pressed at the start of a frame, so the players see it as just pressed
	# in that frame (after a suite that ended on a timer we'd be mid-frame).
	await get_tree().process_frame
	Input.action_press(Controls.action("kb_wasd", "bomb"))
	await get_tree().process_frame
	Input.action_release(Controls.action("kb_wasd", "bomb"))
	await get_tree().process_frame
	assert_true(arena.has_bomb_at(player.grid_pos), "the original's")
	assert_true(arena.has_bomb_at(body.grid_pos), "the clone's")


func test_no_more_clones_than_the_most() -> void:
	GameSettings.clone_max = 1
	_build()
	_clone()
	arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.CLONE).try_collect(player)
	assert_eq(player.clones.size(), 1)
	GameSettings.clone_max = 2
	arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.CLONE).try_collect(player)
	assert_eq(player.clones.size(), 2)


func test_a_lost_body_drops_nothing_and_they_play_on() -> void:
	GameSettings.death_drops = GameSettings.DeathDrops.SCATTER
	GameSettings.death_drop_percent = 100
	GameSettings.item_drop_on_death = true
	_build()
	player.max_bombs = 4
	var body := _clone()
	body.items.take(Player.ItemType.MINE)
	var died := [false]
	player.died.connect(func(_p: Player) -> void: died[0] = true)
	body.died.connect(func(_p: Player) -> void: died[0] = true)
	arena.kill_player(body, Vector2.ZERO)
	assert_false(died[0], "the player's still in")
	assert_false(body.is_alive)
	assert_true(player.team_in_round())
	await get_tree().process_frame
	assert_true(arena.powerups.is_empty(), "nothing dropped")
	arena.kill_player(player, Vector2.ZERO)
	assert_true(died[0], "the last body: they're out")
	assert_false(player.team_in_round())


func test_the_original_can_go_first() -> void:
	_build()
	var body := _clone()
	arena.kill_player(player, Vector2.ZERO)
	assert_true(player.team_in_round(), "the clone plays on")
	assert_eq(player.active_body(), body)


func test_the_force_field_spares_the_clones_bombs() -> void:
	_build()
	var body := _clone()
	player.apply_blessing(Player.BlessingType.FORCE_FIELD)
	var bomb := arena.place_bomb(body.grid_pos, 1, Color.WHITE, -1.0, &"bomb_place", body.get_player_id())
	await get_tree().process_frame
	assert_false(bomb.is_lobbed, "the player's own")


func test_while_one_aims_the_others_stand_still() -> void:
	_build(["#########", "#.......#", "#.......#", "#.......#", "#########"])
	var body := _clone()
	player.items.take(Player.ItemType.ORBITAL)
	player.use_interact()
	assert_true(player.items.is_aiming())
	var start := body.grid_pos
	var aim := player.items.aim
	Input.action_press(Controls.action("kb_wasd", "down"))
	for i in 30:
		await get_tree().process_frame
	Input.action_release(Controls.action("kb_wasd", "down"))
	assert_eq(body.grid_pos, start, "the clone waits")
	assert_ne(player.items.aim, aim, "the crosshair moves")
	Input.action_press(Controls.action("kb_wasd", "bomb"))
	await get_tree().process_frame
	Input.action_release(Controls.action("kb_wasd", "bomb"))
	await get_tree().process_frame
	assert_false(player.items.is_aiming(), "put away")
	assert_false(arena.has_bomb_at(body.grid_pos), "the clone didn't bomb meanwhile")
	var way := "up" if body.grid_pos.y == 3 else "down"
	Input.action_press(Controls.action("kb_wasd", way))
	for i in 30:
		await get_tree().process_frame
	Input.action_release(Controls.action("kb_wasd", way))
	assert_ne(body.grid_pos, start, "free again")


func test_firing_doesnt_start_the_others_items() -> void:
	_build(["#########", "#.......#", "#.......#", "#.......#", "#########"])
	var body := _clone()
	player.items.take(Player.ItemType.ORBITAL)
	player.use_interact()
	body.items.take(Player.ItemType.ORBITAL)
	Input.action_press(Controls.action("kb_wasd", "interact"))
	await get_tree().process_frame
	Input.action_release(Controls.action("kb_wasd", "interact"))
	await get_tree().process_frame
	assert_false(player.items.is_aiming(), "fired")
	assert_false(body.items.is_aiming(), "the press was the aiming one's")


func test_pickups_are_their_own_by_default() -> void:
	GameSettings.clone_shared_pickups = false
	_build()
	var body := _clone()
	arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.KICK).try_collect(player)
	arena.spawn_powerup(Vector2i(1, 3), Powerup.Type.ITEM_MINE).try_collect(player)
	assert_true(player.has_kick)
	assert_false(body.has_kick)
	assert_eq(body.items.held, Player.ItemType.NONE)


func test_clones_can_share_everything() -> void:
	GameSettings.clone_shared_pickups = true
	GameSettings.item_capacity = 3
	_build()
	player.items.take(Player.ItemType.LASER)
	var body := _clone()
	assert_eq(body.items.held, Player.ItemType.LASER, "starts with their items")
	arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.EXTRA_BOMB).try_collect(body)
	assert_eq(player.max_bombs, body.max_bombs, "one picks up, both get it")
	arena.spawn_powerup(Vector2i(1, 2), Powerup.Type.ITEM_MINE).try_collect(player)
	assert_has(body.items.all_items(), Player.ItemType.MINE)
	arena.spawn_powerup(Vector2i(1, 3), Powerup.Type.CURSE_INVERT).try_collect(body)
	assert_true(player.has_active_curse(), "curses too")
	var lives := player.lives
	arena.spawn_powerup(Vector2i(5, 1), Powerup.Type.LIFE).try_collect(body)
	assert_eq(player.lives, lives + 1, "a life is the player's: once")


func _counts(types: Array[Powerup.Type]) -> Dictionary:
	var counts := {}
	for type in types:
		counts[type] = counts.get(type, 0) + 1
	return counts


func test_what_a_lost_body_had_beyond_the_other() -> void:
	_build()
	var body := _clone()
	player.max_bombs = GameSettings.starting_max_bombs + 1
	body.max_bombs = GameSettings.starting_max_bombs + 3
	body.has_kick = true
	player.has_pierce = true
	var beyond := Arena.powers_beyond(body, [player])
	assert_eq(_counts(beyond), { Powerup.Type.EXTRA_BOMB: 2, Powerup.Type.KICK: 1 }, "B minus A")


func test_by_default_a_lost_bodys_powers_are_gone() -> void:
	GameSettings.clone_lost_powers = GameSettings.CloneLostPowers.LOST
	_build()
	var body := _clone()
	body.has_kick = true
	arena.kill_player(body, Vector2.ZERO)
	await get_tree().process_frame
	assert_false(player.has_kick)
	assert_true(arena.powerups.is_empty())


func test_a_lost_bodys_powers_can_go_to_another_copy() -> void:
	GameSettings.clone_lost_powers = GameSettings.CloneLostPowers.OTHER_COPY
	_build()
	player.max_bombs = 2
	var body := _clone()
	body.max_bombs = 4
	body.has_kick = true
	arena.kill_player(body, Vector2.ZERO)
	assert_eq(player.max_bombs, 4, "the two it had more")
	assert_true(player.has_kick)


func test_a_lost_bodys_powers_can_scatter() -> void:
	GameSettings.clone_lost_powers = GameSettings.CloneLostPowers.SCATTER
	GameSettings.death_drop_radius = 0.0
	GameSettings.clone_max = 2
	_build()
	player.has_kick = true
	var body := _clone()
	var other: Player = arena.clone_player(player)
	body.has_kick = true
	body.has_throw = true
	other.has_pierce = false
	body.has_pierce = true
	other.has_pierce = true
	var kicks := player.has_kick
	arena.kill_player(body, Vector2.ZERO)
	for i in 40:  # (till they've landed - not just before they're off)
		await wait_seconds(0.1)
		if arena._flying_powerups.is_empty() and not arena.powerups.is_empty():
			break
	var dropped: Array[Powerup.Type] = []
	for powerup: Powerup in arena.powerups.values():
		dropped.append(powerup.type)
	assert_eq(dropped, [Powerup.Type.THROW] as Array[Powerup.Type], "only what no other copy has")
	assert_eq(player.has_kick, kicks)
	assert_false(player.has_throw, "not handed on")


# --- In a game ------------------------------------------------------------------------

func _start_xl() -> Game:
	GameSettings.custom_level_path = EXPANSE
	var game: Game = add_temp(GameScene.instantiate())
	game.players[1].peer = 2  # (as if on a machine of its own)
	game.camera.fit()
	return game


func test_the_round_goes_on_while_a_clone_is_in() -> void:
	GameSettings.draw_window = 0.0
	var game := _start_xl()
	var mine := game.players[0]
	var body := game._arena.clone_player(mine)
	assert_not_null(body)
	mine.kill()
	await get_tree().process_frame
	assert_false(game.game_over, "their clone's still in")
	game.players[1].kill()
	await get_tree().process_frame
	assert_true(game.game_over)
	assert_eq(game.round_winners, [mine], "they win, by their clone")


func test_the_camera_keeps_both_on_the_screen() -> void:
	GameSettings.clone_camera = GameSettings.CloneCamera.FRAME_BOTH
	var game := _start_xl()
	var mine := game.players[0]
	var body := game._arena.clone_player(mine)
	mine.position = Vector2(1200, 1000)
	body.position = Vector2(2200, 1000)
	for i in 60:  # (it glides over, zooming out)
		game.camera.follow(0.05)
	var camera: Camera2D = game.get_node("Camera2D")
	assert_true(camera.zoom.x < 1.0, "zoomed out")
	var expected := GameCamera.camera_center(Vector2(1700, 1000), game._arena.get_pixel_size(),
		game.get_viewport_rect().size, camera.zoom.x, game._hud_top())
	assert_true(camera.position.distance_to(expected) < 3.0, "between them: %s" % camera.position)


func test_too_far_apart_the_camera_stays_on_the_original() -> void:
	GameSettings.clone_camera = GameSettings.CloneCamera.FRAME_BOTH
	var game := _start_xl()
	var mine := game.players[0]
	var body := game._arena.clone_player(mine)
	mine.position = Vector2(1300, 1000)
	body.position = Vector2(5000, 3000)
	game.camera.follow(0.0)
	var camera: Camera2D = game.get_node("Camera2D")
	assert_almost_eq(camera.zoom.x, GameCamera.MIN_FRAME_ZOOM, 0.001, "as far out as it goes")
	var expected := GameCamera.camera_center(mine.position, game._arena.get_pixel_size(),
		game.get_viewport_rect().size, camera.zoom.x, game._hud_top())
	assert_eq(camera.position, expected, "on the original")


func test_the_camera_can_stay_on_the_original() -> void:
	GameSettings.clone_camera = GameSettings.CloneCamera.FOLLOW_ORIGINAL
	var game := _start_xl()
	var mine := game.players[0]
	var body := game._arena.clone_player(mine)
	mine.position = Vector2(1300, 1000)
	body.position = Vector2(3000, 1000)
	game.camera.follow(0.0)
	var camera: Camera2D = game.get_node("Camera2D")
	assert_eq(camera.zoom, Vector2.ONE)
	var radar: RadarHud = game.get_node("RadarHud")
	assert_true(radar.arrows().any(func(arrow: Array) -> bool: return arrow[0] == body),
		"an arrow to the clone off the screen")


func test_the_screen_can_split() -> void:
	GameSettings.clone_camera = GameSettings.CloneCamera.SPLIT_SCREEN
	var game := _start_xl()
	var mine := game.players[0]
	var body := game._arena.clone_player(mine)
	body.position = Vector2(3000, 1000)
	game.camera.follow(0.0)
	assert_true(game.camera.is_split())
	var split: SplitView = game.camera.get_node("SplitView")
	var half := Vector2(game.get_viewport_rect().size.x * 0.5, game.get_viewport_rect().size.y)
	assert_eq(split.camera.position, GameCamera.camera_center(body.position, game._arena.get_pixel_size(), half,
		1.0, game._hud_top()), "the clone on the right")
	body.kill()
	game.camera.follow(0.0)
	assert_false(game.camera.is_split(), "one again once the clone's gone")


func test_players_can_start_with_clones() -> void:
	GameSettings.starting_clones = 1
	GameSettings.start_item = Powerup.Type.ITEM_MINE
	var game := _start_xl()
	game._start_round()
	var mine := game.players[0]
	assert_eq(mine.clones.size(), 1, "made at GO")
	assert_eq(mine.clones[0].items.held, Player.ItemType.MINE, "with what everyone starts with")
