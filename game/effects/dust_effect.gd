class_name DustEffect
extends DeathEffect
## Death animation: the burnt body crumbles into dust grains that the blast
## blows away. The side facing away from the bomb (downwind) goes first and
## it sweeps across the body; the grains drift, swirl, shrink and fade.

## Seconds for the crumbling to sweep from one side of the body to the other.
const SWEEP_TIME := 0.5
## How long a grain drifts before it's gone (random in this range).
const DRIFT_TIME := Vector2(0.6, 1.0)
## Grains' starting speed along the wind (px/s); they speed up as they go.
const DRIFT_SPEED := 85.0
## Spacing and size of the dust grains, in pixels.
const GRAIN := 3.0
## Loose grains fade towards this (eyes included - no white sparkles).
const DUST_COLOR := Color(0.55, 0.53, 0.5)
## A few grains are glowing embers.
const EMBER_CHANCE := 0.04

## The dust grains: position in the body, color, when it breaks off (seconds
## after crumbling starts), how long it drifts, and its velocity.
var _grain_pos := PackedVector2Array()
var _grain_color := PackedColorArray()
var _grain_release := PackedFloat32Array()
var _grain_life := PackedFloat32Array()
var _grain_velocity := PackedVector2Array()


## Fills the body's shape with grains. The eyes are grains too (white with a
## dark pupil), so they crumble away with the rest.
func _prepare() -> void:
	var charred := _charred_color()
	var steps := ceili(_radius / GRAIN)
	for gx in range(-steps, steps + 1):
		for gy in range(-steps, steps + 1):
			var p := Vector2(gx, gy) * GRAIN + Vector2(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.3, 0.3))
			if not Geometry2D.is_point_in_polygon(p, _outline):
				continue
			_grain_pos.append(p)
			_grain_color.append(_grain_color_at(p, charred))

			# The side facing away from the bomb (downwind) breaks off first.
			var downwind := clampf((p.dot(_wind) / _radius + 1.0) * 0.5, 0.0, 1.0)
			_grain_release.append((1.0 - downwind) * SWEEP_TIME + _rng.randf_range(0.0, 0.1))
			_grain_life.append(_rng.randf_range(DRIFT_TIME.x, DRIFT_TIME.y))
			var spread := _wind.rotated(_rng.randf_range(-0.45, 0.45))
			_grain_velocity.append(spread * DRIFT_SPEED * _rng.randf_range(0.5, 1.4))


func _finale_duration() -> float:
	return SWEEP_TIME + 0.1 + DRIFT_TIME.y


func _finale_sound() -> StringName:
	return &"player_dust"


## Grains still in place, and grains blowing away.
func _draw_finale(t: float) -> void:
	var side := _wind.orthogonal()
	for i in _grain_pos.size():
		var age := t - _grain_release[i]
		var color := _grain_color[i]
		if age < 0.0:
			# Still part of the body: oversized so it looks solid.
			draw_rect(Rect2(_grain_pos[i] - Vector2.ONE * (GRAIN * 0.7), Vector2.ONE * GRAIN * 1.4), color)
			continue
		var k := age / _grain_life[i]
		if k >= 1.0:
			continue
		# Speeding up in the wind, swirling sideways as it goes.
		var travel := _grain_velocity[i] * age * (1.0 + 1.2 * age)
		var swirl := side * sin(age * 9.0 + i) * 6.0 * k
		var size := GRAIN * (1.0 - 0.6 * k)
		if color != EMBER_COLOR:
			color = color.lerp(DUST_COLOR, minf(k * 3.0, 1.0))
		color.a *= 1.0 - k * k
		draw_rect(Rect2(_grain_pos[i] + travel + swirl - Vector2.ONE * size * 0.5, Vector2.ONE * size), color)


func _grain_color_at(p: Vector2, charred: Color) -> Color:
	for side in [-1, 1]:
		var from_eye := p.distance_to(_eye_center(side))
		if from_eye < _eye_radius() * 0.45:
			return PUPIL_COLOR
		if from_eye < _eye_radius():
			return Color.WHITE
	if _rng.randf() < EMBER_CHANCE:
		return EMBER_COLOR
	return charred.lightened(_rng.randf_range(-0.06, 0.1))
