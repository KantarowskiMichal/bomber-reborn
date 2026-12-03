class_name RoundResult
extends CanvasLayer
## Overlay shown when a round ends.
##
## - Match round over: winner or draw, scores, "Continue" with an
##   auto-advance countdown.
## - Match over: match winner(s), final scores, "Back to Menu".
## - Quick game over: winner or draw and a "press Space to play again" hint
##   (the Game handles the restart key).

signal continue_requested
signal menu_requested

@onready var _heading: Label = %Heading
@onready var _winner_label: Label = %WinnerLabel
@onready var _scores_box: VBoxContainer = %Scores
@onready var _scores_section: Control = %ScoresSection
@onready var _continue_button: Button = %ContinueButton
@onready var _menu_button: Button = %MenuButton
@onready var _hint: Label = %Hint
@onready var _countdown: Timer = %Countdown


func _ready() -> void:
	hide()
	_continue_button.pressed.connect(_on_continue_pressed)
	_menu_button.pressed.connect(menu_requested.emit)
	_countdown.timeout.connect(_on_continue_pressed)


func _process(_delta: float) -> void:
	if not _countdown.is_stopped():
		_continue_button.text = "Continue  (%d)" % ceili(_countdown.time_left)


## Result of a match round. winners = round winner(s) (several = draw),
## scorers = who got a point, match_winners = who took the match (empty if it
## goes on). auto_continue_seconds > 0 starts a countdown.
func show_match_result(winners: Array[Player], scorers: Array[Player],
		match_winners: Array[Player], players: Array[Player],
		auto_continue_seconds: float = 0.0) -> void:
	var is_match_over := not match_winners.is_empty()
	_heading.text = "MATCH OVER" if is_match_over else "ROUND OVER"
	if is_match_over:
		if match_winners.size() == 1:
			_set_winner_text("%s Player wins the match!" % match_winners[0].get_color_name(),
					match_winners[0].player_color)
		else:
			_set_winner_text("%s share the match!" % _names(match_winners), Color.WHITE)
	elif winners.size() == 1:
		_set_winner_text("%s Player wins the round!" % winners[0].get_color_name(), winners[0].player_color)
	else:
		var points := "+1 point each" if not scorers.is_empty() else "no points awarded"
		_set_winner_text("Draw: %s  -  %s" % [_names(winners), points], Color.WHITE)

	_fill_scores(players)
	_scores_section.show()
	_continue_button.visible = not is_match_over
	_menu_button.visible = is_match_over
	_hint.hide()
	if not is_match_over and auto_continue_seconds > 0.0:
		_countdown.start(auto_continue_seconds)
	show()


## Result of a single Quick Game round (several winners = draw).
func show_quick_result(winners: Array[Player]) -> void:
	_heading.text = "GAME OVER"
	if winners.size() == 1:
		_set_winner_text("%s Player wins!" % winners[0].get_color_name(), winners[0].player_color)
	elif winners.is_empty():
		_set_winner_text("Draw!", Color.WHITE)
	else:
		_set_winner_text("Draw: %s!" % _names(winners), Color.WHITE)
	_scores_section.hide()
	_continue_button.hide()
	_menu_button.hide()
	_hint.text = "Press Space to play again   ·   Esc for menu"
	_hint.show()
	show()


## "Green & Blue", "Green, Blue & Red"
static func _names(group: Array[Player]) -> String:
	var names: Array[String] = []
	for player in group:
		names.append(player.get_color_name())
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " & " + names[-1]


func _set_winner_text(text: String, color: Color) -> void:
	_winner_label.text = text
	_winner_label.add_theme_color_override("font_color", color.lightened(0.2))


func _fill_scores(players: Array[Player]) -> void:
	for child in _scores_box.get_children():
		child.queue_free()
	for player in players:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = player.get_color_name()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_color_override("font_color", player.player_color.lightened(0.15))
		var score_label := Label.new()
		score_label.text = "%d / %d" % [MatchState.get_score(player.get_player_id()), MatchState.wins_needed]
		row.add_child(name_label)
		row.add_child(score_label)
		_scores_box.add_child(row)


func _on_continue_pressed() -> void:
	_countdown.stop()
	continue_requested.emit()
