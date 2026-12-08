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
## Blessings (set_blessing) shine instead: a soft glow in the blessing's
## color, and in its last seconds (Player.BLESSING_WARNING_TIME) the whole
## player flickers, faster and faster. And each has its own look (props
## drawn over the body by _draw_props, effects round them by _draw):
## - chomper: a round ball in the player's color, its mouth chomping the
##   way they face - everyone it can eat turns pale blue and trembles
##   (set_frightened),
## - ghost (set_ghost): a pale, see-through ghost with a hint of the
##   player's color (like the ghost death animation, GhostEffect) - hollow
##   eyes and an "o" of a mouth, floating up off the ground, swaying and
##   tilting, its hem rippling and a wispy tail trailing behind,
## - max fire: walking on fire - flames licking up round their feet, embers
##   rising (and burning footprints - see Player._footsteps),
## - frenzy: little bombs whirling round them,
## - piercing fire: a drill held out front, spinning,
## - lucky: little four-leaf clovers drifting up round them, gold glints,
## - juggernaut: bigger, slamming down at every stomp
##   (stomp - the ground shakes, see Player._footsteps),
## - time stop: a clock dial round them, its hand ticking - and everyone
##   else frosted over, bobbing slowly (set_slowed),
## - blink: violet afterimages flickering round them,
## - magnet: holding a horseshoe magnet out front, field rings closing in,
## - sapper: in a padded bomb suit and visor helmet, pliers in hand,
## - superbomb: a big crackling bomb held up overhead, violet sparks
##   arcing round them.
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
## Blessing looks: colors of the props.
const FLAME_COLORS: Array[Color] = [Color(1.0, 0.35, 0.1), Color(1.0, 0.7, 0.15), Color(1.0, 0.95, 0.6)]
const MAGNET_RED := Color(0.9, 0.15, 0.2)
const MAGNET_STEEL := Color(0.85, 0.88, 0.95)
const FIELD_COLOR := Color(0.55, 0.65, 1.0)
const CLOVER_GREEN := Color(0.25, 0.8, 0.35)
const SUIT_COLOR := Color(0.42, 0.5, 0.3)
const VISOR_COLOR := Color(0.55, 0.8, 0.95, 0.45)
const PLIERS_COLOR := Color(0.9, 0.25, 0.2)
const DRILL_COLOR := Color(0.8, 0.83, 0.9)
const DIAL_COLOR := Color(0.55, 0.88, 1.0)
const BLINK_COLOR := Color(0.75, 0.5, 1.0)
const JUGGERNAUT_SCALE := 1.15
## Ghost: how see-through.
const GHOST_ALPHA := 0.7
## Ghost: how much of the player's color it keeps (the rest is pale white),
## how high it floats and bobs, and how it sways.
const GHOST_TINT := 0.4
const GHOST_HOVER := 6.0
const GHOST_BOB := 2.5
const GHOST_SWAY := 3.0
const GHOST_SWAY_RATE := 3.0
## Chomper: mouth snaps per second, and how wide it opens (radians, each side).
const CHOMP_RATE := 3.5
const CHOMP_OPEN := 0.75
const FRIGHTENED_TINT := Color(0.45, 0.6, 1.0)
const SLOWED_TINT := Color(0.7, 0.92, 1.1)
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
var _blessing := Player.BlessingType.NONE
## Seconds the blessing has left (it flickers near the end).
var _blessing_left := 0.0
var _ghost := false
var _frightened := false
var _slowed := false
## Bob and chomp clocks (time-stopped: they run slow).
var _bob_time := 0.0
## The end-of-blessing flicker's phase.
var _flicker := 0.0
## Juggernaut: how hard the last stomp still squashes them (1 -> 0).
var _stomp := 0.0
## Poison dose 0..1 and speed boost left 0..1 (see set_poison, set_speed_boost).
var _poison := 0.0
var _boost := 0.0
## Which way the boosted player is moving (unit vector, any angle).
var _boost_direction := Vector2.DOWN
var _time := 0.0
var _body: Node2D
## Blessing props, over the body (a child of it, so they bob along).
var _props: Node2D


func _ready() -> void:
	# Everything except the shadow and the aura moves, so they stay on the ground.
	_body = Node2D.new()
	_body.draw.connect(_draw_body)
	add_child(_body)
	_props = Node2D.new()
	_props.draw.connect(_draw_props)
	_body.add_child(_props)


