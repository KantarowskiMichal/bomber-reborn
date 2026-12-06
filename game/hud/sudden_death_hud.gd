class_name SuddenDeathHud
extends CanvasLayer
## The round clock (time until sudden death, see SuddenDeath) at the top of
## the screen, and the "SUDDEN DEATH" banner when it starts. After that the
## clock says SUDDEN DEATH and what's happening.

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


func _ready() -> void:
	layer = 4
	_pill = PanelContainer.new()
	_pill.theme_type_variation = &"Card"
	_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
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


## Below the score bar when there is one.
func set_top(y: float) -> void:
	_pill.offset_top = y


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
	_clock.text = "SUDDEN DEATH  -  %s" % SuddenDeath.TITLES[scenario]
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
