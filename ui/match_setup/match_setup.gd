extends Control
## Match setup: tick the levels to play, choose how the match is scored, then
## start it. Reached from the Players screen (Local Play), or by the host of
## an online party - the match is then for the whole party.
##
## Every level is listed with how many players it has room for and its size.
## Levels the party can't play - room for fewer players than it has, or extra
## large while some players share a screen - can't be ticked; the "Hide
## levels this party can't play" filter (on to start with) leaves them out.
## Above the list: a search by name, filters by player count, size and own
## rules, and the order to list them in. "Clear Filters" shows everything.
##
## Levels come in groups (built-in, the player's own). The "All levels" box
## and each group's box tick or untick every level shown under them, and show
## whether all of those are ticked. Levels hidden by the filters stay as they
## were - the note under the filters says how many of them are ticked. The
## picks, the win target and the order are remembered (GameSettings.match_*)
## for next time; the filters only while away in the Match Settings.
##
## Levels that bring their own rules (LevelData.settings - gimmick levels)
## are marked, with their rules in the tooltip. "Levels' own rules" off
## plays every level by the Match Settings instead.

## Marks a level with its own rules in the list.
const RULES_MARK := "  ★ own rules"
const RULES_MARK_OFF := "  ☆ own rules (off)"

enum RulesFilter { ANY, OWN, STANDARD }
enum Sort { DEFAULT, NAME, PLAYERS, SIZE }

## Level path -> its CheckBox.
var _checks: Dictionary = {}
## Level path -> its row (the box and its details), hidden when filtered out.
var _rows: Dictionary = {}
## Level path -> its details label (players, size).
var _details: Dictionary = {}
## Level path -> LevelLibrary.level_info().
var _info: Dictionary = {}
## Level path -> its own rules, for the levels that have some.
var _level_rules: Dictionary = {}
## Level path -> its name (without the mark).
var _names: Dictionary = {}
## Level path -> its place in its group as listed (for the default order).
var _order: Dictionary = {}
## Group box -> the paths under it.
var _groups: Dictionary = {}
## Group box -> its title (untranslated) and its list of rows.
var _group_titles: Dictionary = {}
var _group_lists: Dictionary = {}
var _all_check: CheckBox
## The player counts in the Players filter, after "Any" (index 0).
var _capacities: Array[int] = []

@onready var _level_list: VBoxContainer = %LevelList
@onready var _search_edit: LineEdit = %SearchEdit
@onready var _clear_filters_button: Button = %ClearFiltersButton
@onready var _players_filter: OptionButton = %PlayersFilter
@onready var _size_filter: OptionButton = %SizeFilter
@onready var _rules_filter: OptionButton = %RulesFilter
@onready var _sort_option: OptionButton = %SortOption
@onready var _playable_check: CheckButton = %PlayableCheck
@onready var _filter_note: Label = %FilterNote
@onready var _shuffle_check: CheckButton = %ShuffleCheck
@onready var _level_rules_check: CheckButton = %LevelRulesCheck
@onready var _wins_spin: SpinBox = %WinsSpin
@onready var _summary: Label = %Summary
@onready var _players: Label = %Players
@onready var _start_button: Button = %StartButton
@onready var _back_button: Button = %BackButton
@onready var _match_settings_button: Button = %MatchSettingsButton


func _ready() -> void:
	_fit_phone()
	_wins_spin.value = GameSettings.match_wins
	_shuffle_check.button_pressed = GameSettings.match_shuffle
	_level_rules_check.button_pressed = GameSettings.match_level_rules

	_all_check = _make_box("All levels", true)
	_all_check.toggled.connect(func(on: bool) -> void: _set_checked(_checks.keys(), on))
	_level_list.add_child(_all_check)
	_add_level_group("Built-in levels", LevelLibrary.PRESETS)
	_add_level_group("My levels", LevelLibrary.list_user_levels())
	_fill_filter_options()
	_playable_check.button_pressed = true
	_select_saved_levels()

	_search_edit.text_changed.connect(func(_text: String) -> void: _refresh())
	_players_filter.item_selected.connect(func(_index: int) -> void: _refresh())
	_size_filter.item_selected.connect(func(_index: int) -> void: _refresh())
	_rules_filter.item_selected.connect(func(_index: int) -> void: _refresh())
	_sort_option.item_selected.connect(func(_index: int) -> void: _sort_rows())
	_playable_check.toggled.connect(func(_on: bool) -> void: _refresh())
	_clear_filters_button.pressed.connect(clear_filters)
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


