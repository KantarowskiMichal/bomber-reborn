class_name PauseMenu
extends CanvasLayer
## Pause overlay. Pausing stops every node whose process_mode is PAUSABLE (the
## arena, players, bombs...). This layer uses PROCESS_MODE_ALWAYS (set in the
## scene) so its buttons keep working while the game is frozen.

signal quit_requested

@onready var _resume_button: Button = %ResumeButton
@onready var _menu_button: Button = %MenuButton


func _ready() -> void:
	hide()
	_resume_button.pressed.connect(close)
	_menu_button.pressed.connect(quit_requested.emit)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	Audio.play_ui(&"pause_open")
	show()
	get_tree().paused = true
	_resume_button.grab_focus()


func close() -> void:
	Audio.play_ui(&"pause_close")
	hide()
	get_tree().paused = false