func _process(delta: float) -> void:
	_time += delta
	_bob_time += delta * (0.35 if _slowed else 1.0)
	var bob := sin(_bob_time * TAU / BOB_PERIOD) * BOB_HEIGHT
	var offset := Vector2(0, bob)
	if _frightened:
		offset += Vector2(sin(_time * 61.0), 0.0) * 0.8  # trembling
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
	if _ghost:
		# Floating: up off the ground, bobbing slowly, swaying and tilting.
		offset = Vector2(sin(_time * GHOST_SWAY_RATE) * GHOST_SWAY,
			-GHOST_HOVER + sin(_time * 2.2) * GHOST_BOB)
		spin = sin(_time * GHOST_SWAY_RATE) * 0.12
	_body.position = offset
	_body.rotation = spin
	_stomp = maxf(_stomp - delta * 6.0, 0.0)
	var squash := Vector2(1.0 + 0.12 * _stomp, 1.0 - 0.15 * _stomp)
	_body.scale = squash * swell * (JUGGERNAUT_SCALE if _blessing == Player.BlessingType.JUGGERNAUT else 1.0)
	offset.y += 3.0 * _stomp

	var cursed := _curse != Player.CurseType.NONE
	var pulse := 0.5 + 0.5 * sin(_time * TAU * AURA_PULSE_RATE)
	var tint := Color.WHITE.lerp(CURSE_COLORS.get(_curse, Color.WHITE) * 1.4, 0.35 * pulse) \
		if cursed else Color.WHITE
	if _frightened:
		tint *= Color.WHITE.lerp(FRIGHTENED_TINT, 0.6 + 0.15 * sin(_time * 9.0))
	if _slowed:
		tint *= SLOWED_TINT
	_body.modulate = tint * Color.WHITE.lerp(POISON_TINT, _poison)
	modulate.a = (GHOST_ALPHA if _ghost else 1.0) * _warning_alpha(delta)
	var blessed := _blessing != Player.BlessingType.NONE
	if cursed or blessed or _poison > 0.0 or _boost > 0.0:
		queue_redraw()  # the aura pulses, blessing effects move, bubbles rise, streaks flicker
	if panic or _poison >= POISON_SWAY_AT or _blessing in [Player.BlessingType.CHOMP, Player.BlessingType.GHOST]:
		_body.queue_redraw()  # darting, drooping or rolling eyes, a chomping mouth, a rippling hem
	if blessed:
		_props.queue_redraw()


## A blessing's last seconds: flickers, faster and faster (4 to 14 times a
## second); 1 otherwise.
func _warning_alpha(delta: float) -> float:
	if _blessing == Player.BlessingType.NONE or _blessing_left > Player.BLESSING_WARNING_TIME:
		_flicker = 0.0
		return 1.0
	var urgency := 1.0 - _blessing_left / Player.BLESSING_WARNING_TIME
	_flicker = fmod(_flicker + delta * lerpf(4.0, 14.0, urgency), 1.0)
	return 1.0 if _flicker < 0.5 else 0.35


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


## Shows a blessing (Player.BlessingType; NONE stops it) and the seconds
## it has left.
func set_blessing(blessing: int, time_left: float) -> void:
	_blessing_left = time_left
	if blessing != _blessing:
		_blessing = blessing as Player.BlessingType
		_redraw()
		if _props:
			_props.queue_redraw()


## Juggernaut: a stomp - they slam down and squash for a moment.
func stomp() -> void:
	_stomp = 1.0


## A ghost: see-through.
func set_ghost(ghost: bool) -> void:
	_ghost = ghost


## A chomper is out there that can eat this player.
func set_frightened(frightened: bool) -> void:
	_frightened = frightened


## Someone else's time stop slows this player down.
func set_slowed(slowed: bool) -> void:
	_slowed = slowed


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
	if _blessing != Player.BlessingType.NONE:
		_draw_blessing_effects()
	if _ghost:
		_draw_ghost_shadow_and_tail()
	else:
		var silhouette := _outline_points(_radius + OUTLINE_WIDTH * 0.5)
		for i in silhouette.size():
			silhouette[i] += SHADOW_OFFSET
		draw_colored_polygon(silhouette, SHADOW_COLOR)
	if _poison > POISON_BUBBLES_AT:
		_draw_poison_bubbles()


