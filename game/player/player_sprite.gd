class_name PlayerSprite
extends Node2D
## Draws a player: a colored shape (star, triangle, ...) with an outline,
## a highlight, two eyes that look where the player is facing, and a drop
## shadow of the same shape offset behind it (seen from above, as if the light
## came from the top-left).
## Purely visual - the Player node owns all the logic and tells this what to show.
##
## Everything is drawn inside the hitbox circle (including the outline, the
## idle bob and the shadow offset), so what you see is exactly what collides -
## except curse effects, which are meant to stand out:
## - every curse: a pulsing aura in the curse's color and a tint on the body,
## - speed: the body jitters nervously,
## - invert: the body spins,
## - bombs: the body swells and shrinks like it's about to burst.
##
## `panic` (used by FallEffect when falling into a hole) swaps the face for
## huge bulging eyes with tiny darting pupils and a screaming mouth.
##
## Mists (see Player):
## - poisoned (set_poison, 0..1): the body turns sickly green as the dose
##   builds, then bubbles rise off it, then it sways and the eyes droop, and
##   near the end it shakes and the pupils roll round. Getting better plays
##   the same stages backwards (it's all worked out from the dose).
## - sped up (set_speed_boost): wind streaks trail behind - opposite the
##   way the player is moving, at any angle - fading as the boost runs out.

const OUTLINE_WIDTH := 3.0
const SHADOW_COLOR := Color(0, 0, 0, 0.4)
## How far the drop shadow sits behind the shape (down-right).
const SHADOW_OFFSET := Vector2(2.0, 3.0)
## Idle bobbing: pixels up/down and seconds per cycle.
const BOB_HEIGHT := 1.5
const BOB_PERIOD := 0.9

const CURSE_COLORS := {
	Player.CurseType.SPEED: Color(1.0, 0.3, 0.25),
	Player.CurseType.INVERT: Color(0.75, 0.4, 1.0),
	Player.CurseType.BOMBS: Color(1.0, 0.6, 0.2),
}
## Aura: how far it reaches past the shape, and pulses per second.
const AURA_REACH := 7.0
const AURA_PULSE_RATE := 3.0
const SPEED_JITTER := 1.8
const INVERT_SPIN_SPEED := 4.0
const BOMBS_SWELL := 0.12
const BOMBS_SWELL_RATE := 5.0

## Poison: the color it turns the body (multiplied in), and the doses where
## each stage starts - bubbles, swaying with drooping eyes, shaking with
## rolling eyes.
const POISON_TINT := Color(0.55, 1.0, 0.35)
const POISON_BUBBLES_AT := 0.25
const POISON_SWAY_AT := 0.5
const POISON_SHAKE_AT := 0.8
const POISON_BUBBLE_COLOR := Color(0.6, 1.0, 0.3)
const POISON_SWAY := 0.22
const POISON_SHAKE := 1.6
## Speed boost: the streaks trailing behind.
const BOOST_COLOR := Color(0.75, 0.97, 1.0)
const BOOST_STREAKS := 3

var _shape := "star"
## Radius of the shape itself, shrunk so the outline plus the larger of the
## bob and the shadow offset stay inside the hitbox.
var _radius := 15.5
var _color := Color.WHITE
var _look := Vector2.DOWN
## Falling into a hole: bulging eyes, darting pupils, open mouth.
var panic := false:
	set(value):
		panic = value
		_redraw()
var _curse := Player.CurseType.NONE
## Poison dose 0..1 and speed boost left 0..1 (see set_poison, set_speed_boost).
var _poison := 0.0
var _boost := 0.0
## Which way the boosted player is moving (unit vector, any angle).
var _boost_direction := Vector2.DOWN
var _time := 0.0
var _body: Node2D


func _ready() -> void:
	# Everything except the shadow and the aura moves, so they stay on the ground.
	_body = Node2D.new()
	_body.draw.connect(_draw_body)
	add_child(_body)


