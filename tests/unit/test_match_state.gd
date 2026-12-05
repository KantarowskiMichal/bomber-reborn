extends TestCase

const MatchStateScript := preload("res://autoload/match_state.gd")

var state: Node


func before_each() -> void:
	# A fresh instance, so tests don't touch the real MatchState autoload.
	state = add_temp(MatchStateScript.new())


func _levels(paths: Array) -> Array[String]:
	var typed: Array[String] = []
	typed.assign(paths)
	return typed


func test_inactive_by_default() -> void:
	assert_false(state.active)
	assert_eq(state.current_level_path(), "")


func test_start_initializes_match() -> void:
	state.scores[1] = 3
	state.start(_levels(["a", "b"]), 3, false)
	assert_true(state.active)
	assert_eq(state.levels, _levels(["a", "b"]))
	assert_eq(state.current_index, 0)
	assert_eq(state.current_level_path(), "a")
	assert_eq(state.wins_needed, 3)
	assert_eq(state.get_score(1), 0, "scores reset")


func test_start_copies_level_list() -> void:
	var levels := _levels(["a", "b"])
	state.start(levels, 3, false)
	levels.append("c")
	assert_eq(state.levels.size(), 2)


func test_record_round_win_reports_match_winner() -> void:
	state.start(_levels(["a"]), 2, false)
	assert_false(state.record_round_win(1))
	assert_false(state.record_round_win(2))
	assert_true(state.record_round_win(1))
	assert_eq(state.get_score(1), 2)
	assert_eq(state.get_score(2), 1)


func test_advance_level_wraps_around() -> void:
	state.start(_levels(["a", "b", "c"]), 5, false)
	state.advance_level()
	assert_eq(state.current_level_path(), "b")
	state.advance_level()
	state.advance_level()
	assert_eq(state.current_index, 0)
	assert_eq(state.current_level_path(), "a")


func test_shuffle_keeps_the_same_levels() -> void:
	var levels := _levels(["a", "b", "c", "d", "e"])
	state.start(levels, 5, true)
	assert_eq(state.levels.size(), 5)
	for path in levels:
		assert_has(state.levels, path)
	for i in range(5):
		state.advance_level()
	assert_eq(state.levels.size(), 5, "re-shuffle on wrap keeps every level")


func test_end_clears_match_but_remembers_options() -> void:
	state.start(_levels(["a"]), 7, true)
	state.record_round_win(1)
	state.end()
	assert_false(state.active)
	assert_eq(state.get_score(1), 0)
	assert_eq(state.wins_needed, 7)
	assert_true(state.shuffle)


# --- Scores follow the players -----------------------------------------------------------

func test_scores_follow_colors_when_the_party_changes() -> void:
	state.start(_levels(["a"]), 5, false)
	state.use_roster([4, 2, 7])  # player 1 is model 4, player 2 model 2, player 3 model 7
	state.record_round_win(2)
	state.record_round_win(3)
	state.record_round_win(3)
	state.use_roster([4, 7])  # model 2's machine left: model 7 is now player 2
	assert_eq(state.get_score(1), 0)
	assert_eq(state.get_score(2), 2, "model 7 kept their two wins")
	assert_eq(state.scores.size(), 1, "the one who left took their win with them")


func test_same_players_keep_their_scores() -> void:
	state.start(_levels(["a"]), 5, false)
	state.use_roster([0, 1])
	state.record_round_win(1)
	state.use_roster([0, 1])
	assert_eq(state.get_score(1), 1)
