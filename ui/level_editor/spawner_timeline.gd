class_name SpawnerTimeline
extends Control
## One round of a bomb spawner's sequence (BombSpawnerProgram), drawn as a
## timeline for the level editor: each step a block as long as it takes -
## steps that start together stacked - colored by what it does, a random
## time's extra shown fainter, the picked one outlined. Under it, how long a
## round takes. Hovering a block shows the step; a click picks it.

## A step's block was clicked: its index.
signal step_clicked(index: int)

const HEIGHT := 44.0
const BAR_HEIGHT := 26.0
const COLORS := {
	"open": Color("4ab8f2"), "close": Color("6d7594"), "arm": Color("f2b632"),
	"fire": Color("ff7a3c"), "wait": Color("3a4058"),
}
const SHORT := { "open": "open", "close": "close", "arm": "arm", "fire": "fire", "wait": "wait" }

var _groups: Array[Array] = []
var _selected := -1
## [rect, step, index] per block drawn (for the tooltip and clicks).
var _blocks: Array = []


func _init() -> void:
	custom_minimum_size = Vector2(420, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_PASS


## Shows `steps`, step `selected` outlined.
func show_steps(steps: Array, selected := -1) -> void:
	_groups = BombSpawnerProgram.groups(steps)
	_selected = selected
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for block: Array in _blocks:
			if (block[0] as Rect2).has_point(event.position):
				step_clicked.emit(block[2])
				accept_event()
				return


## How long a round takes: [shortest, longest] seconds.
func round_time() -> Array:
	var low := 0.0
	var high := 0.0
	for group: Array in _groups:
		var group_low := 0.0
		var group_high := 0.0
		for step: Dictionary in group:
			group_low = maxf(group_low, float(step["time"]))
			group_high = maxf(group_high, float(step["time_max"]))
		low += maxf(group_low, Arena.MIN_SPAWNER_STEP)
		high += maxf(group_high, Arena.MIN_SPAWNER_STEP)
	return [low, high]


func _draw() -> void:
	_blocks.clear()
	var font := get_theme_default_font()
	var bar := Rect2(0, 0, size.x, BAR_HEIGHT)
	draw_rect(bar, Color(0, 0, 0, 0.25))
	if _groups.is_empty():
		return
	var times := round_time()
	var total: float = maxf(times[1], 0.01)
	var x := 0.0
	var index := 0
	var outline := Rect2()
	for group: Array in _groups:
		var longest := Arena.MIN_SPAWNER_STEP
		for step: Dictionary in group:
			longest = maxf(longest, float(step["time_max"]))
		var lane := BAR_HEIGHT / group.size()
		for k in group.size():
			var step: Dictionary = group[k]
			var color: Color = COLORS.get(step["type"], Color.GRAY)
			var sure := maxf(float(step["time"]), Arena.MIN_SPAWNER_STEP) / total * size.x
			var maybe := maxf(float(step["time_max"]), Arena.MIN_SPAWNER_STEP) / total * size.x
			var rect := Rect2(x, k * lane, maybe, lane)
			draw_rect(Rect2(x, k * lane, sure, lane).grow(-0.5), color)
			if maybe > sure:
				draw_rect(Rect2(x + sure, k * lane, maybe - sure, lane).grow(-0.5), Color(color, 0.4))
			_blocks.append([rect, step, index])
			if index == _selected:
				outline = rect
			index += 1
			var label: String = SHORT[step["type"]]
			if lane >= 12.0 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 4.0 < maybe:
				draw_string(font, Vector2(x + 2.0, k * lane + lane * 0.5 + 4.0), label, HORIZONTAL_ALIGNMENT_LEFT,
					maybe - 4.0, 11, Color(1, 1, 1, 0.9))
		x += longest / total * size.x
	if outline.size != Vector2.ZERO:
		draw_rect(outline.grow(-0.5), Color.WHITE, false, 2.0)
	var text := tr("One round: %ss") % BombSpawnerProgram._number(times[0])
	if times[1] > times[0]:
		text = tr("One round: %s-%ss") % [BombSpawnerProgram._number(times[0]), BombSpawnerProgram._number(times[1])]
	draw_string(font, Vector2(0, HEIGHT - 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.6))


func _get_tooltip(at_position: Vector2) -> String:
	for block: Array in _blocks:
		if (block[0] as Rect2).has_point(at_position):
			return BombSpawnerProgram.step_text(block[1])
	return ""
