class_name PauseMenu
extends CanvasLayer
## Pause overlay. Pausing stops every node whose process_mode is PAUSABLE (the
## arena, players, bombs...). This layer uses PROCESS_MODE_ALWAYS (set in the
## scene) so its buttons keep working while the game is frozen. Pausing is
## for everyone (online too): the menu says who paused.

signal quit_requested
## Online: Resume was chosen - the Game asks the host, which resumes everyone.
signal resume_requested
## Emitted after the menu closes (the Game may need to stay paused, e.g. while
## waiting for a disconnected player).
signal closed

@onready var _resume_button: Button = %ResumeButton
@onready var _menu_button: Button = %MenuButton
@onready var _paused_by: Label = %PausedBy

## Online: Resume asks (resume_requested) instead of closing right away.
var request_resume := false


func _ready() -> void:
	hide()
	_resume_button.pressed.connect(_on_resume)
	_menu_button.pressed.connect(quit_requested.emit)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		_on_resume()


## Opens the menu and pauses. paused_by: who paused ("" = not known, e.g.
## a keyboard several players share).
func open(paused_by := "") -> void:
	Audio.play_ui(&"pause_open")
	_paused_by.text = tr("by %s") % paused_by
	_paused_by.visible = paused_by != ""
	show()
	get_tree().paused = true
	_resume_button.grab_focus()


## The quit button's text (online: "Quit to Lobby" / "Leave Lobby").
func set_menu_button_text(text: String) -> void:
	_menu_button.text = text


func _on_resume() -> void:
	if request_resume:
		resume_requested.emit()
	else:
		close()


func close() -> void:
	Audio.play_ui(&"pause_close")
	hide()
	get_tree().paused = false
	closed.emit()
