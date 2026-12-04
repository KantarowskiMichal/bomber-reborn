class_name GhostEffect
extends DeathEffect
## Death animation: a pale ghost of the player rises out of the burnt body,
## swaying as it floats up and fades away, while the body fades out below.

const RISE_TIME := 1.5
## How far the ghost floats up, in pixels.
const RISE_HEIGHT := 70.0
const SWAY := 6.0
const SWAY_RATE := 5.0
## Ghost color: pale, a hint of the player's color, see-through.
const GHOST_TINT := 0.18
const GHOST_ALPHA := 0.75
## Body fades between these times (seconds into the finale).
const BODY_FADE := Vector2(0.5, 1.3)


func _finale_duration() -> float:
	return RISE_TIME + 0.1


func _finale_sound() -> StringName:
	return &"player_ghost"


func _draw_finale(t: float) -> void:
	# The body, eyes shut for good, fading out.
	var body_alpha := 1.0 - clampf((t - BODY_FADE.x) / (BODY_FADE.y - BODY_FADE.x), 0.0, 1.0)
	if body_alpha > 0.0:
		_draw_body(Vector2.ZERO, Vector2.ONE, 0.0, Color(_charred_color(), body_alpha), true)

	var k := clampf(t / RISE_TIME, 0.0, 1.0)
	var alpha := GHOST_ALPHA * minf(t / 0.2, 1.0) * (1.0 - smoothstep(0.55, 1.0, k))
	if alpha <= 0.0:
		return
	var rise := RISE_HEIGHT * _ease_out(k)
	var offset := Vector2(sin(t * SWAY_RATE) * SWAY * k, -rise)
	var ghost_color := Color(Color.WHITE.lerp(_color, GHOST_TINT), alpha)

	# A wispy tail trailing back down towards the body.
	for i in range(3, 0, -1):
		var f := i / 4.0
		var tail := offset * (1.0 - f) + Vector2(sin(t * SWAY_RATE - i) * SWAY * 0.5, _radius * 0.4)
		draw_circle(tail, _radius * (0.55 - f * 0.35), Color(ghost_color, alpha * (0.6 - f * 0.4)))

	var angle := sin(t * SWAY_RATE) * 0.12
	var ghost_scale := Vector2.ONE * lerpf(0.85, 1.05, k)
	draw_set_transform(offset, angle, ghost_scale)
	draw_colored_polygon(_outline, ghost_color)
	# Big dark hollow eyes and a little "o" of a mouth.
	var hollow := Color(0.15, 0.17, 0.25, alpha)
	for side in [-1, 1]:
		draw_circle(_eye_center(side) + Vector2(0, -_radius * 0.05), _eye_radius() * 1.15, hollow)
	draw_circle(Vector2(0, _radius * 0.38), _radius * 0.11, hollow)
	draw_set_transform(Vector2.ZERO)
