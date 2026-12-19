class_name SplitView
extends CanvasLayer
## Split screen for a player with a clone on an extra large level
## (GameSettings.CloneCamera.SPLIT_SCREEN - see GameCamera.follow): the right
## half of the screen shows the arena round the clone, through a camera of
## its own on the same world; the game's camera shows the original in the
## left half. A line down the middle divides them. Under the HUD.

const DIVIDER := 4.0
const DIVIDER_COLOR := Color(0.05, 0.06, 0.1)

var camera := Camera2D.new()
var _container := SubViewportContainer.new()
var _viewport := SubViewport.new()
var _divider := ColorRect.new()


func _ready() -> void:
	layer = 1
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.anchor_left = 0.5
	_container.anchor_right = 1.0
	_container.anchor_bottom = 1.0
	add_child(_container)
	_viewport.world_2d = get_viewport().world_2d
	_viewport.handle_input_locally = false
	_viewport.gui_disable_input = true
	_container.add_child(_viewport)
	camera.ignore_rotation = true
	_viewport.add_child(camera)
	camera.make_current()
	_divider.color = DIVIDER_COLOR
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.anchor_left = 0.5
	_divider.anchor_right = 0.5
	_divider.anchor_bottom = 1.0
	_divider.offset_left = -DIVIDER * 0.5
	_divider.offset_right = DIVIDER * 0.5
	add_child(_divider)


## The size of each half (screen px).
func half_size() -> Vector2:
	var view := get_viewport().get_visible_rect().size
	return Vector2(view.x * 0.5, view.y)
