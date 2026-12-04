extends Control
## Settings screen. Rows are generated from the SECTIONS table below, so
## exposing a new GameSettings value is a one-line change.
##
## Item kinds (picked by which keys are present):
##   "options": [...]          -> dropdown (value = selected index)
##   "min"/"max"/"step"        -> slider (int if step >= 1)
##   neither                   -> on/off toggle
## A slider with "share": "<group>" is a chance weight: instead of its value
## it shows its share of all sliders in the group, as a percentage.

const SECTIONS: Array[Dictionary] = [
	{ "title": "Audio", "items": [
		{ "key": "master_volume", "label": "Master volume (%)", "min": 0, "max": 100, "step": 5 },
		{ "key": "music_volume", "label": "Music volume (%)", "min": 0, "max": 100, "step": 5 },
		{ "key": "sfx_volume", "label": "Sound effects volume (%)", "min": 0, "max": 100, "step": 5 },
	]},
	{ "title": "Movement", "items": [
		{ "key": "movement_mode", "label": "Movement mode",
			"options": ["Snap (grid, instant)", "Smooth (grid, animated)", "Free (pixel movement)"] },
		{ "key": "hold_to_move", "label": "Hold key to keep moving (grid modes)" },
		{ "key": "player_hitbox_size", "label": "Player hitbox size (px)", "min": 10, "max": 62, "step": 2 },
		{ "key": "player_speed", "label": "Player speed (tiles/s)", "min": 1.0, "max": 20.0, "step": 0.1 },
	]},
	{ "title": "Bombs", "items": [
		{ "key": "bomb_fuse_time", "label": "Fuse time (s)", "min": 0.5, "max": 5.0, "step": 0.1 },
		{ "key": "bomb_reload_time", "label": "Bomb reload time (s)", "min": 0.1, "max": 10.0, "step": 0.1 },
		{ "key": "explosion_duration", "label": "Explosion duration (s)", "min": 0.1, "max": 3.0, "step": 0.1 },
		{ "key": "blocks_break_when_fire_ends", "label": "Blocks break when the fire ends (off = instantly)" },
		{ "key": "bomb_move_delay", "label": "Kicked bomb step time (s)", "min": 0.02, "max": 0.5, "step": 0.01 },
		{ "key": "bomb_fly_delay", "label": "Thrown bomb step time (s)", "min": 0.02, "max": 0.5, "step": 0.01 },
		{ "key": "bomb_throw_distance", "label": "Throw distance (tiles)", "min": 1, "max": 10, "step": 1 },
		{ "key": "conveyor_move_interval", "label": "Conveyor step time (s)", "min": 0.05, "max": 1.0, "step": 0.05 },
		{ "key": "conveyor_player_push", "label": "Conveyor push on players (tiles/s, free mode)", "min": 0.0, "max": 5.0, "step": 0.25 },
	]},
	{ "title": "Power-ups & Curses", "items": [
		{ "key": "speed_powerup_bonus", "label": "Speed power-up bonus (tiles/s)", "min": 0.25, "max": 5.0, "step": 0.25 },
		{ "key": "curse_speed", "label": "Speed curse speed (tiles/s)", "min": 1.0, "max": 30.0, "step": 0.5 },
		{ "key": "curse_duration", "label": "Curse duration (s)", "min": 2.0, "max": 30.0, "step": 1.0 },
	]},
	{ "title": "Display", "items": [
		{ "key": "show_player_hud", "label": "Show player HUD (bombs, reload, curses)" },
		{ "key": "player_hud_position", "label": "Player HUD position",
			"options": ["Above each player", "Screen corners"] },
		{ "key": "bomb_fuse_animation", "label": "Animate bomb fuses (faster as they burn down)" },
	]},
	{ "title": "Death Animations  (chance of each)", "items": [
		{ "key": "death_weight_dust", "label": "Turn to dust and blow away", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "death_weight_ghost", "label": "Ghost rises out", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "death_weight_shatter", "label": "Shatter into pieces", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "death_weight_melt", "label": "Melt into a puddle", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "death_weight_blast_off", "label": "Blast off into the sky", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "death_weight_launch", "label": "Knocked off the screen", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "death_weight_gore", "label": "Gore: body stays, bursts when hit again", "min": 0, "max": 100, "step": 5, "share": "death" },
		{ "key": "bodies_stay", "label": "Bodies always stay until hit again (then an animation plays)" },
		{ "key": "gore_family_friendly", "label": "Family-friendly gore (rainbows, glitter and candy)" },
	]},
	{ "title": "Round Start", "items": [
		{ "key": "round_countdown", "label": "3-2-1-GO countdown before each round" },
	]},
	{ "title": "Round End", "items": [
		{ "key": "draw_window", "label": "Draw window (s, 0 = random winner on ties)", "min": 0.0, "max": 3.0, "step": 0.1 },
		{ "key": "draw_awards_points", "label": "Draws give every drawn player a point" },
	]},
	{ "title": "Random Arena", "items": [
		{ "key": "soft_block_spawn_chance", "label": "Soft block density", "min": 0.0, "max": 1.0, "step": 0.05 },
		{ "key": "powerup_drop_chance", "label": "Power-up drop chance", "min": 0.0, "max": 1.0, "step": 0.05 },
	]},
	{ "title": "Starting Stats", "items": [
		{ "key": "starting_max_bombs", "label": "Bombs", "min": 1, "max": 10, "step": 1 },
		{ "key": "starting_bomb_range", "label": "Fire range", "min": 1, "max": 10, "step": 1 },
		{ "key": "starting_has_kick", "label": "Start with kick" },
		{ "key": "starting_has_throw", "label": "Start with throw" },
	]},
]

