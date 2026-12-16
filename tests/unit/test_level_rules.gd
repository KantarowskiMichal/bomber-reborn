extends TestCase
## Levels with their own match rules (LevelData.settings): saved with the
## level, played by in a match unless the match setup turns them off, and
## never saved over the players' own settings.

const GameScene := preload("res://game/game.tscn")
const MatchSetupScene := preload("res://ui/match_setup/match_setup.tscn")
const TMP_LEVEL := "user://test_tmp_level_rules.json"
const TMP_SETTINGS := "user://test_tmp_level_rules.cfg"


func after_each() -> void:
	GameSettings.clear_level_rules()
	for path in [TMP_LEVEL, TMP_SETTINGS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	super.after_each()


## A copy of the classic level with these rules, saved to TMP_LEVEL.
func _save_level_with(rules: Dictionary) -> void:
	var level := LevelData.load_file("res://levels/classic.json")
	level.settings = LevelData.level_settings(rules)
	assert_eq(level.save_file(TMP_LEVEL), OK)


# --- The level file -----------------------------------------------------------------

func test_rules_are_saved_with_the_level() -> void:
	_save_level_with({ "starting_has_kick": true, "player_speed": 6.0 })
	var level := LevelData.load_file(TMP_LEVEL)
	assert_eq(level.settings, { "starting_has_kick": true, "player_speed": 6.0 })
	assert_eq(level.resized(10, 10).settings, level.settings, "kept when resized")


func test_a_level_without_rules_has_no_settings_entry() -> void:
	var level := LevelData.load_file("res://levels/classic.json")
	assert_true(level.settings.is_empty())
	assert_false(level.to_dict().has("settings"))


func test_only_match_rules_of_the_right_type_are_kept() -> void:
	var rules := LevelData.level_settings({
		"starting_max_bombs": 3.0,       # JSON number: an int setting gets an int
		"master_volume": 0,              # a player's own setting, not a match rule
		"no_such_setting": 1,
		"starting_has_kick": "yes",      # wrong type
		"player_speed": 5,               # an int for a float setting is fine
	})
	assert_eq(rules, { "starting_max_bombs": 3, "player_speed": 5.0 })
	assert_eq(typeof(rules["starting_max_bombs"]), TYPE_INT)


# --- GameSettings -------------------------------------------------------------------

func test_rules_apply_and_the_players_own_come_back() -> void:
	GameSettings.starting_max_bombs = 2
	GameSettings.apply_level_rules({ "starting_max_bombs": 6 })
	assert_eq(GameSettings.starting_max_bombs, 6)
	assert_eq(GameSettings.level_rule_keys(), ["starting_max_bombs"])
	GameSettings.clear_level_rules()
	assert_eq(GameSettings.starting_max_bombs, 2)
	assert_true(GameSettings.level_rule_keys().is_empty())


func test_the_next_levels_rules_replace_the_last_ones() -> void:
	GameSettings.starting_max_bombs = 2
	GameSettings.apply_level_rules({ "starting_max_bombs": 6 })
	GameSettings.apply_level_rules({ "starting_bomb_range": 4 })
	assert_eq(GameSettings.starting_max_bombs, 2, "the last level's rule is off again")
	assert_eq(GameSettings.starting_bomb_range, 4)


func test_level_rules_are_never_saved() -> void:
	GameSettings.starting_max_bombs = 2
	GameSettings.apply_level_rules({ "starting_max_bombs": 6 })
	assert_eq(GameSettings.save_settings(TMP_SETTINGS), OK)
	var cfg := ConfigFile.new()
	cfg.load(TMP_SETTINGS)
	assert_eq(cfg.get_value(GameSettings.SECTION, "starting_max_bombs"), 2, "the player's own value")


# --- Playing ------------------------------------------------------------------------

func _start_match(level_rules_on: bool) -> Game:
	GameSettings.match_level_rules = level_rules_on
	MatchState.start([TMP_LEVEL] as Array[String], 3, false)
	return add_temp(GameScene.instantiate())


func test_a_match_plays_by_the_levels_rules() -> void:
	GameSettings.starting_max_bombs = 1
	_save_level_with({ "starting_max_bombs": 4 })
	var game := _start_match(true)
	assert_eq(GameSettings.starting_max_bombs, 4)
	assert_eq(game.players[0].max_bombs, 4, "players start by them")
	assert_eq(game._round_data_for_clients(game._party())["settings"]["starting_max_bombs"], 4,
		"and online, clients get them with the round")
	game.free()
	assert_eq(GameSettings.starting_max_bombs, 1, "the player's own once the round is over")


func test_level_rules_turned_off_in_the_match_setup() -> void:
	GameSettings.starting_max_bombs = 1
	_save_level_with({ "starting_max_bombs": 4 })
	var game := _start_match(false)
	assert_eq(GameSettings.starting_max_bombs, 1, "the Match Settings instead")
	assert_eq(game.players[0].max_bombs, 1)


# --- The match setup ----------------------------------------------------------------

func test_the_match_setup_marks_levels_with_their_own_rules() -> void:
	_save_level_with({ "starting_has_kick": true })
	var setup: Control = add_temp(MatchSetupScene.instantiate())
	setup._add_level_group("Test", [{ "name": "Gimmick", "path": TMP_LEVEL }])
	# Only this one (some built-in levels bring rules too).
	for path: String in setup._checks:
		setup._checks[path].button_pressed = path == TMP_LEVEL
	var check: CheckBox = setup._checks[TMP_LEVEL]
	assert_true(check.text.begins_with("Gimmick") and check.text.contains("own rules"), check.text)
	assert_true(check.tooltip_text.contains("Everyone starts with kick: on"), check.tooltip_text)
	assert_true(setup._summary.text.contains("brings its own rules"), setup._summary.text)
	assert_false(setup._level_rules_check.disabled)
	setup._level_rules_check.button_pressed = false
	assert_true(check.text.contains("(off)"), check.text)
	assert_true(setup._summary.text.contains("Match Settings"), setup._summary.text)
	var classic: CheckBox = setup._checks["res://levels/classic.json"]
	assert_eq(classic.text, "Classic", "levels without rules aren't marked")
