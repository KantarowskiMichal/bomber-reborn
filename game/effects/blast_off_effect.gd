class_name BlastOffEffect
extends DeathEffect
## Death animation: the burnt body is blasted off into the sky - flung away
## from the bomb, spinning, first growing (coming up towards the camera)
## then shrinking into the distance, leaving puffs of smoke - and disappears
## with a cartoon twinkle.

const FLIGHT_TIME := 1.0
## How far it flies across the screen, in pixels - less if the arena's edge
## is closer, so it never leaves the playing field (or the screen).
const FLIGHT_DISTANCE := 170.0
const EDGE_MARGIN := 24.0
## Shortest flight - closer than this it doesn't look like flying away.
const MIN_DISTANCE := 40.0
## Bias towards the top of the screen: "up into the sky".
const SKY_PULL := 0.6
const SPIN_TURNS := 3.0
const TWINKLE_TIME := 0.3
const TWINKLE_COLOR := Color(1.0, 0.95, 0.7)
const TRAIL_PUFFS := 6
const SMOKE_COLOR := Color(0.6, 0.6, 0.62, 0.4)

var _direction := Vector2.UP
var _distance := FLIGHT_DISTANCE


func _prepare() -> void:
	_direction = (_wind + Vector2.UP * SKY_PULL).normalized()
	if not is_instance_valid(_arena):
		return
	var bounds := Rect2(Vector2.ZERO, _arena.get_pixel_size()).grow(-EDGE_MARGIN)
	while _distance >= MIN_DISTANCE and not bounds.has_point(position + _direction * _distance):
		_distance -= 10.0
	if _distance < MIN_DISTANCE:
		# No room that way (an edge right behind): fly towards the middle instead.
		var to_center := bounds.get_center() - position
		_direction = to_center.normalized() if to_center != Vector2.ZERO else Vector2.UP
		_distance = clampf(to_center.length(), MIN_DISTANCE, FLIGHT_DISTANCE)


func _finale_duration() -> float:
	return FLIGHT_TIME + TWINKLE_TIME


func _finale_sound() -> StringName:
	return &"player_blast_off"


func _draw_finale(t: float) -> void:
	# Smoke puffs left along the way.
	for i in TRAIL_PUFFS:
		var left_at := i * 0.12
		var age := t - left_at
		if age < 0.0 or age > 0.5:
			continue
		var color := SMOKE_COLOR
		color.a *= 1.0 - age / 0.5
		draw_circle(_flight_position(left_at), _radius * (0.25 + 0.5 * age), color)

	if t < FLIGHT_TIME:
		var k := t / FLIGHT_TIME
		# Its shadow stays on the ground, shrinking as it rises.
		var shadow := 1.0 - clampf(k * 3.0, 0.0, 1.0)
		if shadow > 0.0:
			draw_set_transform(_flight_position(t) * 0.25, 0.0, Vector2(1.0, 0.6) * shadow)
			draw_circle(Vector2.ZERO, _radius, Color(0, 0, 0, 0.3 * shadow))
			draw_set_transform(Vector2.ZERO)
		# Up towards the camera first (bigger), then off into the distance.
		var body_scale := (1.0 + 0.6 * sin(PI * minf(k * 1.6, 1.0))) * (1.0 - 0.88 * k)
		_draw_body(_flight_position(t), Vector2.ONE * body_scale, TAU * SPIN_TURNS * k, _charred_color(), true)
		return

	# Twinkle: a four-pointed star pops up and vanishes.
	var tk := (t - FLIGHT_TIME) / TWINKLE_TIME
	var size := _radius * 0.9 * sin(PI * clampf(tk, 0.0, 1.0))
	if size <= 0.0:
		return
	var star := PackedVector2Array()
	for i in 8:
		var reach := size if i % 2 == 0 else size * 0.22
		star.append(Vector2.UP.rotated(TAU * i / 8.0 + tk * 1.5) * reach)
	draw_set_transform(_flight_position(FLIGHT_TIME))
	draw_colored_polygon(star, TWINKLE_COLOR)
	draw_circle(Vector2.ZERO, size * 0.25, Color.WHITE)
	draw_set_transform(Vector2.ZERO)


## Where the body is t seconds into the flight: fast at first, then slowing
## as it gets far away.
func _flight_position(t: float) -> Vector2:
	return _direction * _distance * _ease_out(t / FLIGHT_TIME)
