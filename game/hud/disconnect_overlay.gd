class_name DisconnectOverlay
extends CanvasLayer
## Shown when a player can't play on: their controller was unplugged (and,
## online, their machine disconnected). The game is paused for everyone
## while it's up. The Game closes it when the player is back; "Continue
## without them" takes them out of the round instead.

signal continue_without_requested

var _message: Label
var _continue_button: Button


func _ready() -> void:
	layer = 20  # over the pause menu and the round result
	process_mode = Node.PROCESS_MODE_ALWAYS  # works while the game is paused

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	center.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	card.add_child(content)

	var title := Label.new()
	title.theme_type_variation = &"HeaderLabel"
	title.text = "Waiting for a player"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.custom_minimum_size.x = 460
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_message)

	_continue_button = Button.new()
	_continue_button.text = "Continue without them"
	_continue_button.pressed.connect(continue_without_requested.emit)
	content.add_child(_continue_button)
	hide()


## Shows (or updates) the message and pauses the game.
func open(message: String) -> void:
	_message.text = message
	if not visible:
		show()
		get_tree().paused = true
		_continue_button.grab_focus()


## The button's text ("Continue without them", or "Leave Party" while we're
## the ones reconnecting).
func set_button_text(text: String) -> void:
	_continue_button.text = text


func get_message() -> String:
	return _message.text
