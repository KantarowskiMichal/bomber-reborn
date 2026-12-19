class_name PoisonDeathEffect
extends Node2D
## Death animation for a player killed by poison mist (see Player.poison).
## Purely visual: the player is already out of the round - this is a
## look-alike of their body.
##
## 1. Choking: the body, gone fully green, swells and shakes, its eyes
##    bulging; then they snap shut into crosses.
## 2. Collapse: it sags and melts into a bubbling green puddle, the crossed
##    eyes left floating on it.
## 3. Fumes: the puddle's bubbles pop and a cloud of green fumes rises off
##    it, then the puddle dries up.

const CHOKE_TIME := 0.55
## When the eyes snap shut, as a fraction of the choke.
const EYES_SHUT_AT := 0.75
const COLLAPSE_TIME := 0.5
const FUMES_TIME := 1.3
## Puddle size relative to the body, and how many points its edge has.
const PUDDLE_SIZE := 1.35
const PUDDLE_POINTS := 20
const BUBBLES := 6
const FUMES := 7
const BODY_TINT := Color(0.55, 1.0, 0.35)
const PUDDLE_COLOR := Color(0.32, 0.62, 0.08)
const BUBBLE_COLOR := Color(0.7, 1.0, 0.35)
const FUME_COLOR := Color(0.5, 0.85, 0.2, 0.35)
const EYE_COLOR := Color(0.05, 0.06, 0.1)

var _radius := 15.0
var _color := Color.WHITE
var _outline := PackedVector2Array()
var _time := 0.0
var _melt_sound_played := false
var _rng := RandomNumberGenerator.new()
## Puddle edge: how far out each point reaches, and its wobble phase.
var _puddle_reach := PackedFloat32Array()
var _puddle_phase := PackedFloat32Array()
## Bubbles and fumes: [where, when they start (fumes stage), size/drift].
var _bubbles: Array[Array] = []
var _fumes: Array[Array] = []


static func for_player(player: Player) -> PoisonDeathEffect:
	var effect := PoisonDeathEffect.new()
	effect.position = player.position
	effect._radius = PlayerSprite.body_radius(GameSettings.player_hitbox_size * 0.5)
	effect._color = player.player_color * BODY_TINT
	effect._outline = PlayerShapes.by_name(player.get_shape(), effect._radius)
	effect._rng.seed = hash([player.get_player_id(), player.grid_pos])
	effect._prepare()
	return effect


func _prepare() -> void:
	for i in PUDDLE_POINTS:
		_puddle_reach.append(_rng.randf_range(0.8, 1.15))
		_puddle_phase.append(_rng.randf() * TAU)
	for i in BUBBLES:
		var at := Vector2(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.5, 0.5)) * _radius
		_bubbles.append([at, _rng.randf_range(0.0, FUMES_TIME * 0.7), _rng.randf_range(2.0, 4.0)])
	for i in FUMES:
		var at := Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.3, 0.3)) * _radius
		var drift := Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-40.0, -25.0))
		_fumes.append([at, _rng.randf_range(0.0, FUMES_TIME * 0.5), drift])


func _ready() -> void:
	z_as_relative = false
	z_index = DeathEffect.Z_INDEX


func _process(delta: float) -> void:
	_time += delta
	if not _melt_sound_played and _time >= CHOKE_TIME:
		_melt_sound_played = true
		Arena.play_sound_everywhere_in(Arena.of(self), &"player_melt")
	if _time >= CHOKE_TIME + COLLAPSE_TIME + FUMES_TIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _time < CHOKE_TIME:
		_draw_choking(_time / CHOKE_TIME)
		return
	var melt := clampf((_time - CHOKE_TIME) / COLLAPSE_TIME, 0.0, 1.0)
	var fumes_t := _time - CHOKE_TIME - COLLAPSE_TIME
	var dry := clampf((fumes_t - FUMES_TIME * 0.5) / (FUMES_TIME * 0.5), 0.0, 1.0)
	_draw_puddle(_ease_out(melt), 1.0 - dry)
	if melt < 1.0:
		# The body sagging down into it.
		var body_scale := Vector2(1.0 + 0.25 * melt, 1.0 - 0.85 * melt) * (1.0 - 0.25 * melt)
		_draw_body(Vector2(0, _radius * 0.35 * melt), body_scale, Color(_color, 1.0 - melt * melt))
	# The crossed eyes floating on the puddle, sinking as it dries.
	_draw_crossed_eyes(Vector2(0, _radius * 0.15 + sin(_time * 5.0)), (1.0 - dry) * (0.6 + 0.4 * (1.0 - melt)))
	if fumes_t > 0.0:
		_draw_bubbles(fumes_t, 1.0 - dry)
		_draw_fumes(fumes_t)


