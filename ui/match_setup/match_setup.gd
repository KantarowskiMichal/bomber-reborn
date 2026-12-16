extends Control
## Match setup: tick the levels to play, choose how the match is scored, then
## start it. Reached from the Players screen (Local Play), or by the host of
## an online party - the match is then for the whole party.
##
## Only levels with room for everyone (enough spawn points) are listed -
## and extra large levels only when every player has a machine of their own.
## Levels come in groups (built-in, the player's own). The "All levels" box
## and each group's box tick or untick everything under them, and show
## whether all of it is ticked. The picks, the win target and the order are
## remembered (GameSettings.match_*) for next time.
##
## Levels that bring their own rules (LevelData.settings - gimmick levels)
## are marked, with their rules in the tooltip. "Levels' own rules" off
## plays every level by the Match Settings instead.

## Marks a level with its own rules in the list.
const RULES_MARK := "  ★ own rules"
const RULES_MARK_OFF := "  ☆ own rules (off)"

## Level path -> its CheckBox.
var _checks: Dictionary = {}
## Level path -> its own rules, for the levels that have some.
var _level_rules: Dictionary = {}
## Level path -> its name (without the mark).
var _names: Dictionary = {}
## Group box -> the paths under it.
var _groups: Dictionary = {}
var _all_check: CheckBox
## Levels left out for having too few spawn points.
var _hidden_count := 0
## Extra large levels left out: some players share a screen.
var _hidden_large := 0

@onready var _level_list: VBoxContainer = %LevelList
@onready var _shuffle_check: CheckButton = %ShuffleCheck
@onready var _level_rules_check: CheckButton = %LevelRulesCheck
@onready var _wins_spin: SpinBox = %WinsSpin
@onready var _summary: Label = %Summary
@onready var _players: Label = %Players
@onready var _start_button: Button = %StartButton
@onready var _back_button: Button = %BackButton
@onready var _match_settings_button: Button = %MatchSettingsButton


func _ready() -> void:
	_wins_spin.value = GameSettings.match_wins
	_shuffle_check.button_pressed = GameSettings.match_shuffle
	_level_rules_check.button_pressed = GameSettings.match_level_rules

	_all_check = _make_box("All levels", true)
	_all_check.toggled.connect(func(on: bool) -> void: _set_checked(_checks.keys(), on))
	_level_list.add_child(_all_check)
	_add_level_group("Built-in levels", _with_room(LevelLibrary.PRESETS))
	_add_level_group("My levels", _with_room(LevelLibrary.list_user_levels()))
	if _hidden_count > 0:
		var note := Label.new()
		note.theme_type_variation = &"MutedLabel"
		note.text = tr_n("%d level hidden - room for fewer than %d players.",
			"%d levels hidden - room for fewer than %d players.", _hidden_count) % [_hidden_count, Lobby.player_count()]
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_level_list.add_child(note)
	if _hidden_large > 0:
		var note := Label.new()
		note.theme_type_variation = &"MutedLabel"
		note.text = tr_n("%d extra large level hidden - only played when every player has a machine of their own.",
			"%d extra large levels hidden - only played when every player has a machine of their own.",
			_hidden_large) % _hidden_large
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_level_list.add_child(note)
	_select_saved_levels()

	_wins_spin.value_changed.connect(func(_value: float) -> void: _refresh())
	_shuffle_check.toggled.connect(func(_on: bool) -> void: _refresh())
	_level_rules_check.toggled.connect(func(_on: bool) -> void: _refresh())
	_start_button.pressed.connect(_on_start_pressed)
	_back_button.pressed.connect(_go_back)
	_match_settings_button.pressed.connect(_on_match_settings_pressed)
	Lobby.changed.connect(_refresh)  # online: someone may leave the party
	Net.party_changed.connect(_refresh)
	if Net.is_online():
		_back_button.text = "Back to Lobby"  # (open to new machines again)
	_restore_draft(SceneRouter.take_match_setup_draft())
	_refresh()
	if not _start_button.disabled:
		_start_button.grab_focus()
	else:
		_all_check.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


## Back to the players (or, hosting online, the party screen - open to new
## machines again).
func _go_back() -> void:
	_remember()
	Net.lock(false)
	Audio.play_ui(&"ui_back")
	SceneRouter.goto_lobby()


func _make_box(text: String, header: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	if header:
		box.add_theme_font_size_override("font_size", 18)
	return box


## The entries whose level fits every player (counts the others) - and,
## extra large ones, only when every player has a machine of their own
## (counted apart).
func _with_room(entries: Array) -> Array:
	var players := Lobby.player_count()
	var fitting := entries.filter(func(entry: Dictionary) -> bool:
		return LevelLibrary.player_capacity(entry["path"]) >= players)
	_hidden_count += entries.size() - fitting.size()
	if not Lobby.each_on_own_machine():
		var small := fitting.filter(func(entry: Dictionary) -> bool:
			return not LevelLibrary.is_extra_large(entry["path"]))
		_hidden_large += fitting.size() - small.size()
		fitting = small
	return fitting


## A group's box, then its levels (indented). Groups without levels show a
## note instead.
func _add_level_group(title: String, entries: Array) -> void:
	var group_box := _make_box("%s  (%d)" % [tr(title), entries.size()], true)
	group_box.disabled = entries.is_empty()
	_level_list.add_child(group_box)
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 28)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	indent.add_child(list)
	_level_list.add_child(indent)
	if entries.is_empty():
		var note := Label.new()
		note.theme_type_variation = &"MutedLabel"
		note.text = "None yet - build some under Levels."
		list.add_child(note)

	var paths: Array[String] = []
	for entry: Dictionary in entries:
		var check := _make_box(tr(entry["name"]), false)
		_names[entry["path"]] = tr(entry["name"])  # (a built-in level's name: in the game's language)
		var rules := LevelLibrary.level_rules(entry["path"])
		if not rules.is_empty():
			_level_rules[entry["path"]] = rules
			var lines: Array[String] = [tr("This level brings its own rules:")]
			for key: String in rules:
				lines.append("  " + SettingsCatalog.describe(key, rules[key]))
			check.tooltip_text = "\n".join(lines)
		check.toggled.connect(func(_on: bool) -> void: _refresh())
		list.add_child(check)
		_checks[entry["path"]] = check
		paths.append(entry["path"])
	_groups[group_box] = paths
	group_box.toggled.connect(func(on: bool) -> void: _set_checked(paths, on))


