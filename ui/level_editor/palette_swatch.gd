class_name PaletteSwatch
extends Button
## A square button in the level editor's grids (tiles, patterns, icons,
## colors): it shows a picture - drawn by `painter` - with the name in its
## tooltip, and a bright frame while it's the one picked. `search_text` is
## what the search box matches.

const SIZE := 50
const SELECTED_COLOR := Color(1.0, 0.69, 0.35)

## Draws the picture: func(swatch: Control, rect: Rect2).
var painter: Callable
## Lower-case words the search box looks for (the name, the section...).
var search_text := ""


func _init(swatch_size := SIZE) -> void:
	toggle_mode = true
	custom_minimum_size = Vector2.ONE * swatch_size
	focus_mode = Control.FOCUS_ALL
	toggled.connect(func(_on: bool) -> void: queue_redraw())


func _ready() -> void:
	# Square: the button's padding trimmed so the picture fills it.
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		var box := get_theme_stylebox(state)
		if box:
			box = box.duplicate()
			box.set_content_margin_all(0)
			add_theme_stylebox_override(state, box)


## True if every word of `query` starts a word of its search text ("ice"
## finds Ice, not Devices).
func matches(query: String) -> bool:
	var words := (" " + search_text).replace("-", " ").replace("·", " ")
	for word in query.to_lower().split(" ", false):
		if not words.contains(" " + word):
			return false
	return true


func _draw() -> void:
	var inset := maxf(size.x * 0.1, 4.0)
	var rect := Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)
	if painter.is_valid():
		painter.call(self, rect)
	if button_pressed:
		draw_rect(Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3.0), SELECTED_COLOR, false, 3.0)
