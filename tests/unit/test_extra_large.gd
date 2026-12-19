extends TestCase
## Extra large levels (LevelData.extra_large): the camera follows each
## player instead of showing the whole level - and the radar power-up, which
## points to the players off the screen.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const GameScene := preload("res://game/game.tscn")
const EXPANSE := "res://levels/expanse.json"


# --- The level -----------------------------------------------------------------------

func test_a_level_keeps_being_extra_large() -> void:
	var level := LevelData.new(30, 20)
	assert_false(LevelData.from_dict(level.to_dict()).extra_large)
	assert_false(level.to_dict().has("extra_large"), "only written when it is")
	level.extra_large = true
	assert_true(LevelData.from_dict(level.to_dict()).extra_large, "saved and loaded")
	assert_true(level.resized(40, 30).extra_large, "resized")


func test_the_built_in_extra_large_levels() -> void:
	assert_true(LevelLibrary.is_extra_large(EXPANSE))
	assert_true(LevelLibrary.is_extra_large("res://levels/frontier.json"))
	assert_false(LevelLibrary.is_extra_large("res://levels/classic.json"))


func test_each_on_own_machine_needs_a_machine_per_player() -> void:
	assert_false(Lobby.each_on_own_machine(), "local play: one machine")
	Lobby.players[1]["peer"] = 2
	assert_true(Lobby.each_on_own_machine())


# --- The camera ----------------------------------------------------------------------

func test_the_camera_centers_on_the_player_in_the_room_below_the_hud() -> void:
	var view := Vector2(1280, 720)
	var arena_size := Vector2(4000, 3000)
	var center := GameCamera.camera_center(Vector2(2000, 1500), arena_size, view, 1.0, 40.0)
	assert_eq(center, Vector2(2000, 1480), "the player is in the middle of the room under the HUD")


func test_the_camera_stops_at_the_levels_edges() -> void:
	var view := Vector2(1280, 720)
	var arena_size := Vector2(4000, 3000)
	var top_left := GameCamera.camera_center(Vector2(10, 10), arena_size, view, 1.0, 40.0)
	assert_eq(top_left, Vector2(640, 320), "the level's corner at the screen's, under the HUD")
	var bottom_right := GameCamera.camera_center(Vector2(3990, 2990), arena_size, view, 1.0, 40.0)
	assert_eq(bottom_right, Vector2(4000 - 640, 3000 - 360))


func test_a_level_narrower_than_the_screen_is_centered_that_way() -> void:
	var center := GameCamera.camera_center(Vector2(100, 1500), Vector2(800, 3000), Vector2(1280, 720), 1.0, 0.0)
	assert_eq(center.x, 400.0)
	assert_eq(center.y, 1500.0, "still follows the other way")


func _start_on(path: String, own_machines: bool) -> Game:
	GameSettings.custom_level_path = path
	var game: Game = GameScene.instantiate()
	add_temp(game)
	if own_machines:
		game.players[1].peer = 2  # (as if on a machine of its own)
	return game


func test_the_camera_follows_this_machines_player() -> void:
	var game := _start_on(EXPANSE, true)
	assert_true(game.camera.follows_players())
	var camera: Camera2D = game.get_node("Camera2D")
	game.camera.fit()
	assert_eq(camera.zoom, Vector2.ONE, "full size")
	var mine := game.players[0]
	mine.position = Vector2(1300, 1000)  # (well inside the level)
	game.camera._process(0.016)
	var expected := GameCamera.camera_center(mine.position, game._arena.get_pixel_size(),
		game.get_viewport_rect().size, 1.0, game._hud_top())
	assert_eq(camera.position, expected)


func test_once_they_are_out_it_follows_a_survivor() -> void:
	var game := _start_on(EXPANSE, true)
	game.camera.fit()
	game.players[0].is_alive = false
	game.camera._process(0.016)
	assert_eq(game.camera.followed, game.players[1])


func test_a_shared_screen_shows_the_whole_level() -> void:
	var game := _start_on(EXPANSE, false)
	assert_false(game.camera.follows_players(), "two players on one machine")
	var camera: Camera2D = game.get_node("Camera2D")
	assert_true(camera.zoom.x < 1.0, "zoomed out to fit, like any big level")


func test_a_normal_level_never_follows() -> void:
	var game := _start_on("res://levels/classic.json", true)
	assert_false(game.camera.follows_players())


# --- The radar ---------------------------------------------------------------------

func _weight_of(type: Powerup.Type) -> float:
	for entry: Dictionary in Powerup.power_weights():
		if entry["type"] == type:
			return entry["weight"]
	return -1.0


