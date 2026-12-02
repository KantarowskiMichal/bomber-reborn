class_name ScoreHud
extends CanvasLayer
## Top bar shown during a match: each player's round wins and the current level.

@onready var _p1_label: Label = %P1Label
@onready var _p2_label: Label = %P2Label
@onready var _level_label: Label = %LevelLabel


func refresh(players: Array[Player]) -> void:
	var labels := { 1: _p1_label, 2: _p2_label }
	for player in players:
		var label: Label = labels.get(player.get_player_id())
		if label:
			label.text = "%s   %d / %d" % [
				player.get_color_name(),
				MatchState.get_score(player.get_player_id()),
				MatchState.wins_needed,
			]
			label.add_theme_color_override("font_color", player.player_color.lightened(0.15))

	_level_label.text = "%s   ·   level %d of %d" % [
		LevelLibrary.display_name(MatchState.current_level_path()),
		MatchState.current_index + 1,
		MatchState.levels.size(),
	]