func _set_checked(paths: Array, on: bool) -> void:
	for path: String in paths:
		_checks[path].set_pressed_no_signal(on)
	_refresh()


## The levels picked last time (that still exist), or all the built-in ones.
func _select_saved_levels() -> void:
	var saved: Array = GameSettings.match_levels
	var any := saved.any(func(path: Variant) -> bool: return _checks.has(path))
	for path: String in _checks:
		var built_in := not LevelLibrary.is_user_level(path)
		_checks[path].set_pressed_no_signal(path in saved if any else built_in)


func get_selected_paths() -> Array[String]:
	var paths: Array[String] = []
	for path: String in _checks:
		if _checks[path].button_pressed:
			paths.append(path)
	return paths


## The group boxes, the summary, who plays and whether the match can start.
func _refresh() -> void:
	if not is_inside_tree():
		return
	for group_box: CheckBox in _groups:
		var paths: Array = _groups[group_box]
		group_box.set_pressed_no_signal(not paths.is_empty() and paths.all(
			func(path: String) -> bool: return _checks[path].button_pressed))
	var selected := get_selected_paths()
	_all_check.set_pressed_no_signal(selected.size() == _checks.size())
	var own_rules := _level_rules_check.button_pressed
	for path: String in _level_rules:
		_checks[path].text = _names[path] + tr(RULES_MARK if own_rules else RULES_MARK_OFF)
	_level_rules_check.disabled = _level_rules.is_empty()

	var wins := int(_wins_spin.value)
	var order := tr("shuffled") if _shuffle_check.button_pressed else tr("in order")
	_summary.text = " ".join([
		tr_n("First to %d round win takes the match.", "First to %d round wins takes the match.", wins) % wins,
		tr("%s, %s, repeating until then.") % [tr_n("%d level", "%d levels", selected.size()) % selected.size(), order],
		tr("Draws give each drawn player a point.") if GameSettings.draw_awards_points else tr("Draws give no points.")])
	var with_rules := selected.filter(func(path: String) -> bool: return _level_rules.has(path)).size()
	if with_rules > 0:
		var counted := tr_n("%d level brings its own rules", "%d levels bring their own rules", with_rules) % with_rules
		_summary.text += " %s%s." % [counted, "" if own_rules else tr(" - off: all played by the Match Settings")]

	var names: Array[String] = []
	for i in Lobby.player_count():
		names.append(Lobby.display_name(i))
	_players.text = ", ".join(names)
	if Net.is_online():
		var machines := Net.machines().size()
		_players.text += "\n(%s)" % (tr_n("%d machine", "%d machines", machines) % machines)

	var everyone_ready := not Net.is_online() or Net.all_ready()
	if selected.is_empty():
		_start_button.text = "Pick a level"
	elif not Lobby.can_start():
		_start_button.text = tr("Needs %d players") % Lobby.MIN_PLAYERS
	elif not everyone_ready:
		_start_button.text = "Not everyone is ready"
	else:
		_start_button.text = tr_n("Start Match  (%d level)", "Start Match  (%d levels)", selected.size()) % selected.size()
	_start_button.disabled = selected.is_empty() or not Lobby.can_start() or not everyone_ready


## The picks, for next time.
func _remember() -> void:
	GameSettings.match_levels = get_selected_paths()
	GameSettings.match_wins = int(_wins_spin.value)
	GameSettings.match_shuffle = _shuffle_check.button_pressed
	GameSettings.match_level_rules = _level_rules_check.button_pressed
	GameSettings.save_settings()


## Opens the match rules; this screen is kept as it is for when we're back.
func _on_match_settings_pressed() -> void:
	_remember()
	SceneRouter.goto_match_settings(SceneRouter.MATCH_SETUP, {
		"paths": get_selected_paths(), "wins": int(_wins_spin.value), "shuffle": _shuffle_check.button_pressed,
		"level_rules": _level_rules_check.button_pressed,
	})


func _restore_draft(draft: Dictionary) -> void:
	if draft.is_empty():
		return
	_wins_spin.value = draft["wins"]
	_shuffle_check.button_pressed = draft["shuffle"]
	_level_rules_check.button_pressed = draft.get("level_rules", true)
	for path: String in _checks:
		_checks[path].set_pressed_no_signal(path in draft["paths"])


func _on_start_pressed() -> void:
	var selected := get_selected_paths()
	if selected.is_empty():
		return
	if not Lobby.can_start() or (Net.is_online() and not Net.all_ready()):
		SceneRouter.goto_lobby()
		return
	_remember()
	MatchState.start(selected, int(_wins_spin.value), _shuffle_check.button_pressed)
	SceneRouter.start_match_round()