## Blessed: a soft glow in the blessing's color under the player, and the
## blessing's effect round them, on the ground.
func _draw_blessing_effects() -> void:
	var color: Color = Powerup.INFO[Powerup.type_for_blessing(_blessing)]["color"]
	draw_circle(Vector2.ZERO, _radius + AURA_REACH, Color(color, 0.12))
	match _blessing:
		Player.BlessingType.MAX_FIRE:
			_draw_fire_underfoot()
		Player.BlessingType.TIME_STOP:
			_draw_clock_dial()
		Player.BlessingType.MAGNET:
			_draw_magnetic_field()
		Player.BlessingType.BLINK:
			_draw_afterimages()


## Ghost: hovering, it casts only a small, faint shadow - and a wispy tail
## of fading puffs trails behind it, the way it's going, waving.
func _draw_ghost_shadow_and_tail() -> void:
	var lift := 1.0 + sin(_time * 2.2) * 0.1
	draw_set_transform(Vector2(0, _radius * 0.85), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, _radius * 0.7 / lift, Color(SHADOW_COLOR, 0.2))
	draw_set_transform(Vector2.ZERO)
	var pale := _ghost_color()
	var back := -_boost_direction
	var side := back.orthogonal()
	var start := Vector2(sin(_time * GHOST_SWAY_RATE) * GHOST_SWAY, -GHOST_HOVER + _radius * 0.45)
	for i in range(4, 0, -1):
		var f := i / 5.0
		var at := start + back * _radius * (0.35 + f * 0.9) + side * sin(_time * 4.0 - i) * _radius * 0.18
		draw_circle(at, _radius * (0.55 - f * 0.38), Color(pale, 0.55 - f * 0.4))


## The ghost's color: pale white with a hint of the player's.
func _ghost_color() -> Color:
	return Color.WHITE.lerp(_color, GHOST_TINT)


## Max fire: walking on fire - a ring of flames licking up round their feet
## (the body hides the middle), embers floating off.
func _draw_fire_underfoot() -> void:
	var feet := Vector2(0, _radius * 0.55)
	draw_set_transform(feet, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, _radius * 1.05, Color(1.0, 0.4, 0.1, 0.35))
	draw_set_transform(Vector2.ZERO)
	var tongues := 9
	for i in tongues:
		var angle := TAU * i / tongues + _time * 0.7
		var base := feet + Vector2(cos(angle), sin(angle) * 0.45) * _radius * 1.1
		var height := _radius * (0.75 + 0.3 * sin(_time * 15.0 + i * 1.7))
		for layer in FLAME_COLORS.size():
			var k := 1.0 - layer * 0.3
			var w := _radius * 0.2 * k
			draw_colored_polygon(PackedVector2Array([base + Vector2(-w, 0),
				base + Vector2(sin(_time * 10.0 + i) * 2.0, -height * k), base + Vector2(w, 0)]), FLAME_COLORS[layer])
	for i in 4:
		var t := fposmod(_time * 0.8 + i * 0.25, 1.0)
		var at := Vector2(sin(i * 2.2 + _time * 2.5) * _radius * 0.9, feet.y - _radius * (0.4 + 1.6 * t))
		draw_circle(at, 1.6 * (1.0 - t) + 0.4, Color(FLAME_COLORS[1], 1.0 - t))


## Time stop: a clock dial round them - twelve marks, and a hand ticking
## round a step every half second.
func _draw_clock_dial() -> void:
	var dial := _radius + AURA_REACH + 2.0
	draw_arc(Vector2.ZERO, dial, 0.0, TAU, 48, Color(DIAL_COLOR, 0.55), 1.5, true)
	for i in 12:
		var direction := Vector2.UP.rotated(TAU * i / 12.0)
		var inner := dial - (4.0 if i % 3 == 0 else 2.0)
		draw_line(direction * inner, direction * dial, Color(DIAL_COLOR, 0.8), 1.5, true)
	var tick := floorf(_time * 2.0) / 2.0  # a tick every half second
	var hand := Vector2.UP.rotated(TAU * tick / 6.0)
	draw_line(Vector2.ZERO, hand * (dial - 3.0), Color(DIAL_COLOR, 0.9), 2.0, true)


## Magnet: dashed rings closing in on them, over and over.
func _draw_magnetic_field() -> void:
	for i in 3:
		var t := fposmod(_time * 0.8 + i / 3.0, 1.0)
		var ring := lerpf(_radius + 30.0, _radius + 4.0, t)
		var alpha := 0.6 * sin(t * PI)
		var dashes := 12
		for d in dashes:
			var from := TAU * d / dashes + _time * 0.6
			draw_arc(Vector2.ZERO, ring, from, from + TAU / dashes * 0.55, 6, Color(FIELD_COLOR, alpha), 2.0, true)


