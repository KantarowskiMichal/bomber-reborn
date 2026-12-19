class_name RoundCountdown
extends CanvasLayer
## The 3-2-1-GO! before a round. Every number pops in with a beep, GO! with a
## higher one - that's when `finished` is emitted and the Game lets players
## move. Built from a tween bound to this node, so pausing the game pauses
## the countdown, and freeing the game mid-countdown simply stops it.

signal finished

## Seconds each number stays up.
const STEP := 0.75
const FIRST_NUMBER := 3
const NUMBER_COLOR := Color(1, 1, 1)
const GO_COLOR := Color(1, 0.78, 0.3)

var is_running := false
## The round's arena: its sounds go through it (see Arena.play_sound).
var arena: Arena

var _label: Label
var _settings: LabelSettings
var _pop_tween: Tween
## The numbers' tween (see start).
var _steps: Tween


func _ready() -> void:
	layer = 5  # over the arena and HUD, under the pause menu and results
	_settings = LabelSettings.new()
	_settings.font_size = 160
	_settings.outline_size = 28
	_settings.outline_color = Color(0.035, 0.04, 0.07)
	_settings.shadow_size = 12
	_settings.shadow_color = Color(0, 0, 0, 0.45)
	_settings.shadow_offset = Vector2(0, 8)

	_label = Label.new()
	_label.label_settings = _settings
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.hide()
	add_child(_label)


func start() -> void:
	is_running = true
	var tween := create_tween()
	_steps = tween
	for number in range(FIRST_NUMBER, 0, -1):
		tween.tween_callback(_show.bind(str(number), NUMBER_COLOR, &"countdown_tick", STEP))
		tween.tween_interval(STEP)
	tween.tween_callback(_go)


## Seconds from start() to GO!.
static func duration() -> float:
	return STEP * FIRST_NUMBER


## GO! now, if it's still counting (online, a client: the host's countdown,
## which started before this one, is over).
func skip_to_go() -> void:
	if not is_running:
		return
	if _steps:
		_steps.kill()
	_go()


func _go() -> void:
	is_running = false
	_show(tr("GO!"), GO_COLOR, &"countdown_go", 0.8)
	finished.emit()


## Pops the text in (big, then settling) and fades it out over `time`.
func _show(text: String, color: Color, sound: StringName, time: float) -> void:
	Arena.play_sound_in(arena, sound)
	_label.text = text
	_settings.font_color = color
	_label.show()
	_label.pivot_offset = _label.size * 0.5
	_label.scale = Vector2.ONE * 1.7
	_label.modulate.a = 1.0
	if _pop_tween:
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.tween_property(_label, "scale", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.parallel().tween_property(_label, "modulate:a", 0.0, time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_pop_tween.tween_callback(_label.hide)