## Share sliders' value labels: group -> { setting key: Label }.
var _share_labels: Dictionary = {}

@onready var _sections_box: VBoxContainer = %Sections
@onready var _reset_button: Button = %ResetButton
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_build_rows()
	_back_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _build_rows() -> void:
	for child in _sections_box.get_children():
		child.queue_free()
	_share_labels.clear()

	for section in SECTIONS:
		var card := PanelContainer.new()
		card.theme_type_variation = &"Card"
		_sections_box.add_child(card)

		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 6)
		card.add_child(rows)

		var title := Label.new()
		title.theme_type_variation = &"SectionLabel"
		title.text = section["title"].to_upper()
		rows.add_child(title)

		for item: Dictionary in section["items"]:
			rows.add_child(_make_row(item))
	for group: String in _share_labels:
		_refresh_shares(group)


func _make_row(item: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.custom_minimum_size.y = 40

	var label := Label.new()
	label.text = item["label"]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)

	var key: String = item["key"]
	var current: Variant = GameSettings.get(key)

	if item.has("options"):
		var dropdown := OptionButton.new()
		for option: String in item["options"]:
			dropdown.add_item(option)
		dropdown.selected = int(current)
		dropdown.custom_minimum_size.x = 300
		dropdown.item_selected.connect(func(index: int) -> void: GameSettings.set(key, index))
		row.add_child(dropdown)
	elif item.has("step"):
		var step: float = item["step"]
		var is_int := step >= 1.0
		var slider := HSlider.new()
		slider.min_value = item["min"]
		slider.max_value = item["max"]
		slider.step = step
		slider.value = current
		slider.custom_minimum_size.x = 240
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(slider)

		var value_label := Label.new()
		value_label.custom_minimum_size.x = 56
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.text = _format_value(slider.value, step)
		row.add_child(value_label)

		var share: String = item.get("share", "")
		if share != "":
			if not _share_labels.has(share):
				_share_labels[share] = {}
			_share_labels[share][key] = value_label

		slider.value_changed.connect(func(value: float) -> void:
			GameSettings.set(key, int(value) if is_int else value)
			if share != "":
				_refresh_shares(share)
			else:
				value_label.text = _format_value(value, step)
		)
	else:
		var toggle := CheckButton.new()
		toggle.button_pressed = bool(current)
		toggle.toggled.connect(func(pressed: bool) -> void: GameSettings.set(key, pressed))
		row.add_child(toggle)

	return row


## Shows each slider in a share group as its percentage of the group's total
## (all at 0: shown as 0%).
func _refresh_shares(group: String) -> void:
	var labels: Dictionary = _share_labels[group]
	var total := 0.0
	for key: String in labels:
		total += float(GameSettings.get(key))
	for key: String in labels:
		var percent := 100.0 * float(GameSettings.get(key)) / total if total > 0.0 else 0.0
		(labels[key] as Label).text = "%d%%" % roundi(percent)


static func _format_value(value: float, step: float) -> String:
	if step >= 1.0:
		return str(int(value))
	if step >= 0.1:
		return "%.1f" % value
	return "%.2f" % value


func _on_reset_pressed() -> void:
	GameSettings.reset_to_defaults()
	GameSettings.save_settings()
	_build_rows()


func _on_back_pressed() -> void:
	GameSettings.save_settings()
	SceneRouter.goto_main_menu()
