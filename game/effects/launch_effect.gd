class_name LaunchEffect
extends DeathEffect
## Death animation: the blast knocks the burnt body clean off the screen. It
## flies straight on in the direction the explosion pushed it - spinning,
## lifted a little towards the camera, trailing smoke - until it is out of
## sight, however far that is.

## Starting speed in px/s, and how much faster it gets every second.
const SPEED := 650.0
const ACCELERATION := 600.0
const SPIN_SPEED := 14.0
## Grows a little as it's lifted towards the camera.
const LIFT_SCALE := 0.45
## Safety net: gone after this long even if somehow still on screen.
const MAX_TIME := 4.0
const SMOKE_COLOR := Color(0.6, 0.6, 0.62, 0.4)
const TRAIL_INTERVAL := 0.05
const TRAIL_LIFE := 0.35


func _finale_duration() -> float:
	return MAX_TIME


## Done as soon as the body (and its smoke trail) is out of sight.
func _is_finale_done(t: float) -> bool:
	return t > MAX_TIME or (t > TRAIL_LIFE and _is_off_screen(_flight_position(t - TRAIL_LIFE)))


func _finale_sound() -> StringName:
	return &"player_launch"


func _draw_finale(t: float) -> void:
	# Smoke puffs left behind along the way.
	var puff_time := 0.0
	while puff_time < t:
		var age := t - puff_time
		if age < TRAIL_LIFE:
			var color := SMOKE_COLOR
			color.a *= 1.0 - age / TRAIL_LIFE
			draw_circle(_flight_position(puff_time), _radius * (0.3 + 0.8 * age), color)
		puff_time += TRAIL_INTERVAL

	var lift := 1.0 + LIFT_SCALE * minf(t / 0.3, 1.0)
	_draw_body(_flight_position(t), Vector2.ONE * lift, t * SPIN_SPEED, _charred_color(), true)


## Where the body is t seconds after the blast hit it.
func _flight_position(t: float) -> Vector2:
	return _wind * (SPEED * t + 0.5 * ACCELERATION * t * t)


## True if a point (relative to this effect) is beyond the visible screen,
## with room for the body itself.
func _is_off_screen(local_point: Vector2) -> bool:
	var viewport := get_viewport()
	if not viewport:
		return true
	var screen := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	return not screen.grow(_radius * (1.0 + LIFT_SCALE) * 2.0).has_point(to_global(local_point))
