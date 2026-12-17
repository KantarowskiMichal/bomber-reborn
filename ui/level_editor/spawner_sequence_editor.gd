class_name SpawnerSequenceEditor
extends VBoxContainer
## A bomb spawner's sequence in the level editor (see BombSpawnerProgram),
## two ways at once:
## - blocks: on the left the steps, a line each in plain words (and
##   buttons to add one); on the right the settings of the one picked, a
##   labeled row each (and buttons to move it up or down or take it out),
## - text: the same sequence written out, to type in.
## A change on either side shows on the other. Text that can't be read is
## marked (what's wrong, and where) and changes nothing till it can.
## Over them: ready-made sequences to start from, and a timeline of one
## round of the sequence (a click on a step picks it).
## It stays the same size whatever the sequence: the list and the settings
## scroll.

## The sequence changed: its text now.
signal changed(text: String)

const STEP_NAMES := { "open": "Open", "close": "Close", "arm": "Arm", "fire": "Fire", "wait": "Wait" }
const ACTION_NAMES := { "kick": "Kick", "throw": "Throw", "none": "Nothing", "random": "Random" }
const ERROR_COLOR := Color("ff6b6b")
const SELECTED_COLOR := Color("ff9f45")
## The list's and the settings' size.
const LIST_WIDTH := 290.0
const DETAILS_WIDTH := 330.0
const PANES_HEIGHT := 330.0
## Ready-made sequences: [name, text].
const PRESETS := [
	["Kick out left and right", BombSpawnerProgram.DEFAULT_SEQUENCE],
	["Turret: throws all round", "open all 1s; arm throw 3-6 each 0.5s; fire random 1 0.4s; wait 0.8-1.5s"],
	["Random barrage", "open random 2 1s; arm random kick throw each 0.5s; fire 0.3s; wait 0.5-1s; fire 0.3s; close all 0.8s; wait 1-2s"],
	["Sweeper: round the sides", "open U 0.4s & arm kick 0.4s; fire 0.3s; close U 0.4s & open R 0.4s; fire 0.3s; close R 0.4s & open D 0.4s; fire 0.3s; close D 0.4s & open L 0.4s; fire 0.3s; close L 0.4s"],
	["Crossfire: kick one way, throw the other", "open L R 1s; arm L kick 0.5s & arm R throw 4 0.5s; fire 0.3s; wait 1s; close L R 1s; wait 1.5s"],
	["Slow, big bombs", "open random 1 0.8s; arm none 0.3s; fire fuse 4 range 5 0.3s; close all 0.8s; wait 3-5s"],
]

var steps: Array = []
## The step whose settings show (-1: none).
var selected := -1
var _rows: VBoxContainer
var _details: GridContainer
var _text: LineEdit
var _error: Label
var _timeline: SpawnerTimeline


