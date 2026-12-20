class_name PauseMenu
extends CanvasLayer
## Pause overlay. Pausing stops every node whose process_mode is PAUSABLE (the
## arena, players, bombs...). This layer uses PROCESS_MODE_ALWAYS (set in the
## scene) so its buttons keep working while the game is frozen. Pausing is
## for everyone (online too): the menu says who paused.

signal quit_requested
## "Back to Editor" (only shown in the level editor's playtest - show_editor_button).
signal editor_requested
## Online: Resume was chosen - the Game asks the host, which resumes everyone.
signal resume_requested
## Emitted after the menu closes (the Game may need to stay paused, e.g. while
## waiting for a disconnected player).
signal closed

@onready var _resume_button: Button = %ResumeButton
@onready var _menu_button: Button = %MenuButton
@onready var _editor_button: Button = %EditorButton
@onready var _paused_by: Label = %PausedBy

## Online: Resume asks (resume_requested) instead of closing right away.
var request_resume := false


func _ready() -> void:
	hide()
	if Platform.is_mobile():
		($Center/Card/Content/Hint as Control).hide()  # ("Esc / Start to resume": there's Resume)
	_resume_button.pressed.connect(_on_resume)
	_menu_button.pressed.connect(quit_requested.emit)
	_editor_button.pressed.connect(editor_requested.emit)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		_on_resume()


## Opens the menu and pauses. paused_by: who paused ("" = not known, e.g.
## a keyboard several players share).
func open(paused_by := "") -> void:
	if Game.is_watched(self):
		Audio.play_ui(&"pause_open")
	_paused_by.text = tr("by %s") % paused_by
	_paused_by.visible = paused_by != ""
	show()
	get_tree().paused = true
	_resume_button.grab_focus()


## Shows "Back to Editor" (the level editor's playtest).
func show_editor_button() -> void:
	_editor_button.show()


## The quit button's text (online: "Quit to Lobby" / "Leave Lobby").
func set_menu_button_text(text: String) -> void:
	_menu_button.text = text


func _on_resume() -> void:
	if request_resume:
		resume_requested.emit()
	else:
		close()


func close() -> void:
	if Game.is_watched(self):
		Audio.play_ui(&"pause_close")
	hide()
	get_tree().paused = false
	closed.emit()