## Swelling and shaking, eyes bulging - then shut tight.
func _draw_choking(k: float) -> void:
	var shake := Vector2(sin(_time * 63.0), cos(_time * 49.0)) * (1.0 + 2.0 * k)
	var swell := 1.0 + 0.18 * k + 0.05 * sin(_time * 30.0)
	_draw_body(shake, Vector2(swell, swell), _color)
	draw_set_transform(shake, 0.0, Vector2(swell, swell))
	if k < EYES_SHUT_AT:
		var bulge := 1.0 + 0.5 * k
		for side in [-1, 1]:
			var eye := _eye_center(side)
			draw_circle(eye, _eye_radius() * bulge, Color.WHITE)
			draw_circle(eye + Vector2(0, -_eye_radius() * 0.3), _eye_radius() * 0.3, EYE_COLOR)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_set_transform(Vector2.ZERO)
		_draw_crossed_eyes(shake, swell)


func _draw_body(offset: Vector2, body_scale: Vector2, color: Color) -> void:
	draw_set_transform(offset, 0.0, body_scale)
	draw_colored_polygon(_outline, color)
	var closed := _outline.duplicate()
	closed.append(closed[0])
	draw_polyline(closed, Color(color.darkened(0.5), color.a), 2.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_crossed_eyes(offset: Vector2, size: float) -> void:
	if size <= 0.05:
		return
	var r := _eye_radius() * size
	for side in [-1, 1]:
		var eye := offset + _eye_center(side) * size
		draw_line(eye + Vector2(-r, -r), eye + Vector2(r, r), EYE_COLOR, 2.0, true)
		draw_line(eye + Vector2(-r, r), eye + Vector2(r, -r), EYE_COLOR, 2.0, true)


func _draw_puddle(spread: float, alpha: float) -> void:
	var radius := _radius * PUDDLE_SIZE * spread
	if radius <= 1.0 or alpha <= 0.0:
		return
	var points := PackedVector2Array()
	for i in PUDDLE_POINTS:
		var angle := TAU * i / PUDDLE_POINTS
		var wobble := 1.0 + 0.07 * sin(_time * 4.0 + _puddle_phase[i])
		points.append(Vector2(cos(angle), sin(angle) * 0.8) * radius * _puddle_reach[i] * wobble
			+ Vector2(0, _radius * 0.3))
	draw_colored_polygon(points, Color(PUDDLE_COLOR, 0.9 * alpha))
	# A wet shine on it.
	draw_set_transform(Vector2(-radius * 0.25, 0.0), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, radius * 0.3, Color(BUBBLE_COLOR, 0.25 * alpha))
	draw_set_transform(Vector2.ZERO)


## Bubbles swelling on the puddle and popping.
func _draw_bubbles(t: float, alpha: float) -> void:
	for bubble in _bubbles:
		var age: float = t - bubble[1]
		if age < 0.0 or age > 0.5:
			continue
		var k := age / 0.5
		var at: Vector2 = bubble[0] + Vector2(0, _radius * 0.3)
		if k < 0.8:
			draw_arc(at, bubble[2] * (0.4 + k), 0.0, TAU, 12, Color(BUBBLE_COLOR, 0.8 * alpha), 1.3, true)
		else:
			var pop := (k - 0.8) / 0.2
			for i in 5:
				var dir := Vector2.RIGHT.rotated(TAU * i / 5.0)
				draw_circle(at + dir * bubble[2] * (1.2 + 2.0 * pop), 1.0, Color(BUBBLE_COLOR, alpha * (1.0 - pop)))


## Green fumes curling up off the puddle.
func _draw_fumes(t: float) -> void:
	for fume in _fumes:
		var age: float = t - fume[1]
		if age < 0.0 or age > 0.9:
			continue
		var k := age / 0.9
		var color := FUME_COLOR
		color.a *= sin(PI * k)
		var at: Vector2 = fume[0] + fume[2] * age + Vector2(sin(age * 6.0 + fume[1] * 10.0) * 4.0, 0)
		draw_circle(at, _radius * (0.25 + 0.4 * k), color)


func _eye_center(side: int) -> Vector2:
	return Vector2(side * _radius * 0.26, -_radius * 0.02)


func _eye_radius() -> float:
	return _radius * 0.2


static func _ease_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - k) * (1.0 - k)