func _init() -> void:
	add_theme_constant_override("separation", 6)
	var presets := OptionButton.new()
	presets.name = "Presets"
	presets.add_item(tr("Start from a ready-made one..."))
	for preset: Array in PRESETS:
		presets.add_item(tr(preset[0]))
	presets.item_selected.connect(func(index: int) -> void:
		if index > 0:
			set_text(PRESETS[index - 1][1])
			changed.emit(_text.text)
		presets.select(0))
	add_child(presets)
	_timeline = SpawnerTimeline.new()
	_timeline.name = "Timeline"
	_timeline.custom_minimum_size.x = LIST_WIDTH + DETAILS_WIDTH + 28.0
	_timeline.step_clicked.connect(select_step)
	add_child(_timeline)

	var panes := HBoxContainer.new()
	panes.add_theme_constant_override("separation", 12)
	add_child(panes)
	# The steps.
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	panes.add_child(list)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(LIST_WIDTH, PANES_HEIGHT - 60.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Steps"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(_rows)
	var adders := HFlowContainer.new()
	adders.name = "AddStep"
	adders.custom_minimum_size.x = LIST_WIDTH
	adders.add_theme_constant_override("h_separation", 4)
	adders.add_theme_constant_override("v_separation", 4)
	for type: String in BombSpawnerProgram.TYPES:
		var button := Button.new()
		button.name = "Add_" + type
		button.text = "+ " + tr(STEP_NAMES[type])
		button.add_theme_font_size_override("font_size", 13)
		button.tooltip_text = tr("Add a step at the end")
		button.pressed.connect(func() -> void:
			steps.append(_fresh_step(type))
			selected = steps.size() - 1
			_rebuild()
			_emit())
		adders.add_child(button)
	list.add_child(adders)
	# The picked step's settings.
	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(1, 1, 1, 0.04)
	card_style.set_corner_radius_all(6)
	card_style.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", card_style)
	panes.add_child(card)
	var details_scroll := ScrollContainer.new()
	details_scroll.custom_minimum_size = Vector2(DETAILS_WIDTH, PANES_HEIGHT)
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(details_scroll)
	_details = GridContainer.new()
	_details.name = "StepDetails"
	_details.columns = 2
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("h_separation", 8)
	_details.add_theme_constant_override("v_separation", 6)
	details_scroll.add_child(_details)

	_text = LineEdit.new()
	_text.name = "SequenceText"
	_text.placeholder_text = "open L R 1s; arm kick 1s; fire 0.5s; close L R 1s & arm none 1s"
	_text.tooltip_text = tr("Steps one after another with \";\", together with \"&\". A time in a range (1-3s) is random.")
	_text.text_changed.connect(_on_text_changed)
	add_child(_text)
	_error = Label.new()
	_error.name = "SequenceError"
	_error.add_theme_color_override("font_color", ERROR_COLOR)
	_error.add_theme_font_size_override("font_size", 13)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.custom_minimum_size = Vector2(LIST_WIDTH + DETAILS_WIDTH, 0)
	_error.visible = false
	add_child(_error)


## Shows `text`'s steps (a sequence that can't be read: the text, marked).
func set_text(text: String) -> void:
	_text.text = text
	_on_text_changed(text, false)


## Shows step `index`'s settings.
func select_step(index: int) -> void:
	selected = index
	_rebuild()


func _on_text_changed(text: String, emit := true) -> void:
	var result := BombSpawnerProgram.parse(text)
	if result["error"] != "":
		_error.text = tr("Can't read this (at character %d): %s") % [int(result["at"]) + 1, tr(result["error"])]
		_error.visible = true
		if not emit:
			steps = []
			_rebuild()
		return
	_error.visible = false
	steps = result["steps"]
	_rebuild()
	if emit:
		changed.emit(text)


## The steps changed in the blocks: the text, the list and the timeline follow.
func _emit() -> void:
	var text := BombSpawnerProgram.to_text(steps)
	_text.text = text
	_error.visible = false
	_refresh_rows()
	_timeline.show_steps(steps, selected)
	changed.emit(text)


static func _fresh_step(type: String) -> Dictionary:
	var step := BombSpawnerProgram.new_step(type)
	if type in ["open", "close"]:
		step["sides"] = ["L", "R"]
	return step


## A step in plain words, e.g. "Arm L: random kick ×3 / throw, per bomb · 0.5s".
static func describe(step: Dictionary) -> String:
	var sides: Array = step.get("sides", [])
	var some_sides := not sides.is_empty() and sides.size() < BombSpawnerProgram.SIDES.size()
	var sides_text := " ".join(sides) if some_sides else "all"
	var words := ""
	match step["type"]:
		"open", "close", "fire":
			if int(step["count"]) > 0:
				words = "%d random" % step["count"]
				if some_sides:
					words += " of " + sides_text
			elif not sides.is_empty():
				words = sides_text
			elif step["type"] == "fire":
				words = "every open side"
			if step["type"] == "fire":
				var own: Array[String] = []
				if float(step["fuse"]) > 0.0:
					own.append("fuse %ss" % BombSpawnerProgram._number(step["fuse"]))
				if int(step["range"]) > 0:
					own.append("range %d" % step["range"])
				if not own.is_empty():
					words += ", " + ", ".join(own)
		"arm":
			var action: String = step["action"]
			if action == "random":
				var picks: Array[String] = []
				var choices: Dictionary = step["choices"]
				for pick: String in choices:
					picks.append(pick if int(choices[pick]) == 1 else "%s ×%d" % [pick, choices[pick]])
				words = "random " + (" / ".join(picks) if not picks.is_empty() else "anything")
			else:
				words = action
			if action != "none" and int(step["tiles"]) > 0:
				var far := str(step["tiles"])
				if int(step["tiles_max"]) > int(step["tiles"]):
					far += "-%d" % step["tiles_max"]
				words += " %s tiles" % far
			if step["each"]:
				words += ", per bomb"
			if some_sides:
				words = sides_text + ": " + words
	var time := BombSpawnerProgram._number(step["time"])
	if float(step["time_max"]) > float(step["time"]):
		time += "-" + BombSpawnerProgram._number(step["time_max"])
	var text: String = STEP_NAMES[step["type"]]
	if words != "":
		text += " " + words
	return text + "  · " + time + "s"


func _rebuild() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	selected = clampi(selected, -1, steps.size() - 1)
	if selected < 0 and not steps.is_empty():
		selected = 0
	for i in steps.size():
		_rows.add_child(_row(i))
	if steps.is_empty():
		var empty := Label.new()
		empty.theme_type_variation = &"MutedLabel"
		empty.text = tr("No steps - it does nothing.")
		_rows.add_child(empty)
	_refresh_rows()
	_build_details()
	_timeline.show_steps(steps, selected)


## A step's line in the list: what it does (a click picks it).
func _row(i: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Step%d" % i
	row.add_theme_constant_override("separation", 2)
	var stripe := ColorRect.new()
	stripe.name = "Stripe"
	stripe.custom_minimum_size = Vector2(4, 0)
	row.add_child(stripe)
	var pick := Button.new()
	pick.name = "Select"
	pick.flat = true
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_theme_font_size_override("font_size", 14)
	pick.pressed.connect(select_step.bind(i))
	row.add_child(pick)
	return row


## The list's lines show the steps as they are now (and which is picked).
func _refresh_rows() -> void:
	for i in mini(steps.size(), _rows.get_child_count()):
		var row := _rows.get_child(i)
		var pick: Button = row.get_node("Select")
		var step: Dictionary = steps[i]
		pick.text = ("%d. " % (i + 1)) + ("& " if step["together"] else "") + describe(step)
		pick.tooltip_text = BombSpawnerProgram.step_text(step)
		(row.get_node("Stripe") as ColorRect).color = SpawnerTimeline.COLORS[step["type"]]
		var font_color := SELECTED_COLOR if i == selected else Color(1, 1, 1, 0.85)
		pick.add_theme_color_override("font_color", font_color)
		pick.add_theme_color_override("font_hover_color", SELECTED_COLOR.lightened(0.2) if i == selected else Color.WHITE)


## The picked step's settings, a labeled row each.
func _build_details() -> void:
	for child in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	if selected < 0:
		var none := Label.new()
		none.theme_type_variation = &"MutedLabel"
		none.text = tr("Add a step to set it up.")
		_details.add_child(none)
		return
	var step: Dictionary = steps[selected]
	var index := selected

	var type := OptionButton.new()
	type.name = "Type"
	for name: String in BombSpawnerProgram.TYPES:
		type.add_item(tr(STEP_NAMES[name]))
	type.select(BombSpawnerProgram.TYPES.find(step["type"]))
	type.item_selected.connect(func(chosen: int) -> void:
		var fresh := _fresh_step(BombSpawnerProgram.TYPES[chosen])
		fresh["together"] = step["together"]
		steps[index] = fresh
		_rebuild()
		_emit())
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(type)
	for move: Array in [["↑", -1, "MoveUp", "Move it up"], ["↓", 1, "MoveDown", "Move it down"]]:
		var button := _small_button(move[0])
		button.name = move[2]
		button.tooltip_text = tr(move[3])
		var to: int = index + move[1]
		button.disabled = to < 0 or to >= steps.size()
		button.pressed.connect(func() -> void:
			var moved: Dictionary = steps.pop_at(index)
			steps.insert(to, moved)
			steps[0]["together"] = false
			selected = to
			_rebuild()
			_emit())
		head.add_child(button)
	var delete := _small_button("✕")
	delete.name = "Delete"
	delete.tooltip_text = tr("Take this step out")
	delete.pressed.connect(func() -> void:
		steps.remove_at(index)
		if not steps.is_empty():
			steps[0]["together"] = false
		selected = mini(index, steps.size() - 1)
		_rebuild()
		_emit())
	head.add_child(delete)
	_field(tr("Step %d") % (index + 1), head)
	var together := CheckBox.new()
	together.name = "Together"
	together.text = tr("With the step before")
	together.tooltip_text = tr("Starts at the same time as the step before")
	together.button_pressed = step["together"]
	together.disabled = index == 0
	together.toggled.connect(func(on: bool) -> void:
		step["together"] = on
		_emit())
	_field("", together)

	match step["type"]:
		"open", "close", "fire":
			_hatch_details(step)
		"arm":
			_arm_details(step)

	var times := HBoxContainer.new()
	var time := _spin(0.0, BombSpawnerProgram.MAX_TIME, 0.05, step["time"], func(value: float) -> void:
		step["time"] = value
		if step["time_max"] < value:
			step["time_max"] = value
			(times.get_node("TimeMax") as SpinBox).set_value_no_signal(value)
		_emit())
	time.name = "Time"
	time.suffix = "s"
	time.tooltip_text = tr("How long it takes")
	times.add_child(time)
	var time_max := _spin(0.0, BombSpawnerProgram.MAX_TIME, 0.05, step["time_max"], func(value: float) -> void:
		step["time_max"] = maxf(value, step["time"])
		_emit())
	time_max.name = "TimeMax"
	time_max.prefix = tr("to")
	time_max.suffix = "s"
	time_max.tooltip_text = tr("Longer than the first: a random time between them")
	times.add_child(time_max)
	_field(tr("Takes"), times)


## open / close / fire: the sides - or how many at random and from which -
## and a fire step's own fuse and range.
func _hatch_details(step: Dictionary) -> void:
	var random_on := int(step["count"]) > 0
	var label := tr("Pick from") if random_on else tr("From") if step["type"] == "fire" else tr("Sides")
	var hint := tr("Picks from these (none ticked: any)") if random_on \
		else tr("Fires out of these, if they're open (none ticked: every open one)") if step["type"] == "fire" \
		else tr("These hatches")
	_field(label, _side_toggles(step, hint))
	var random_row := HBoxContainer.new()
	var random := CheckBox.new()
	random.name = "Random"
	random.text = tr("At random")
	random.tooltip_text = tr("Random sides") if step["type"] != "fire" else tr("Only some of the open sides, at random")
	random.button_pressed = random_on
	random.toggled.connect(func(on: bool) -> void:
		step["count"] = 1 if on else 0
		if not on and step["type"] != "fire" and (step["sides"] as Array).is_empty():
			step["sides"] = ["L", "R"]
		_build_details()
		_emit())
	random_row.add_child(random)
	if random_on:
		var count := _spin(1, 4, 1, step["count"], func(value: float) -> void:
			step["count"] = int(value)
			_emit())
		count.name = "Count"
		count.suffix = tr("sides")
		count.tooltip_text = tr("How many sides")
		random_row.add_child(count)
	_field("", random_row)
	if step["type"] != "fire":
		return
	var fuse := _spin(0.0, BombSpawnerProgram.MAX_FUSE, 0.1, step["fuse"], func(value: float) -> void:
		if value > 0.0 and value < BombSpawnerProgram.MIN_FUSE:
			value = BombSpawnerProgram.MIN_FUSE
		step["fuse"] = value
		_emit())
	fuse.name = "Fuse"
	fuse.suffix = "s"
	fuse.tooltip_text = tr("These bombs' fuse (0: the spawner's)")
	_field(tr("Fuse"), fuse, tr("0: the spawner's"))
	var fire_range := _spin(0, BombSpawnerProgram.MAX_RANGE, 1, step["range"], func(value: float) -> void:
		step["range"] = int(value)
		_emit())
	fire_range.name = "Range"
	fire_range.suffix = tr("tiles")
	fire_range.tooltip_text = tr("These bombs' fire range (0: the spawner's)")
	_field(tr("Fire range"), fire_range, tr("0: the spawner's"))


## arm: which hatches and what - a random one: what it picks from and how
## likely each is - how far, and whether it picks again for every bomb.
func _arm_details(step: Dictionary) -> void:
	_field(tr("Hatches"), _side_toggles(step, tr("Arms these hatches (none ticked: all)")))
	var action := OptionButton.new()
	action.name = "Action"
	for name: String in BombSpawnerProgram.ACTIONS:
		action.add_item(tr(ACTION_NAMES[name]))
	action.select(BombSpawnerProgram.ACTIONS.find(step["action"]))
	action.item_selected.connect(func(chosen: int) -> void:
		step["action"] = BombSpawnerProgram.ACTIONS[chosen]
		step["choices"] = {}
		_build_details()
		_emit())
	_field(tr("Bombs get"), action)
	if step["action"] == "random":
		var picks := VBoxContainer.new()
		picks.add_theme_constant_override("separation", 2)
		var choices := BombSpawnerProgram.choices_of(step)
		for pick: String in BombSpawnerProgram.PICKS:
			var line := HBoxContainer.new()
			var chip := CheckBox.new()
			chip.name = "Pick_" + pick
			chip.text = tr(ACTION_NAMES[pick])
			chip.custom_minimum_size.x = 110
			chip.tooltip_text = tr("Can pick this")
			chip.button_pressed = choices.has(pick)
			chip.toggled.connect(func(on: bool) -> void:
				var now := BombSpawnerProgram.choices_of(step).duplicate()
				if on:
					now[pick] = 1
				elif now.size() > 1:
					now.erase(pick)
				_set_choices(step, now)
				_build_details()
				_emit())
			line.add_child(chip)
			if choices.has(pick):
				var weight := _spin(1, BombSpawnerProgram.MAX_WEIGHT, 1, choices[pick], func(value: float) -> void:
					var now := BombSpawnerProgram.choices_of(step).duplicate()
					now[pick] = int(value)
					_set_choices(step, now)
					_emit())
				weight.name = "Weight_" + pick
				weight.prefix = "×"
				weight.tooltip_text = tr("How likely, against the others (2: twice as likely as one at 1)")
				line.add_child(weight)
			picks.add_child(line)
		_field(tr("Picks from"), picks)
	if step["action"] == "none":
		return
	var distance := HBoxContainer.new()
	var tiles := _spin(0, BombSpawnerProgram.MAX_TILES, 1, step["tiles"], func(value: float) -> void:
		step["tiles"] = int(value)
		if int(step["tiles_max"]) < int(value):
			step["tiles_max"] = int(value)
		var tiles_max: SpinBox = distance.get_node("TilesMax")
		tiles_max.editable = int(value) > 0
		tiles_max.set_value_no_signal(maxi(int(step["tiles_max"]), int(value)))
		_emit())
	tiles.name = "Tiles"
	tiles.tooltip_text = tr("How far it kicks or throws (0: by the match's rules)")
	distance.add_child(tiles)
	var tiles_max := _spin(0, BombSpawnerProgram.MAX_TILES, 1, maxi(step["tiles_max"], step["tiles"]), func(value: float) -> void:
		step["tiles_max"] = maxi(int(value), int(step["tiles"]))
		_emit())
	tiles_max.name = "TilesMax"
	tiles_max.prefix = tr("to")
	tiles_max.editable = int(step["tiles"]) > 0
	tiles_max.tooltip_text = tr("Further than the first: a random distance between them")
	distance.add_child(tiles_max)
	_field(tr("How far"), distance, tr("Tiles - 0: the match's rules"))
	var each := CheckBox.new()
	each.name = "Each"
	each.text = tr("Pick again for every bomb")
	each.tooltip_text = tr("Pick again for every bomb (else once, when it arms)")
	each.button_pressed = step["each"]
	each.toggled.connect(func(on: bool) -> void:
		step["each"] = on
		_emit())
	_field("", each)


## A row of the settings: `label` and `control` (with a muted note under it).
func _field(label: String, control: Control, note := "") -> void:
	var name_label := Label.new()
	name_label.text = label
	name_label.theme_type_variation = &"MutedLabel"
	name_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	name_label.custom_minimum_size.x = 80
	_details.add_child(name_label)
	if note == "":
		_details.add_child(control)
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(control)
	var hint := Label.new()
	hint.theme_type_variation = &"MutedLabel"
	hint.text = note
	hint.add_theme_font_size_override("font_size", 12)
	box.add_child(hint)
	_details.add_child(box)


## Side buttons (Side_U...) for the step's "sides".
func _side_toggles(step: Dictionary, tooltip: String) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	for side: String in BombSpawnerProgram.SIDES:
		var button := Button.new()
		button.name = "Side_" + side
		button.text = side
		button.toggle_mode = true
		button.button_pressed = side in step["sides"]
		button.custom_minimum_size = Vector2(36, 0)
		button.tooltip_text = tooltip
		button.toggled.connect(func(on: bool) -> void:
			var sides: Array = step["sides"]
			if on and side not in sides:
				sides.append(side)
			elif not on:
				sides.erase(side)
			step["sides"] = BombSpawnerProgram.SIDES.filter(func(s: String) -> bool: return s in sides)
			_emit())
		box.add_child(button)
	return box


## Random picks as kept: all three alike is the same as none given.
static func _set_choices(step: Dictionary, choices: Dictionary) -> void:
	var all_alike := choices.size() == BombSpawnerProgram.PICKS.size()
	for pick: String in choices:
		all_alike = all_alike and int(choices[pick]) == 1
	step["choices"] = {} if all_alike else BombSpawnerProgram._sorted_choices(choices)


func _small_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.custom_minimum_size = Vector2(24, 0)
	button.add_theme_font_size_override("font_size", 13)
	return button


func _spin(from: float, to: float, step: float, value: float, on_changed: Callable) -> SpinBox:
	var spin := SpinBox.new()
	spin.custom_minimum_size = Vector2(100, 0)
	spin.min_value = from
	spin.max_value = to
	spin.step = step
	spin.value = value
	spin.value_changed.connect(on_changed)
	return spin