## On a phone everything's drawn bigger (Platform.ui_scale), so there's less
## room: tighter margins, the list's order picked beside the search, a
## narrower options card - which scrolls, if it's still too tall.
func _fit_phone() -> void:
	if not Platform.is_phone():
		return
	var margin: MarginContainer = $Margin
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	($Margin/Layout as BoxContainer).add_theme_constant_override("separation", 10)
	($Margin/Layout/Columns as BoxContainer).add_theme_constant_override("separation", 12)
	($Margin/Layout/Columns/LevelsCard as Control).custom_minimum_size.x = 0
	_sort_option.reparent(_search_edit.get_parent())
	_sort_option.get_parent().move_child(_sort_option, _search_edit.get_index() + 1)
	var card: PanelContainer = $Margin/Layout/Columns/OptionsCard
	var wins_label: Label = card.get_node("Content/WinsRow/Label")
	wins_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wins_label.custom_minimum_size.x = 140
	card.custom_minimum_size.x = 300
	card.size_flags_vertical = Control.SIZE_FILL
	_summary.custom_minimum_size.x = 250
	_players.custom_minimum_size.x = 250
	var content: Control = card.get_node("Content")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.reparent(scroll, false)
	card.add_child(scroll)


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


## A group's box, then its levels (indented), each with its player count and
## size. Groups without levels show a note instead.
func _add_level_group(title: String, entries: Array) -> void:
	var group_box := _make_box(tr(title), true)
	_level_list.add_child(group_box)
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 28)
	indent.add_theme_constant_override("margin_right", 14)  # (clear of the scroll bar)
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
		var path: String = entry["path"]
		var info := LevelLibrary.level_info(path)
		_info[path] = info
		_names[path] = tr(entry["name"])  # (a built-in level's name: in the game's language)
		_order[path] = paths.size()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var check := _make_box(_names[path], false)
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rules: Dictionary = info["rules"]
		if not rules.is_empty():
			_level_rules[path] = rules
		check.toggled.connect(func(_on: bool) -> void: _refresh())
		var details := Label.new()
		details.theme_type_variation = &"MutedLabel"
		details.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		details.mouse_filter = Control.MOUSE_FILTER_PASS  # (shows the row's tooltip)
		details.text = _details_text(info)
		row.add_child(check)
		row.add_child(details)
		list.add_child(row)
		_checks[path] = check
		_rows[path] = row
		_details[path] = details
		paths.append(path)
	_groups[group_box] = paths
	_group_titles[group_box] = title
	_group_lists[group_box] = list
	group_box.toggled.connect(func(on: bool) -> void: _set_checked(paths, on))
	if is_node_ready():  # (a group added later: the filters know its player counts)
		_fill_filter_options()
		_refresh()


## "4 players · Medium 17×13".
func _details_text(info: Dictionary) -> String:
	if info["capacity"] == 0:
		return tr("Can't be read")
	return "%s · %s %d×%d" % [
		tr_n("%d player", "%d players", info["capacity"]) % info["capacity"],
		tr(LevelLibrary.SIZE_NAMES[info["size"]]), info["width"], info["height"]]


## The filters' choices: player counts as the levels have them.
func _fill_filter_options() -> void:
	var players_was := _players_filter_value()
	var size_was := _size_filter.selected
	var rules_was := _rules_filter.selected
	var sort_was := _sort_option.selected

	_capacities.clear()
	for path: String in _info:
		var capacity: int = _info[path]["capacity"]
		if capacity > 0 and capacity not in _capacities:
			_capacities.append(capacity)
	_capacities.sort()
	_players_filter.clear()
	_players_filter.add_item("Any player count")
	for capacity in _capacities:
		_players_filter.add_item(tr_n("For %d player", "For %d players", capacity) % capacity)
	_set_players_filter(players_was)

	_size_filter.clear()
	_size_filter.add_item("Any size")
	for size_class in LevelLibrary.SIZE_CLASSES:
		_size_filter.add_item(LevelLibrary.SIZE_NAMES[size_class])
	_size_filter.select(maxi(size_was, 0))

	_rules_filter.clear()
	_rules_filter.add_item("Any rules")
	_rules_filter.add_item("Own rules")
	_rules_filter.add_item("Standard rules")
	_rules_filter.select(maxi(rules_was, 0))

	_sort_option.clear()
	_sort_option.add_item("Listed order")
	_sort_option.add_item("By name")
	_sort_option.add_item("By players")
	_sort_option.add_item("By size")
	_sort_option.select(maxi(sort_was, 0))


## The player count the Players filter asks for - 0 for any.
func _players_filter_value() -> int:
	var index := _players_filter.selected
	return _capacities[index - 1] if index >= 1 and index <= _capacities.size() else 0


