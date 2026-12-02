class_name PlayerSprite
extends Node2D
## Draws a player: a colored shape (star, triangle, ...) with an outline,
## a highlight, a shadow and two eyes that look where the player is facing.
## Purely visual - the Player node owns all the logic and tells this what to show.

## How much bigger than the hitbox the drawn shape is.
const DRAW_SCALE := 1.4
const OUTLINE_WIDTH := 3.0
const SHADOW_COLOR := Color(0, 0, 0, 0.35)
## Idle bobbing: pixels up/down and seconds per cycle.
const BOB_HEIGHT := 1.5
const BOB_PERIOD := 0.9

var _player_id := 1
var _radius := 18.0
var _color := Color.WHITE
var _look := Vector2.DOWN
var _body: Node2D


func _ready() -> void:
	# Everything except the shadow bobs, so the shadow stays on the ground.
	_body = Node2D.new()
	_body.draw.connect(_draw_body)
	add_child(_body)
	var tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_body, "position:y", -BOB_HEIGHT, BOB_PERIOD * 0.5)
	tween.tween_property(_body, "position:y", BOB_HEIGHT, BOB_PERIOD * 0.5)


func setup(player_id: int, hitbox_radius: float, color: Color) -> void:
	_player_id = player_id
	_radius = hitbox_radius * DRAW_SCALE
	_color = color
	_redraw()


## Points the eyes in a direction (e.g. the player's facing_direction).
func look(direction: Vector2i) -> void:
	var new_look := Vector2(direction).normalized()
	if new_look != _look:
		_look = new_look
		_redraw()


func _redraw() -> void:
	queue_redraw()
	if _body:
		_body.queue_redraw()


## Shadow on the ground (drawn by this node).
func _draw() -> void:
	draw_set_transform(Vector2(0, _radius * 0.75), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, _radius * 0.85, SHADOW_COLOR)
	draw_set_transform(Vector2.ZERO)


## Shape, highlight and eyes (drawn by the bobbing child node).
func _draw_body() -> void:
	var outline_color := _color.darkened(0.6)
	var points := PlayerShapes.for_player(_player_id, _radius)
	_body.draw_colored_polygon(points, _color)
	_body.draw_polyline(_closed(points), outline_color, OUTLINE_WIDTH, true)

	var highlight := PlayerShapes.for_player(_player_id, _radius * 0.45)
	var offset := Vector2(-_radius * 0.12, -_radius * 0.18)
	for i in highlight.size():
		highlight[i] += offset
	_body.draw_colored_polygon(highlight, Color(_color.lightened(0.5), 0.45))

	var eye_radius := _radius * 0.17
	var eye_spacing := _radius * 0.24
	var pupil_offset := _look * eye_radius * 0.45
	for side in [-1, 1]:
		var eye := Vector2(side * eye_spacing, _radius * 0.05)
		_body.draw_circle(eye, eye_radius, Color.WHITE)
		_body.draw_circle(eye + pupil_offset, eye_radius * 0.55, Color(0.05, 0.06, 0.1))


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
