class_name ShatterEffect
extends DeathEffect
## Death animation: glowing cracks run through the burnt body and it bursts
## into shards that fly outward (pushed a little further by the blast),
## spinning and slowing down, with a few sparks.

## Cracks glow this long before the body breaks.
const CRACK_TIME := 0.12
## How long a shard flies before it's gone (random in this range).
const SHARD_LIFE := Vector2(0.6, 0.9)
const SHARD_SPEED := Vector2(70.0, 150.0)
const WIND_PUSH := 60.0
## The body is cut into at least this many shards.
const MIN_SHARDS := 10
const SPARKS := 10

## Shards: outline (relative to its own center), start center, velocity,
## spin (radians/s), life and color.
var _shard_points: Array[PackedVector2Array] = []
var _shard_center := PackedVector2Array()
var _shard_velocity := PackedVector2Array()
var _shard_spin := PackedFloat32Array()
var _shard_life := PackedFloat32Array()
var _shard_color := PackedColorArray()
var _spark_velocity := PackedVector2Array()


## Cuts the body into triangles from its center (halving the biggest ones
## until there are enough), each flying away from the center.
func _prepare() -> void:
	var triangles: Array[PackedVector2Array] = []
	for i in _outline.size():
		triangles.append(PackedVector2Array([Vector2.ZERO, _outline[i], _outline[(i + 1) % _outline.size()]]))
	while triangles.size() < MIN_SHARDS:
		triangles.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool:
			return _area(a) > _area(b))
		var big: PackedVector2Array = triangles.pop_front()
		var mid := (big[1] + big[2]) * 0.5
		triangles.append(PackedVector2Array([big[0], big[1], mid]))
		triangles.append(PackedVector2Array([big[0], mid, big[2]]))

	var charred := _charred_color()
	for triangle in triangles:
		var center := (triangle[0] + triangle[1] + triangle[2]) / 3.0
		var local := PackedVector2Array()
		for p in triangle:
			local.append(p - center)
		_shard_points.append(local)
		_shard_center.append(center)
		var out := center.normalized() if center != Vector2.ZERO else _wind
		_shard_velocity.append(out.rotated(_rng.randf_range(-0.3, 0.3)) * _rng.randf_range(SHARD_SPEED.x, SHARD_SPEED.y)
			+ _wind * WIND_PUSH)
		_shard_spin.append(_rng.randf_range(-12.0, 12.0))
		_shard_life.append(_rng.randf_range(SHARD_LIFE.x, SHARD_LIFE.y))
		_shard_color.append(charred.lightened(_rng.randf_range(-0.1, 0.12)))
	for i in SPARKS:
		_spark_velocity.append(Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(150.0, 260.0))


func _finale_duration() -> float:
	return CRACK_TIME + SHARD_LIFE.y


func _finale_sound() -> StringName:
	return &"player_shatter"


func _draw_finale(t: float) -> void:
	if t < CRACK_TIME:
		_draw_body(Vector2.ZERO, Vector2.ONE, 0.0, _charred_color(), true)
		var glow := Color(EMBER_COLOR, t / CRACK_TIME)
		for i in range(0, _outline.size(), maxi(1, _outline.size() / 5)):
			draw_line(Vector2.ZERO, _outline[i] * 0.85, glow, 2.0)
		return

	var age := t - CRACK_TIME
	for i in _shard_points.size():
		var k := age / _shard_life[i]
		if k >= 1.0:
			continue
		# Slowing down as it goes (drag).
		var travel := _shard_velocity[i] * age * (1.0 - 0.45 * k)
		var color := _shard_color[i]
		color.a = 1.0 - smoothstep(0.6, 1.0, k)
		draw_set_transform(_shard_center[i] + travel, _shard_spin[i] * age, Vector2.ONE * (1.0 - 0.3 * k))
		draw_colored_polygon(_shard_points[i], color)
		draw_set_transform(Vector2.ZERO)

	var spark_k := age / 0.3
	if spark_k < 1.0:
		for velocity in _spark_velocity:
			var p := velocity * age * (1.0 - 0.4 * spark_k)
			draw_line(p, p - velocity * 0.03, Color(EMBER_COLOR, 1.0 - spark_k), 2.0)


static func _area(triangle: PackedVector2Array) -> float:
	return absf((triangle[1] - triangle[0]).cross(triangle[2] - triangle[0])) * 0.5