func _set_players_filter(capacity: int) -> void:
	_players_filter.select(_capacities.find(capacity) + 1)  # (not listed: -1 + 1 = any)


## The size class the Size filter asks for - "" for any.
func _size_filter_value() -> String:
	var index := _size_filter.selected
	return LevelLibrary.SIZE_CLASSES[index - 1] if index >= 1 else ""


## Why the party can't play this level - "" if it can.
func _unplayable_reason(path: String) -> String:
	var info: Dictionary = _info[path]
	if info["capacity"] == 0:
		return tr("This level can't be read.")
	var players := Lobby.player_count()
	if info["capacity"] < players:
		return tr("Room for only %d players - the party has %d.") % [info["capacity"], players]
	if info["extra_large"] and not Lobby.each_on_own_machine():
		return tr("Extra large: only played when every player has a machine of their own.")
	return ""


func is_playable(path: String) -> bool:
	return _unplayable_reason(path).is_empty()


## Whether the filters (search included) let the level through.
func _passes_filters(path: String) -> bool:
	var info: Dictionary = _info[path]
	if _playable_check.button_pressed and not is_playable(path):
		return false
	var search := _search_edit.text.strip_edges()
	if not search.is_empty() and not _names[path].containsn(search):
		return false
	var players := _players_filter_value()
	if players > 0 and info["capacity"] != players:
		return false
	var size_class := _size_filter_value()
	if not size_class.is_empty() and info["size"] != size_class:
		return false
	match _rules_filter.selected:
		RulesFilter.OWN:
			return _level_rules.has(path)
		RulesFilter.STANDARD:
			return not _level_rules.has(path)
	return true


func is_shown(path: String) -> bool:
	return _rows[path].visible


## Whether any filter (or the search) is narrowing the list.
func is_filtered() -> bool:
	return _playable_check.button_pressed or not _search_edit.text.strip_edges().is_empty() \
		or _players_filter.selected > 0 or _size_filter.selected > 0 or _rules_filter.selected > 0


## Shows every level: no search, no filters.
func clear_filters() -> void:
	_search_edit.text = ""
	_players_filter.select(0)
	_size_filter.select(0)
	_rules_filter.select(0)
	_playable_check.set_pressed_no_signal(false)
	_refresh()


## Lists each group's levels in the chosen order.
func _sort_rows() -> void:
	var sort := _sort_option.selected
	for group_box: CheckBox in _groups:
		var paths: Array = _groups[group_box].duplicate()
		paths.sort_custom(func(a: String, b: String) -> bool:
			var ia: Dictionary = _info[a]
			var ib: Dictionary = _info[b]
			match sort:
				Sort.NAME:
					if _names[a] != _names[b]:
						return _names[a].naturalnocasecmp_to(_names[b]) < 0
				Sort.PLAYERS:
					if ia["capacity"] != ib["capacity"]:
						return ia["capacity"] < ib["capacity"]
				Sort.SIZE:
					if ia["extra_large"] != ib["extra_large"]:
						return ib["extra_large"]
					if ia["area"] != ib["area"]:
						return ia["area"] < ib["area"]
			return _order[a] < _order[b])
		var list: VBoxContainer = _group_lists[group_box]
		for i in paths.size():
			list.move_child(_rows[paths[i]], i)


## Ticks or unticks the levels shown (and playable) among these.
func _set_checked(paths: Array, on: bool) -> void:
	for path: String in paths:
		if is_shown(path) and is_playable(path):
			_checks[path].set_pressed_no_signal(on)
	_refresh()


## The levels picked last time (that still exist), or all the built-in ones.
func _select_saved_levels() -> void:
	var saved: Array = GameSettings.match_levels
	var any := saved.any(func(path: Variant) -> bool: return _checks.has(path))
	for path: String in _checks:
		var built_in := not LevelLibrary.is_user_level(path)
		_checks[path].set_pressed_no_signal(path in saved if any else built_in)


## The ticked levels the party can play (shown or not).
func get_selected_paths() -> Array[String]:
	var paths: Array[String] = []
	for path: String in _checks:
		if _checks[path].button_pressed and is_playable(path):
			paths.append(path)
	return paths