## Blink: two violet afterimages of their shape, flickering just off them.
func _draw_afterimages() -> void:
	for i in 2:
		var offset := Vector2(sin(_time * 7.0 + i * 2.5), cos(_time * 5.0 + i * 1.7)) * 5.0
		var outline := _outline_points(_radius)
		for p in outline.size():
			outline[p] += offset
		var alpha := 0.25 + 0.25 * sin(_time * 11.0 + i * PI)
		draw_polyline(_closed(outline), Color(BLINK_COLOR, alpha), 2.0, true)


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
	var ghostly := _blessing == Player.BlessingType.GHOST and not panic
	var fill := _ghost_color() if ghostly else _color
	var outline_color := _color.darkened(0.6) if not ghostly else Color(_color.darkened(0.2), 0.6)
	var points := _outline_points(_radius)
	_body.draw_colored_polygon(points, fill)
	_body.draw_polyline(_closed(points), outline_color, OUTLINE_WIDTH * (0.6 if ghostly else 1.0), true)

	var chomping := _blessing == Player.BlessingType.CHOMP and not panic
	var reshaped := (chomping or _blessing == Player.BlessingType.GHOST) and not panic
	if not reshaped:
		var highlight := PlayerShapes.by_name(_shape, _radius * 0.45)
		var offset := Vector2(-_radius * 0.12, -_radius * 0.18)
		for i in highlight.size():
			highlight[i] += offset
		_body.draw_colored_polygon(highlight, Color(_color.lightened(0.5), 0.45))

	if panic:
		_draw_panic_face()
		return
	if ghostly:
		_draw_ghost_face()
		return
	var eye_radius := _radius * 0.17
	var eye_spacing := _radius * 0.24
	var eyes_at := Vector2(0, _radius * 0.05)
	if chomping:
		# Up and away from the mouth (below it, when it faces up).
		eyes_at = Vector2(-_look.x * _radius * 0.2, _radius * (0.4 if _look.y < -0.5 else -0.42))
	var pupil_offset := _look * eye_radius * 0.45
	# Poisoned: the eyes droop half shut, then the pupils roll round.
	var droop := _stage(POISON_SWAY_AT, POISON_SHAKE_AT)
	var roll := _stage(POISON_SHAKE_AT, 1.0)
	if roll > 0.0:
		pupil_offset = pupil_offset.lerp(Vector2.RIGHT.rotated(_time * 9.0) * eye_radius * 0.45, roll)
	for side in [-1, 1]:
		var eye := eyes_at + Vector2(side * eye_spacing, 0)
		_body.draw_set_transform(eye + Vector2(0, eye_radius * 0.3 * droop), 0.0, Vector2(1.0, 1.0 - 0.45 * droop))
		_body.draw_circle(Vector2.ZERO, eye_radius, Color.WHITE)
		_body.draw_circle(pupil_offset, eye_radius * 0.55, Color(0.05, 0.06, 0.1))
	_body.draw_set_transform(Vector2.ZERO)


## The body's outline (`r`: its radius): the player's shape - or, chomping,
## a round ball with a wedge of a mouth the way they face, snapping open
## and shut.
func _outline_points(r: float) -> PackedVector2Array:
	if _blessing == Player.BlessingType.GHOST and not panic:
		return _ghost_points(r)
	if _blessing != Player.BlessingType.CHOMP or panic:
		return PlayerShapes.by_name(_shape, r)
	var open := 0.06 + CHOMP_OPEN * absf(sin(_time * PI * CHOMP_RATE))
	var points := PackedVector2Array([Vector2.ZERO])
	var steps := 28
	for i in steps + 1:
		var angle := _look.angle() + open + (TAU - 2.0 * open) * i / steps
		points.append(Vector2.RIGHT.rotated(angle) * r)
	return points


