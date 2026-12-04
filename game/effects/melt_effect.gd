class_name MeltEffect
extends DeathEffect
## Death animation: the burnt body slumps and melts into a spreading puddle
## of ash that smokes. The eyes are the last thing left - they float on the
## puddle, blink once, and sink - then the puddle fades.

## The body shrinks into the puddle over this many seconds.
const MELT_TIME := 0.7
## How far the puddle spreads, relative to the body.
const PUDDLE_SIZE := 1.3
const PUDDLE_POINTS := 20
## Eyes: float on the puddle until EYES_SINK, blink at EYES_BLINK.
const EYES_BLINK := 0.95
const EYES_SINK := Vector2(1.1, 1.3)
## Puddle fades over this span.
const PUDDLE_FADE := Vector2(1.2, 1.8)
const SMOKE_PUFFS := 6
const SMOKE_COLOR := Color(0.6, 0.6, 0.62, 0.35)

## Puddle edge: how far out each point goes (irregular), and its wobble phase.
var _puddle_reach := PackedFloat32Array()
var _puddle_phase := PackedFloat32Array()
## Smoke: when each puff starts, where, and which way it drifts.
var _smoke_start := PackedFloat32Array()
var _smoke_pos := PackedVector2Array()
var _smoke_drift := PackedVector2Array()


func _prepare() -> void:
	for i in PUDDLE_POINTS:
		_puddle_reach.append(_rng.randf_range(0.8, 1.15))
		_puddle_phase.append(_rng.randf() * TAU)
	for i in SMOKE_PUFFS:
		_smoke_start.append(_rng.randf_range(0.0, 0.9))
		_smoke_pos.append(Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.4, 0.4)) * _radius)
		_smoke_drift.append(Vector2(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-45.0, -25.0)))


func _finale_duration() -> float:
	return PUDDLE_FADE.y


func _finale_sound() -> StringName:
	return &"player_melt"


func _draw_finale(t: float) -> void:
	var melt := _ease_out(t / MELT_TIME)
	var charred := _charred_color()

	# The puddle spreading out, its edge slowly wobbling.
	var puddle_alpha := 0.9 * (1.0 - clampf((t - PUDDLE_FADE.x) / (PUDDLE_FADE.y - PUDDLE_FADE.x), 0.0, 1.0))
	var puddle_radius := _radius * PUDDLE_SIZE * melt
	if puddle_radius > 1.0 and puddle_alpha > 0.0:
		var points := PackedVector2Array()
		for i in PUDDLE_POINTS:
			var angle := TAU * i / PUDDLE_POINTS
			var wobble := 1.0 + 0.06 * sin(t * 3.0 + _puddle_phase[i])
			# Squashed a little: a puddle seen from above, not a perfect circle.
			points.append(Vector2(cos(angle), sin(angle) * 0.8) * puddle_radius * _puddle_reach[i] * wobble)
		draw_colored_polygon(points, Color(charred.darkened(0.35), puddle_alpha))

	# The body slumping down into it.
	if melt < 1.0:
		var body_scale := Vector2(1.0 + 0.15 * melt, 1.0 - 0.8 * melt) * (1.0 - 0.3 * melt)
		_draw_body(Vector2(0, _radius * 0.3 * melt), body_scale, 0.0, Color(charred, 1.0 - melt * melt), true)

	# The eyes, left floating on the puddle.
	if t > MELT_TIME * 0.7 and t < EYES_SINK.y:
		var sink := clampf((t - EYES_SINK.x) / (EYES_SINK.y - EYES_SINK.x), 0.0, 1.0)
		var size := _eye_radius() * (1.0 - sink)
		var bob := sin(t * 6.0) * 1.0
		for side in [-1, 1]:
			var eye := Vector2(side * _radius * 0.22, _radius * 0.1 + bob)
			if absf(t - EYES_BLINK) < 0.05:
				draw_line(eye - Vector2(size, 0), eye + Vector2(size, 0), Color.WHITE, 1.5)
			else:
				draw_circle(eye, size, Color.WHITE)
				draw_circle(eye + Vector2(0, size * 0.2), size * 0.4, PUPIL_COLOR)

	# Smoke curling up.
	for i in SMOKE_PUFFS:
		var age := t - _smoke_start[i]
		if age < 0.0 or age > 0.8:
			continue
		var k := age / 0.8
		var color := SMOKE_COLOR
		color.a *= sin(PI * k)
		draw_circle(_smoke_pos[i] + _smoke_drift[i] * age, _radius * (0.2 + 0.35 * k), color)