func _process(delta: float) -> void:
	_time += delta
	var bob := sin(_time * TAU / BOB_PERIOD) * BOB_HEIGHT
	var offset := Vector2(0, bob)
	var spin := 0.0
	var swell := 1.0
	match _curse:
		Player.CurseType.SPEED:
			# Two fast, unrelated wobbles read as nervous shaking.
			offset += Vector2(sin(_time * 53.0), cos(_time * 41.0)) * SPEED_JITTER
		Player.CurseType.INVERT:
			spin = _time * INVERT_SPIN_SPEED
		Player.CurseType.BOMBS:
			swell = 1.0 + BOMBS_SWELL * (0.5 + 0.5 * sin(_time * TAU * BOMBS_SWELL_RATE))
	# Poisoned: swaying queasily, then shaking.
	var sway := _stage(POISON_SWAY_AT, POISON_SHAKE_AT)
	var shake := _stage(POISON_SHAKE_AT, 1.0)
	if sway > 0.0 and _curse != Player.CurseType.INVERT:
		spin = sin(_time * 3.2) * POISON_SWAY * sway
	offset += Vector2(sin(_time * 57.0), cos(_time * 43.0)) * POISON_SHAKE * shake
	_body.position = offset
	_body.rotation = spin
	_body.scale = Vector2.ONE * swell

	var cursed := _curse != Player.CurseType.NONE
	var pulse := 0.5 + 0.5 * sin(_time * TAU * AURA_PULSE_RATE)
	var tint := Color.WHITE.lerp(CURSE_COLORS.get(_curse, Color.WHITE) * 1.4, 0.35 * pulse) \
		if cursed else Color.WHITE
	_body.modulate = tint * Color.WHITE.lerp(POISON_TINT, _poison)
	if cursed or _poison > 0.0 or _boost > 0.0:
		queue_redraw()  # the aura pulses, bubbles rise, streaks flicker
	if panic or _poison >= POISON_SWAY_AT:
		_body.queue_redraw()  # darting, drooping or rolling eyes


## How far into a poison stage the dose is: 0 before `from`, 1 at `to`.
func _stage(from: float, to: float) -> float:
	return clampf((_poison - from) / (to - from), 0.0, 1.0)


## How poisoned the player is, 0 (fine) to 1 (about to die).
func set_poison(amount: float) -> void:
	if not is_equal_approx(amount, _poison):
		_poison = clampf(amount, 0.0, 1.0)
		_redraw()


## How much speed boost is left, 0 (none) to 1 (full), and which way the
## player is moving (the streaks trail the other way; ZERO keeps the last).
func set_speed_boost(amount: float, direction := Vector2.ZERO) -> void:
	if direction != Vector2.ZERO:
		_boost_direction = direction.normalized()
	if not is_equal_approx(amount, _boost):
		_boost = clampf(amount, 0.0, 1.0)
		queue_redraw()


## Shows the animation for a curse (Player.CurseType; NONE stops it).
func set_curse(curse: int) -> void:
	if curse != _curse:
		_curse = curse as Player.CurseType
		if _body:
			_body.rotation = 0.0
		queue_redraw()


func setup(shape: String, hitbox_radius: float, color: Color) -> void:
	_shape = shape
	_radius = body_radius(hitbox_radius)
	_color = color
	_redraw()


## Radius of the drawn shape for a hitbox: shrunk so the outline plus the
## larger of the bob and the shadow offset stay inside the hitbox.
static func body_radius(hitbox_radius: float) -> float:
	var margin := OUTLINE_WIDTH * 0.5 + maxf(BOB_HEIGHT, SHADOW_OFFSET.length())
	return maxf(hitbox_radius - margin, 1.0)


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


## Drop shadow on the ground (drawn by this node, so it doesn't bob):
## the outlined shape's silhouette, offset down-right. Plus the curse aura.
func _draw() -> void:
	if _boost > 0.0:
		_draw_boost_streaks()
	if _curse != Player.CurseType.NONE:
		var color: Color = CURSE_COLORS[_curse]
		var pulse := 0.5 + 0.5 * sin(_time * TAU * AURA_PULSE_RATE)
		var aura_radius := _radius + AURA_REACH * (0.6 + 0.4 * pulse)
		draw_circle(Vector2.ZERO, aura_radius, Color(color, 0.18 + 0.12 * pulse))
		draw_arc(Vector2.ZERO, aura_radius, 0.0, TAU, 40, Color(color, 0.7), 2.0, true)
	var silhouette := PlayerShapes.by_name(_shape, _radius + OUTLINE_WIDTH * 0.5)
	for i in silhouette.size():
		silhouette[i] += SHADOW_OFFSET
	draw_colored_polygon(silhouette, SHADOW_COLOR)
	if _poison > POISON_BUBBLES_AT:
		_draw_poison_bubbles()