func test_the_radar_only_drops_on_extra_large_levels() -> void:
	GameSettings.radar_built_in_extra_large = false  # (else nobody needs one there)
	GameSettings.powerup_radar_weight = 10
	Powerup.on_extra_large_level = false
	assert_eq(_weight_of(Powerup.Type.RADAR), 0.0)
	Powerup.on_extra_large_level = true
	assert_eq(_weight_of(Powerup.Type.RADAR), 10.0)
	Powerup.on_extra_large_level = false
	GameSettings.radar_only_extra_large = false
	assert_eq(_weight_of(Powerup.Type.RADAR), 10.0, "anywhere, with the setting off")


func test_the_arena_knows_its_level_is_extra_large() -> void:
	var level := level_from_rows(["#####", "#...#", "#####"])
	level.extra_large = true
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	assert_true(Powerup.on_extra_large_level)


func test_the_powerups_still_add_up_to_100() -> void:
	var total := 0
	for key: String in SettingsCatalog.linked_groups(SettingsCatalog.MATCH)["powerups"]:
		total += int(GameSettings.get(key))
	assert_eq(total, 100)
	assert_has(SettingsCatalog.linked_groups(SettingsCatalog.MATCH)["powerups"], "powerup_radar_weight")


func _player_in(arena: Arena, at: Vector2i, id: int) -> Player:
	var added: Player = PlayerScene.instantiate()
	added.player_id = id
	added.arena = arena
	add_temp(added)
	added.spawn_at(at)
	arena.register_player(added)
	added.apply_starting_stats()
	return added


func test_picking_up_the_radar_and_losing_it() -> void:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#####", "#...#", "#####"]))
	var player := _player_in(arena, Vector2i(1, 1), 1)
	var radar := arena.spawn_powerup(Vector2i(1, 1), Powerup.Type.RADAR)
	radar.apply_effect(player)
	assert_true(player.has_radar)
	assert_true(player.has_working_radar())
	assert_has(player.collected_powerups(), Powerup.Type.RADAR, "dropped when they die")
	player.apply_curse(Player.CurseType.EMP)
	assert_false(player.has_working_radar(), "an EMP switches it off")
	player.lose_powerup(Powerup.Type.RADAR)
	assert_false(player.has_radar)



func _extra_large_arena() -> Arena:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	var level := level_from_rows(["#####", "#...#", "#####"])
	level.extra_large = true
	arena.build(level)
	return arena


func test_on_extra_large_levels_everyone_has_the_radar_for_good() -> void:
	GameSettings.radar_built_in_extra_large = true
	var player := _player_in(_extra_large_arena(), Vector2i(1, 1), 1)
	assert_true(player.has_working_radar(), "from the start")
	assert_false(player.has_radar, "not a picked-up one")
	assert_does_not_have(player.collected_powerups(), Powerup.Type.RADAR, "not dropped when they die")
	player.lose_powerup(Powerup.Type.RADAR)
	assert_true(player.has_working_radar(), "can't be lost")
	player.apply_curse(Player.CurseType.EMP)
	assert_false(player.has_working_radar(), "an EMP still switches it off")
	var radar_weight: float = Powerup.power_weights().filter(func(entry: Dictionary) -> bool:
		return entry["type"] == Powerup.Type.RADAR)[0]["weight"]
	assert_eq(radar_weight, 0.0, "no radar drops: everyone has it")


func test_the_built_in_radar_can_be_switched_off() -> void:
	GameSettings.radar_built_in_extra_large = false
	var player := _player_in(_extra_large_arena(), Vector2i(1, 1), 1)
	assert_false(player.has_working_radar())
	assert_true(Powerup.power_weights().any(func(entry: Dictionary) -> bool:
		return entry["type"] == Powerup.Type.RADAR and entry["weight"] > 0.0), "it drops again")


func test_the_radar_points_to_the_edge_on_the_way_to_them() -> void:
	var room := Rect2(0, 0, 1000, 600)
	assert_eq(RadarHud.edge_point(room, Vector2(2000, 300)), Vector2(1000, 300), "straight right")
	assert_eq(RadarHud.edge_point(room, Vector2(500, -900)), Vector2(500, 0), "straight up")
	var corner := RadarHud.edge_point(room, Vector2(1500, 900))
	assert_true(room.grow(0.01).has_point(corner), "on the edge")


func test_the_radar_shows_only_players_off_the_screen() -> void:
	GameSettings.radar_built_in_extra_large = false  # (one picked up, below)
	var game := _start_on(EXPANSE, true)
	game.camera.fit()
	var radar: RadarHud = game.get_node("RadarHud")
	var mine := game.players[0]
	var other := game.players[1]
	assert_true(radar.arrows().is_empty(), "no radar: nothing")
	mine.has_radar = true
	mine.position = Vector2(1300, 1000)
	other.position = mine.position + Vector2(5000, 0)  # far off the screen
	game.camera._process(0.016)
	var arrows := radar.arrows()
	assert_eq(arrows.size(), 1)
	assert_eq(arrows[0][0], other)
	assert_true((arrows[0][2] as Vector2).x > 0.9, "pointing right")
	other.position = mine.position + Vector2(100, 0)  # on the screen
	assert_true(radar.arrows().is_empty())


