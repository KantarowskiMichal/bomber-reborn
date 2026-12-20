class_name RoundResult
extends CanvasLayer
## Overlay shown when a round ends.
##
## - Match round over: winner or draw, scores, and "Press any button to
##   continue" - any key, mouse button or controller button - with an
##   auto-advance countdown. Input is ignored for CONTINUE_DELAY first, so
##   players still mashing buttons as the round ends don't skip the results.
##   Online only the room's owner moves the match on (continue_allowed): the
##   others don't get the prompt, and wait for it (or the countdown).
## - Match over: match winner(s), final scores, "Back to Menu".
## - Quick game over: winner or draw; Space / A plays again
##   (restart_requested), Esc / Start opens the menu (pause_requested). The
##   game stays frozen behind it, so these are handled here, not by the Game.
## On a phone or tablet the hints say to tap (a tap continues, or plays
## again); the touch controls' pause button is Esc there.

signal continue_requested
signal menu_requested
signal restart_requested
signal pause_requested

## The level editor's playtest: the quick result says the menu goes back
## to the editor too.
var show_editor_hint := false

## Seconds after a match round's result shows before a button press continues.
const CONTINUE_DELAY := 0.75
## How fast the "press any button" prompt pulses (cycles per second).
const PROMPT_PULSE_RATE := 1.2

@onready var _heading: Label = %Heading
@onready var _winner_label: Label = %WinnerLabel
@onready var _scores_box: VBoxContainer = %Scores
@onready var _scores_section: Control = %ScoresSection
@onready var _menu_button: Button = %MenuButton
@onready var _hint: Label = %Hint
@onready var _countdown: Timer = %Countdown

## Waiting for any button to continue to the next round.
var _waiting_to_continue := false
## When (Time.get_ticks_msec) a button press starts to count.
var _continue_from_msec := 0
## Showing a single round's result (Space plays again).
var _quick := false
## Whether keys count now (not while the pause menu or another overlay is
## over it - the auto-continue countdown waits too). Set by the Game.
var keys_allowed := func() -> bool: return true
## Whether this machine can move the match on (online: only the room's
## owner can). Set by the Game.
var continue_allowed := func() -> bool: return true


func _ready() -> void:
	hide()
	_menu_button.pressed.connect(menu_requested.emit)
	_countdown.timeout.connect(_on_continue_pressed)


func _process(_delta: float) -> void:
	_countdown.paused = not keys_allowed.call()
	if not _waiting_to_continue:
		return
	var ready: bool = is_accepting_continue() and continue_allowed.call()
	_hint.visible = ready
	if ready:
		var seconds := "  (%d)" % ceili(_countdown.time_left) if not _countdown.is_stopped() else ""
		_hint.text = (tr("Tap to continue%s") if Platform.is_mobile() \
			else tr("Press any button to continue%s   ·   Esc / Start: menu")) % seconds
		var t := Time.get_ticks_msec() / 1000.0
		_hint.modulate.a = 0.65 + 0.35 * sin(t * TAU * PROMPT_PULSE_RATE)


func _input(event: InputEvent) -> void:
	if not visible or not keys_allowed.call():
		return
	# Esc / Start opens the menu (e.g. the host going back to the lobby
	# between rounds); any other button continues.
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif is_accepting_continue() and continue_allowed.call() and _is_button_press(event):
		get_viewport().set_input_as_handled()
		_on_continue_pressed()
	elif _quick and Platform.is_mobile() and event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()  # a tap plays again
		restart_requested.emit()


# Unhandled: a pause menu button pressed with Space / A isn't a restart.
func _unhandled_input(event: InputEvent) -> void:
	if visible and _quick and keys_allowed.call() and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		restart_requested.emit()


## The match-over button's text ("Back to Menu", online "Back to Lobby").
func set_menu_button_text(text: String) -> void:
	_menu_button.text = text


## Online, on a client at the end of a match: the host decides when
## everyone goes back to the lobby - shown instead of the button.
func show_waiting_for_host(note: String) -> void:
	_menu_button.hide()
	_hint.text = note
	_hint.modulate.a = 1.0
	_hint.show()