## Which levels can be ticked and which are shown, the group boxes, the
## summary, who plays and whether the match can start.
func _refresh() -> void:
	if not is_inside_tree():
		return
	var own_rules := _level_rules_check.button_pressed
	var shown := 0
	var hidden_picked := 0
	for path: String in _checks:
		var check: CheckBox = _checks[path]
		var reason := _unplayable_reason(path)
		check.disabled = not reason.is_empty()
		if check.disabled:
			check.set_pressed_no_signal(false)  # (can't be played: can't stay picked)
		check.text = _names[path] + (tr(RULES_MARK if own_rules else RULES_MARK_OFF) if _level_rules.has(path) else "")
		var lines: Array[String] = []
		if not reason.is_empty():
			lines.append(reason)
		if _level_rules.has(path):
			lines.append(tr("This level brings its own rules:"))
			for key: String in _level_rules[path]:
				lines.append("  " + SettingsCatalog.describe(key, _level_rules[path][key]))
		check.tooltip_text = "\n".join(lines)
		_rows[path].tooltip_text = check.tooltip_text
		_details[path].modulate = Color(1, 0.55, 0.5) if check.disabled else Color.WHITE
		var passes := _passes_filters(path)
		_rows[path].visible = passes
		if passes:
			shown += 1
		elif check.button_pressed:
			hidden_picked += 1

	for group_box: CheckBox in _groups:
		var paths: Array = _groups[group_box]
		var pickable := paths.filter(func(path: String) -> bool: return is_shown(path) and is_playable(path))
		var group_shown := paths.filter(is_shown).size()
		group_box.text = "%s  (%d/%d)" % [tr(_group_titles[group_box]), group_shown, paths.size()] \
			if group_shown < paths.size() else "%s  (%d)" % [tr(_group_titles[group_box]), paths.size()]
		group_box.disabled = pickable.is_empty()
		group_box.set_pressed_no_signal(not pickable.is_empty() and pickable.all(
			func(path: String) -> bool: return _checks[path].button_pressed))
	var all_pickable := _checks.keys().filter(func(path: String) -> bool: return is_shown(path) and is_playable(path))
	_all_check.disabled = all_pickable.is_empty()
	_all_check.set_pressed_no_signal(not all_pickable.is_empty() and all_pickable.all(
		func(path: String) -> bool: return _checks[path].button_pressed))

	var hidden := _checks.size() - shown
	var notes: Array[String] = []
	if hidden > 0:
		notes.append(tr_n("%d level hidden by the filters.", "%d levels hidden by the filters.", hidden) % hidden)
	if hidden_picked > 0:
		notes.append(tr_n("%d of them is ticked and will be played.", "%d of them are ticked and will be played.",
			hidden_picked) % hidden_picked)
	if shown == 0 and not _checks.is_empty():
		notes.append(tr("No level matches - try Clear Filters."))
	_filter_note.text = " ".join(notes)
	_filter_note.visible = not notes.is_empty()
	_clear_filters_button.disabled = not is_filtered()
	_level_rules_check.disabled = _level_rules.is_empty()

	var selected := get_selected_paths()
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


## The search, filters and order, to come back to.
func _filters() -> Dictionary:
	return {
		"search": _search_edit.text, "players": _players_filter_value(), "size": _size_filter.selected,
		"rules": _rules_filter.selected, "sort": _sort_option.selected, "playable": _playable_check.button_pressed,
	}


## Opens the match rules; this screen is kept as it is for when we're back.
func _on_match_settings_pressed() -> void:
	_remember()
	SceneRouter.goto_match_settings(SceneRouter.MATCH_SETUP, {
		"paths": get_selected_paths(), "wins": int(_wins_spin.value), "shuffle": _shuffle_check.button_pressed,
		"level_rules": _level_rules_check.button_pressed, "filters": _filters(),
	})


func _restore_draft(draft: Dictionary) -> void:
	if draft.is_empty():
		return
	_wins_spin.value = draft["wins"]
	_shuffle_check.button_pressed = draft["shuffle"]
	_level_rules_check.button_pressed = draft.get("level_rules", true)
	for path: String in _checks:
		_checks[path].set_pressed_no_signal(path in draft["paths"])
	var filters: Dictionary = draft.get("filters", {})
	if filters.is_empty():
		return
	_search_edit.text = filters["search"]
	_set_players_filter(filters["players"])
	_size_filter.select(filters["size"])
	_rules_filter.select(filters["rules"])
	_sort_option.select(filters["sort"])
	_playable_check.set_pressed_no_signal(filters["playable"])
	_sort_rows()


func _on_start_pressed() -> void:
	var selected := get_selected_paths()
	if selected.is_empty():
		return
	if not Lobby.can_start() or (Net.is_online() and not Net.all_ready()):
		SceneRouter.goto_lobby()
		return
	_remember()
	if Net.is_online() and not Net.is_host():
		# The party's server starts it, for everyone (see GameServer).
		Net.start_match(selected, int(_wins_spin.value), _shuffle_check.button_pressed)
		_start_button.disabled = true
		return
	MatchState.start(selected, int(_wins_spin.value), _shuffle_check.button_pressed)
	SceneRouter.start_match_round()