# --- Bombs show where their fire will reach ------------------------------------------

func _arena_from(rows: Array[String], extra_large := true) -> Arena:
	var level := level_from_rows(rows)
	level.extra_large = extra_large
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level)
	return arena


func test_a_bombs_fire_is_stopped_like_the_real_thing() -> void:
	var arena := _arena_from(["#########", "#...s...#", "#.......#", "#########"])
	var bomb := arena.place_bomb(Vector2i(2, 1), 3)
	var cells := arena.blast_cells(bomb)
	cells.sort()
	assert_eq(cells, [Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 1), Vector2i(4, 1)],
		"the crate's hit and stops it; walls stop it")
	bomb.pierce = true
	assert_has(arena.blast_cells(bomb), Vector2i(5, 1), "piercing fire goes through")


func test_a_bomb_set_off_by_another_shows_the_sooner_time() -> void:
	GameSettings.bomb_fuse_time = 5.0
	var arena := _arena_from(["#########", "#.......#", "#########"])
	var first := arena.place_bomb(Vector2i(1, 1), 2)
	await wait_seconds(0.3)
	var second := arena.place_bomb(Vector2i(3, 1), 2)  # in the first one's fire
	var left := {}
	for entry: Array in arena.bomb_warnings():
		left[entry[0]] = entry[1]
	assert_almost_eq(left[second], left[first], 0.01, "goes off with the first")
	assert_true(left[first] < 4.9)


func test_a_remote_bomb_keeps_a_faint_warning() -> void:
	var arena := _arena_from(["#######", "#.....#", "#######"])
	var bomb := arena.place_bomb(Vector2i(1, 1), 2, Color.WHITE, -1.0, &"bomb_place", 1, false, true)
	assert_true(bomb.remote)
	assert_eq(arena.bomb_warnings()[0][1], INF)
	assert_eq(BlastWarning.strength(INF, 2.0), BlastWarning.FAINT)


func test_the_warning_grows_as_the_fuse_burns_down() -> void:
	assert_almost_eq(BlastWarning.strength(2.0, 2.0), BlastWarning.FAINT, 0.001, "just placed")
	assert_true(BlastWarning.strength(1.0, 2.0) > BlastWarning.FAINT)
	assert_true(BlastWarning.strength(0.7, 2.0) > BlastWarning.strength(1.5, 2.0))


func test_the_warning_shows_where_the_setting_says() -> void:
	var large := _arena_from(["#######", "#.....#", "#######"], true)
	var normal := _arena_from(["#######", "#.....#", "#######"], false)
	large.place_bomb(Vector2i(1, 1), 2)
	normal.place_bomb(Vector2i(1, 1), 2)
	assert_true(large.blast_warning.is_on(), "extra large levels, by default")
	assert_eq(large.blast_warning.tints().size(), 3)
	assert_false(normal.blast_warning.is_on())
	assert_true(normal.blast_warning.tints().is_empty())
	GameSettings.bomb_blast_warning = GameSettings.BlastWarning.ALWAYS
	assert_true(normal.blast_warning.is_on())
	GameSettings.bomb_blast_warning = GameSettings.BlastWarning.OFF
	assert_false(large.blast_warning.is_on())


# --- The camera follows what's aimed ---------------------------------------------

func test_the_camera_follows_a_crosshair_and_a_laser() -> void:
	var game := _start_on(EXPANSE, true)
	game.camera.fit()
	var mine := game.players[0]
	assert_eq(GameCamera.follow_point(mine)[0], "player")
	mine.items.take(Player.ItemType.TELEPORT)
	mine.items.interact()
	mine.items.aim = mine.position + Vector2(900, 0)
	assert_eq(GameCamera.follow_point(mine), ["aim", mine.items.aim])
	mine.items.cancel_aim()
	mine.items.held = Player.ItemType.NONE
	mine.items.take(Player.ItemType.LASER)
	mine.items.interact()
	assert_eq(GameCamera.follow_point(mine)[0], "laser")


func test_the_camera_goes_back_once_an_orbital_strike_is_called() -> void:
	var game := _start_on(EXPANSE, true)
	var mine := game.players[0]
	mine.items.take(Player.ItemType.ORBITAL)
	mine.items.interact()
	mine.items.aim = mine.position + Vector2(900, 0)
	assert_eq(GameCamera.follow_point(mine)[0], "aim")
	mine.items.interact()  # fires
	assert_eq(GameCamera.follow_point(mine), ["player", mine.position], "straight back to the player")
