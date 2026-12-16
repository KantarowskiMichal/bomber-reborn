class_name ScoreHud
extends CanvasLayer
## Top bar shown during a match: each player's round wins and the current level.
## One label per player is created on the first refresh.

## Font size of the score labels, smaller when many players share the bar.
const FONT_SIZE_FEW := 20
const FONT_SIZE_MANY := 16

@onready var _scores_box: HBoxContainer = %Scores
@onready var _level_label: Label = %LevelLabel


func refresh(players: Array[Player]) -> void:
	if _scores_box.get_child_count() != players.size():
		_build_labels(players)
	for i in players.size():
		var player := players[i]
		var label: Label = _scores_box.get_child(i)
		label.text = "%s  %d/%d" % [
			player.get_display_name(),
			MatchState.get_score(player.get_player_id()),
			MatchState.wins_needed,
		]
		label.add_theme_color_override("font_color", player.player_color.lightened(0.15))

	_level_label.text = tr("%s   ·   level %d of %d") % [
		LevelLibrary.display_name(MatchState.current_level_path()),
		MatchState.current_index + 1,
		MatchState.levels.size(),
	]


func _build_labels(players: Array[Player]) -> void:
	for child in _scores_box.get_children():
		_scores_box.remove_child(child)
		child.queue_free()
	var font_size := FONT_SIZE_FEW if players.size() <= 4 else FONT_SIZE_MANY
	for player in players:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", font_size)
		_scores_box.add_child(label)
