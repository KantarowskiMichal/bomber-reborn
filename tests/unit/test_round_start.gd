extends TestCase
## The round a host sends its clients (Game._round_data_for_clients) is kept
## small: one of the game's own levels goes by name, only the settings off
## their defaults go, and it's zstd-packed on the way (NetSession).

const GameScene := preload("res://game/game.tscn")
const BUILT_IN := "res://levels/grand_arena.json"
const TMP_LEVEL := "user://test_tmp_round_start.json"


func after_each() -> void:
	Net._restore_own_match_settings()
	if FileAccess.file_exists(TMP_LEVEL):
		DirAccess.remove_absolute(TMP_LEVEL)
	super.after_each()


func _round_on(level_path: String) -> Dictionary:
	GameSettings.custom_level_path = level_path
	var game: Game = add_temp(GameScene.instantiate())
	return game._round_data_for_clients(game._party())


func test_one_of_the_games_own_levels_goes_by_name() -> void:
	var data := _round_on(BUILT_IN)
	assert_eq(data["level_path"], BUILT_IN)
	assert_false(data.has("level"), "not the level itself")
	assert_eq(Game.round_level(data).to_dict(), LevelData.load_file(BUILT_IN).to_dict(), "the client loads it")


func test_a_custom_level_goes_whole() -> void:
	var level := LevelData.load_file("res://levels/classic.json")
	assert_eq(level.save_file(TMP_LEVEL), OK)
	var data := _round_on(TMP_LEVEL)
	assert_false(data.has("level_path"))
	assert_eq(Game.round_level(data).to_dict(), level.to_dict())


func test_a_level_unlike_the_hosts_isnt_played() -> void:
	var data := _round_on(BUILT_IN)
	data["level_hash"] += 1
	assert_null(Game.round_level(data), "another copy of it")
	assert_null(Game.round_level({ "level_path": TMP_LEVEL, "level_hash": 0 }), "only the game's own go by name")


func test_only_the_settings_off_their_defaults_go() -> void:
	GameSettings.starting_max_bombs = GameSettings.DEFAULTS["starting_max_bombs"] + 2
	assert_eq(_round_on(BUILT_IN)["settings"], { "starting_max_bombs": GameSettings.starting_max_bombs })


func test_a_client_plays_by_the_defaults_but_for_the_settings_sent() -> void:
	GameSettings.starting_max_bombs = 5
	GameSettings.bomb_fuse_time = 9.0
	Net._play_by_host_rules({ "starting_max_bombs": 3 })
	assert_eq(GameSettings.starting_max_bombs, 3)
	assert_eq(GameSettings.bomb_fuse_time, GameSettings.DEFAULTS["bomb_fuse_time"], "not sent: the default")
	Net._restore_own_match_settings()
	assert_eq(GameSettings.starting_max_bombs, 5, "their own after")
	assert_eq(GameSettings.bomb_fuse_time, 9.0)


func test_the_round_is_packed_on_the_way() -> void:
	var data := { "seed": 5, "level": LevelData.load_file("res://levels/airport.json").to_dict() }
	var packed := NetSession._pack_round(data)
	assert_true(packed.size() * 5 < var_to_bytes(data).size(), "%d bytes" % packed.size())
	assert_eq(NetSession._unpack_round(packed), data)
	assert_eq(NetSession._unpack_round(data), {}, "not packed: no round")
	var huge := packed.duplicate()
	huge.encode_u32(0, NetSession.ROUND_MAX_BYTES + 1)
	assert_eq(NetSession._unpack_round(huge), {}, "too big to be one")