## Sped up: wind streaks trailing behind, opposite the way we're moving.
func _draw_boost_streaks() -> void:
	var back := -_boost_direction
	var side := back.orthogonal()
	for i in BOOST_STREAKS:
		var lane := (float(i) - (BOOST_STREAKS - 1) * 0.5) * _radius * 0.55
		var flicker := 0.5 + 0.5 * sin(_time * 25.0 + i * 2.1)
		var start := back * _radius * 0.9 + side * lane
		var length := _radius * (0.6 + 0.5 * flicker) * (0.4 + 0.6 * _boost)
		draw_line(start, start + back * length, Color(BOOST_COLOR, 0.7 * _boost * (0.5 + 0.5 * flicker)), 2.0, true)


## Poisoned: bubbles rising off the body, more of them the worse it is.
func _draw_poison_bubbles() -> void:
	var amount := _stage(POISON_BUBBLES_AT, 1.0)
	var count := 1 + roundi(amount * 3.0)
	for i in count:
		var t := fposmod(_time * (0.9 + 0.2 * i) + i * 0.37, 1.0)
		var at := Vector2(sin(i * 2.4 + _time * 2.0) * _radius * 0.6, -_radius * (0.6 + 1.1 * t))
		draw_arc(at, 1.5 + 2.0 * t, 0.0, TAU, 10, Color(POISON_BUBBLE_COLOR, 0.8 * (1.0 - t)), 1.2, true)


## Shape, highlight and eyes (drawn by the bobbing child node).
func _draw_body() -> void:
	var outline_color := _color.darkened(0.6)
	var points := PlayerShapes.by_name(_shape, _radius)
	_body.draw_colored_polygon(points, _color)
	_body.draw_polyline(_closed(points), outline_color, OUTLINE_WIDTH, true)

	var highlight := PlayerShapes.by_name(_shape, _radius * 0.45)
	var offset := Vector2(-_radius * 0.12, -_radius * 0.18)
	for i in highlight.size():
		highlight[i] += offset
	_body.draw_colored_polygon(highlight, Color(_color.lightened(0.5), 0.45))

	if panic:
		_draw_panic_face()
		return
	var eye_radius := _radius * 0.17
	var eye_spacing := _radius * 0.24
	var pupil_offset := _look * eye_radius * 0.45
	# Poisoned: the eyes droop half shut, then the pupils roll round.
	var droop := _stage(POISON_SWAY_AT, POISON_SHAKE_AT)
	var roll := _stage(POISON_SHAKE_AT, 1.0)
	if roll > 0.0:
		pupil_offset = pupil_offset.lerp(Vector2.RIGHT.rotated(_time * 9.0) * eye_radius * 0.45, roll)
	for side in [-1, 1]:
		var eye := Vector2(side * eye_spacing, _radius * 0.05)
		_body.draw_set_transform(eye + Vector2(0, eye_radius * 0.3 * droop), 0.0, Vector2(1.0, 1.0 - 0.45 * droop))
		_body.draw_circle(Vector2.ZERO, eye_radius, Color.WHITE)
		_body.draw_circle(pupil_offset, eye_radius * 0.55, Color(0.05, 0.06, 0.1))
	_body.draw_set_transform(Vector2.ZERO)


## Huge bulging eyes with tiny pupils darting around, and a screaming "O".
func _draw_panic_face() -> void:
	var dark := Color(0.05, 0.06, 0.1)
	var bulge := 1.0 + 0.12 * sin(_time * 30.0)
	var eye_radius := _radius * 0.3 * bulge
	var eye_spacing := _radius * 0.32
	for side in [-1, 1]:
		var eye := Vector2(side * eye_spacing, -_radius * 0.05)
		_body.draw_circle(eye, eye_radius + 1.5, dark)
		_body.draw_circle(eye, eye_radius, Color.WHITE)
		# Each pupil darts on its own - wide-eyed panic.
		var dart := Vector2(sin(_time * 23.0 + side), cos(_time * 31.0 - side)) * eye_radius * 0.5
		_body.draw_circle(eye + dart, eye_radius * 0.28, dark)
	var mouth := Vector2(0, _radius * 0.45)
	_body.draw_set_transform(mouth, 0.0, Vector2(1.0, 1.35 + 0.25 * sin(_time * 18.0)))
	_body.draw_circle(Vector2.ZERO, _radius * 0.15, dark)
	_body.draw_circle(Vector2(0, _radius * 0.05), _radius * 0.08, Color(0.85, 0.3, 0.35))
	_body.draw_set_transform(Vector2.ZERO)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
