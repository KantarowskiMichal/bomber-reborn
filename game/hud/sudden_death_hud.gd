class_name SuddenDeathHud
extends CanvasLayer
## The round clock (time until sudden death, see SuddenDeath) - in the
## middle of the match score bar (see dock_in), or in a pill at the top of
## the screen when there's no bar - and the "SUDDEN DEATH" banner when it
## starts. After that the clock says SUDDEN DEATH and what's happening.
## GameSettings.show_round_clock hides the clock (not the banner).

const BANNER_TIME := 2.4
const DANGER_COLOR := Color(1.0, 0.35, 0.3)
## The last seconds count down in this color.
const WARN_COLOR := Color(1.0, 0.8, 0.3)
const WARN_FROM := 10.0

var _clock: Label
var _banner: VBoxContainer
var _banner_title: Label
var _banner_subtitle: Label
var _pill: PanelContainer
var _scenario := -1
## The clock is in the score bar, not the pill.
var _docked := false


func _ready() -> void:
	GameClock.shown_only(self)
	layer = 4
	_pill = PanelContainer.new()
	_pill.theme_type_variation = &"Card"
	_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pill.offset_top = 8.0
	_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pill)
	_clock = Label.new()
	_clock.add_theme_font_size_override("font_size", 20)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_child(_clock)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_banner = VBoxContainer.new()
	_banner.hide()
	center.add_child(_banner)
	_banner_title = Label.new()
	_banner_title.text = "SUDDEN DEATH"
	_banner_title.add_theme_font_size_override("font_size", 72)
	_banner_title.add_theme_color_override("font_color", DANGER_COLOR)
	_banner_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner_title.add_theme_constant_override("outline_size", 12)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_title)
	_banner_subtitle = Label.new()
	_banner_subtitle.add_theme_font_size_override("font_size", 30)
	_banner_subtitle.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner_subtitle.add_theme_constant_override("outline_size", 8)
	_banner_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_subtitle)
	_update_visibility()


func _process(_delta: float) -> void:
	_update_visibility()


func _update_visibility() -> void:
	_clock.visible = GameSettings.show_round_clock
	_pill.visible = GameSettings.show_round_clock and not _docked


## Moves the clock into the middle of `bar` (the match score bar, a
## PanelContainer - so it's laid over the bar's row, centered).
func dock_in(bar: PanelContainer) -> void:
	_clock.reparent(bar, false)
	_clock.size_flags_horizontal = Control.SIZE_FILL
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_docked = true
	_update_visibility()


## How far down the screen the clock's pill reaches (0 when it's in the
## score bar or hidden).
func get_bottom() -> float:
	if not _pill.visible:
		return 0.0
	return _pill.offset_top + _pill.get_combined_minimum_size().y


## Seconds left until sudden death.
func show_time(seconds: float) -> void:
	if _scenario >= 0:
		return
	var whole := ceili(seconds)
	_clock.text = "%d:%02d" % [whole / 60, whole % 60]
	if seconds <= WARN_FROM:
		_clock.add_theme_color_override("font_color", WARN_COLOR)
	else:
		_clock.remove_theme_color_override("font_color")


## It started: the banner, then the clock says what's going on.
func show_started(scenario: int) -> void:
	_scenario = scenario
	_clock.text = tr("SUDDEN DEATH  -  %s") % tr(SuddenDeath.TITLES[scenario])
	_clock.add_theme_color_override("font_color", DANGER_COLOR)
	_banner_subtitle.text = SuddenDeath.TITLES[scenario]
	_banner.show()
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2(1.6, 1.6)
	_banner.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_banner, "modulate:a", 1.0, 0.15)
	tween.tween_interval(BANNER_TIME)
	tween.tween_property(_banner, "modulate:a", 0.0, 0.4)
	tween.tween_callback(_banner.hide)


func is_banner_showing() -> bool:
	return _banner.visible