## True once the next round can be started with a button press.
func is_accepting_continue() -> bool:
	return _waiting_to_continue and Time.get_ticks_msec() >= _continue_from_msec


## A key, mouse button or controller button being pressed (not released,
## not a key repeat, not stick or mouse movement).
static func _is_button_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	return (event is InputEventJoypadButton or event is InputEventMouseButton) and event.pressed


## Result of a match round. winners = round winner(s) (several = draw),
## scorers = who got a point, match_winners = who took the match (empty if it
## goes on). auto_continue_seconds > 0 starts a countdown.
func show_match_result(winners: Array[Player], scorers: Array[Player],
		match_winners: Array[Player], players: Array[Player],
		auto_continue_seconds: float = 0.0) -> void:
	var is_match_over := not match_winners.is_empty()
	_quick = false
	_heading.text = "MATCH OVER" if is_match_over else "ROUND OVER"
	if is_match_over:
		if match_winners.size() == 1:
			_set_winner_text(tr("%s wins the match!") % match_winners[0].get_display_name(),
					match_winners[0].player_color)
		else:
			_set_winner_text(tr("%s share the match!") % _names(match_winners), Color.WHITE)
	elif winners.size() == 1:
		_set_winner_text(tr("%s wins the round!") % winners[0].get_display_name(), winners[0].player_color)
	else:
		var points := tr("+1 point each") if not scorers.is_empty() else tr("no points awarded")
		_set_winner_text(tr("Draw: %s  -  %s") % [_names(winners), points], Color.WHITE)

	_fill_scores(players)
	_scores_section.show()
	_menu_button.visible = is_match_over
	_hint.hide()
	_hint.modulate.a = 1.0
	if not is_match_over:
		_waiting_to_continue = true
		_continue_from_msec = Time.get_ticks_msec() + int(CONTINUE_DELAY * 1000.0)
		if auto_continue_seconds > 0.0:
			_countdown.start(auto_continue_seconds)
	show()
	if is_match_over:
		_menu_button.grab_focus()


## Result of a single Quick Game round (several winners = draw).
func show_quick_result(winners: Array[Player]) -> void:
	_quick = true
	_heading.text = "GAME OVER"
	if winners.size() == 1:
		_set_winner_text(tr("%s wins!") % winners[0].get_display_name(), winners[0].player_color)
	elif winners.is_empty():
		_set_winner_text("Draw!", Color.WHITE)
	else:
		_set_winner_text(tr("Draw: %s!") % _names(winners), Color.WHITE)
	_scores_section.hide()
	_menu_button.hide()
	if Platform.is_mobile():
		_hint.text = "Tap to play again"
	else:
		_hint.text = "Press Space or A to play again   ·   Esc or Start for menu (back to the editor)" if show_editor_hint \
			else "Press Space or A to play again   ·   Esc or Start for menu"
	_hint.modulate.a = 1.0
	_hint.show()
	show()


## "Green & Blue", "Green, Blue & Red"
static func _names(group: Array[Player]) -> String:
	var names: Array[String] = []
	for player in group:
		names.append(player.get_display_name())
	if names.size() <= 1:
		return "".join(names)
	return TranslationServer.translate("%s & %s") % [", ".join(names.slice(0, -1)), names[-1]]


func _set_winner_text(text: String, color: Color) -> void:
	_winner_label.text = text
	_winner_label.add_theme_color_override("font_color", color.lightened(0.2))


func _fill_scores(players: Array[Player]) -> void:
	for child in _scores_box.get_children():
		child.queue_free()
	for player in players:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = player.get_display_name()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_color_override("font_color", player.player_color.lightened(0.15))
		var score_label := Label.new()
		score_label.text = "%d / %d" % [MatchState.get_score(player.get_player_id()), MatchState.wins_needed]
		row.add_child(name_label)
		row.add_child(score_label)
		_scores_box.add_child(row)


## Moves on now (online: another machine pressed a button).
func continue_now() -> void:
	_on_continue_pressed()


func _on_continue_pressed() -> void:
	if not _waiting_to_continue:
		return
	_waiting_to_continue = false
	_countdown.stop()
	if Game.is_watched(self):
		Audio.play_ui(&"ui_confirm")
	continue_requested.emit()