## Ghost: a rounded dome on top, straight down the sides, and a soft wave
## rolling along the hem.
func _ghost_points(r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var top := -r * 0.15  # where the dome meets the sides
	for i in 17:
		points.append(Vector2(0, top) + Vector2.RIGHT.rotated(PI + PI * i / 16.0) * r * 0.85)
	var bottom := r * 0.85
	var waves := 3.0
	var steps := 24
	for i in steps + 1:
		var f := float(i) / steps
		var x := r * 0.85 - 1.7 * r * f
		# A soft wave rolling along the hem.
		points.append(Vector2(x, bottom + sin(f * waves * TAU + _time * 5.0) * r * 0.12))
	return points


## Each blessing's props, over the body (drawn by the _props child).
func _draw_props() -> void:
	match _blessing:
		Player.BlessingType.FRENZY:
			_draw_whirling_bombs()
		Player.BlessingType.PIERCE:
			_draw_drill()
		Player.BlessingType.LUCKY:
			_draw_clovers()
		Player.BlessingType.MAGNET:
			_draw_held_magnet()
		Player.BlessingType.SAPPER:
			_draw_bomb_suit()
		Player.BlessingType.SUPERBOMB:
			_draw_superbomb()


## Frenzy: three little bombs whirling round them.
func _draw_whirling_bombs() -> void:
	for i in 3:
		var angle := _time * 4.5 + TAU * i / 3.0
		var at := Vector2(cos(angle), sin(angle) * 0.6) * (_radius + 6.0)
		HudDrawing.bomb_icon(_props, at, 4.5, Color(0.15, 0.15, 0.2))


## Piercing fire: a drill held out front, the way they face - its spiral
## turning, a hot glow at the tip.
func _draw_drill() -> void:
	var side := _look.orthogonal()
	var base := Vector2(0, _radius * 0.3) + _look * (_radius * 0.75)
	var length := _radius * 0.9
	var half := _radius * 0.32
	var tip := base + _look * length
	# The handle and chuck.
	_props.draw_line(base - _look * 5.0, base, Color(0.3, 0.3, 0.35), 7.0, true)
	# The bit: a cone...
	_props.draw_colored_polygon(PackedVector2Array([base + side * half, tip, base - side * half]), DRILL_COLOR)
	_props.draw_polyline(PackedVector2Array([base + side * half, tip, base - side * half, base + side * half]),
		DRILL_COLOR.darkened(0.5), 1.5, true)
	# ...with a spiral groove that runs along it as it spins.
	var turns := 4
	for i in turns:
		var t := fposmod(float(i) / turns + _time * 3.0, 1.0)
		var at := base.lerp(tip, t)
		var width := half * (1.0 - t)
		_props.draw_line(at + side * width, at - side * width + _look * 3.0, DRILL_COLOR.darkened(0.45), 1.5, true)
	_props.draw_circle(tip, 2.5 + sin(_time * 30.0), Color(1.0, 0.7, 0.3, 0.8))


## Lucky: little four-leaf clovers drifting up round them, turning, and
## gold glints popping up here and there.
func _draw_clovers() -> void:
	for i in 4:
		var t := fposmod(_time * 0.55 + i * 0.25, 1.0)
		var round_ := floorf(_time * 0.55 + i * 0.25)
		var x := sin(round_ * 2.7 + i * 1.3) * _radius * 0.95
		var at := Vector2(x + sin(t * TAU) * 3.0, _radius * 0.6 - t * _radius * 2.2)
		var alpha := sin(t * PI)
		var spin := t * TAU * 0.6 + i
		for leaf in 4:
			var offset := Vector2.UP.rotated(spin + PI / 4 + leaf * PI / 2) * 2.4
			_props.draw_circle(at + offset, 2.4, Color(CLOVER_GREEN, alpha))
		_props.draw_line(at, at + Vector2(1.5, 3.5).rotated(spin), Color(CLOVER_GREEN.darkened(0.3), alpha), 1.0, true)
	for i in 2:
		var t := fposmod(_time * 1.3 + i * 0.5, 1.0)
		var spot := Vector2.RIGHT.rotated(floorf(_time * 1.3 + i * 0.5) * 2.4 + i) * (_radius + 4.0)
		var size := 4.0 * sin(t * PI)
		_props.draw_line(spot - Vector2(size, 0), spot + Vector2(size, 0), Color(1.0, 0.9, 0.4), 1.5, true)
		_props.draw_line(spot - Vector2(0, size), spot + Vector2(0, size), Color(1.0, 0.9, 0.4), 1.5, true)


## Magnet: a horseshoe magnet held out in front, its open end forward.
func _draw_held_magnet() -> void:
	var at := _look * (_radius + 4.0)
	var angle := _look.angle()
	var r := 6.0
	_props.draw_arc(at - _look * 2.0, r, angle + PI * 0.5, angle + PI * 1.5, 12, MAGNET_RED, 4.0, true)
	var side := _look.orthogonal() * r
	for f in [-1.0, 1.0]:
		var start: Vector2 = at - _look * 2.0 + side * f
		_props.draw_line(start, start + _look * 4.0, MAGNET_RED, 4.0, true)
		_props.draw_line(start + _look * 4.0, start + _look * 7.0, MAGNET_STEEL, 4.0, true)


## Superbomb: a big bomb held up overhead, glowing violet, its fuse
## fizzing - and little bolts of lightning arcing round them.
func _draw_superbomb() -> void:
	var glow := Color(0.85, 0.3, 1.0)
	var at := Vector2(0, -_radius * 1.15 + sin(_time * 4.0) * 1.0)
	var pulse := 0.5 + 0.5 * sin(_time * 8.0)
	_props.draw_circle(at, 10.0 + 2.0 * pulse, Color(glow, 0.25))
	HudDrawing.bomb_icon(_props, at, 7.5, Color(0.3, 0.12, 0.4))
	var tip := at + Vector2(7.0, -9.0)
	_props.draw_circle(tip, 2.0 + 1.5 * absf(sin(_time * 29.0)), Color(1.0, 0.85, 1.0))
	# Bolts: short zigzags flashing on and off at random-looking spots.
	for i in 3:
		var phase := fposmod(_time * 2.5 + i * 0.37, 1.0)
		if phase > 0.35:
			continue
		var angle := floorf(_time * 2.5 + i * 0.37) * 2.39 + i * 2.1
		var from := Vector2.RIGHT.rotated(angle) * (_radius + 2.0)
		var outward := Vector2.RIGHT.rotated(angle)
		var side := outward.orthogonal()
		var bolt := PackedVector2Array([from, from + outward * 4.0 + side * 3.0,
			from + outward * 7.0 - side * 3.0, from + outward * 11.0])
		_props.draw_polyline(bolt, Color(1.0, 0.85, 1.0, 1.0 - phase / 0.35), 1.5, true)


## Sapper: a padded bomb suit - a thick collar and quilted padding over the
## body - a round helmet with a visor over the eyes, and pliers in hand.
func _draw_bomb_suit() -> void:
	var r := _radius
	# Quilted padding across the middle.
	for y in [0.25, 0.55]:
		_props.draw_line(Vector2(-r * 0.7, r * y), Vector2(r * 0.7, r * y), Color(SUIT_COLOR, 0.85), r * 0.22, true)
		for x in [-0.4, 0.0, 0.4]:
			_props.draw_circle(Vector2(r * x, r * y), 1.2, SUIT_COLOR.darkened(0.4))
	# The helmet, and its visor over the eyes.
	var helmet := Vector2(0, -r * 0.1)
	_props.draw_arc(helmet, r * 0.62, PI * 0.95, PI * 2.05, 18, SUIT_COLOR, r * 0.28, true)
	_props.draw_rect(Rect2(-r * 0.55, -r * 0.2, r * 1.1, r * 0.42), VISOR_COLOR)
	_props.draw_rect(Rect2(-r * 0.55, -r * 0.2, r * 1.1, r * 0.42), SUIT_COLOR.darkened(0.4), false, 1.5)
	# Pliers held out to the side they face, snipping.
	var hand := _look * (r + 2.0) + _look.orthogonal() * r * 0.35
	var snip := 0.25 + 0.2 * absf(sin(_time * 6.0))
	for f in [-1.0, 1.0]:
		var jaw := _look.rotated(snip * f)
		_props.draw_line(hand, hand + jaw * 7.0, Color(0.75, 0.78, 0.85), 2.5, true)
		_props.draw_line(hand, hand - _look.rotated(-snip * f * 1.4) * 8.0, PLIERS_COLOR, 3.0, true)
	_props.draw_circle(hand, 1.6, Color(0.5, 0.5, 0.55))


## Ghost: big dark hollow eyes, glancing the way it looks, and a little "o"
## of a mouth that slowly opens and closes - a moan.
func _draw_ghost_face() -> void:
	var hollow := Color(0.15, 0.17, 0.25, 0.9)
	var glance := _look * _radius * 0.06
	for side in [-1, 1]:
		var eye := Vector2(side * _radius * 0.27, -_radius * 0.12) + glance
		_body.draw_set_transform(eye, 0.0, Vector2(1.0, 1.25))
		_body.draw_circle(Vector2.ZERO, _radius * 0.17, hollow)
	_body.draw_set_transform(Vector2(0, _radius * 0.32) + glance, 0.0,
		Vector2(1.0, 1.0 + 0.35 * sin(_time * 1.6)))
	_body.draw_circle(Vector2.ZERO, _radius * 0.1, hollow)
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
