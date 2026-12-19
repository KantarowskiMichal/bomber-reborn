class_name SkyDrop
extends Node2D
## Something falling from the sky onto one tile (sudden death, see
## SuddenDeath): a crosshair marks the spot - turning from yellow to red,
## closing in and blinking faster as the moment comes - then a bomb or a
## missile drops out of the sky onto it.
##
## Only the picture: on the host, SuddenDeath does what happens when it
## lands (`landed`). Clients show the same, as the host says.

signal landed(drop: SkyDrop)

enum Kind { BOMB, MISSILE }

## Seconds the object is seen falling (the end of the warning time).
const FALL_TIME := { Kind.BOMB: 0.55, Kind.MISSILE: 0.32 }
## Where it falls from, above the tile.
const FALL_HEIGHT := 900.0
const RING_RADIUS := 26.0
const WARN_COLOR := Color(1.0, 0.85, 0.2)
const DANGER_COLOR := Color(1.0, 0.2, 0.15)
const SHADOW_COLOR := Color(0, 0, 0, 0.35)
const BombTexture := preload("res://game/bomb/bomb.svg")
## Seconds the landing (dust or flash) shows before this goes.
const IMPACT_TIME := 0.35

var kind := Kind.BOMB
var cell := Vector2i.ZERO
## Seconds from the crosshair appearing to the landing.
var warning := 1.0

var _time := 0.0
var _landed := false
var _cancelled := false
var _fade := 1.0
var _sound_played := false
## Draws what's falling, over everything (players stand at z 10).
var _faller: Node2D


func setup(drop_kind: Kind, target: Vector2i, warning_time: float) -> void:
	kind = drop_kind
	cell = target
	warning = maxf(warning_time, _fall_time())
	position = Grid.grid_to_world(cell)
	z_index = 3  # the crosshair over the floor and power-ups (the faller goes higher - see _faller)


## Seconds it is seen falling.
func _fall_time() -> float:
	return FALL_TIME[kind]


func _ready() -> void:
	_faller = Node2D.new()
	_faller.z_index = 25
	_faller.z_as_relative = false
	_faller.draw.connect(_draw_faller)
	add_child(_faller)
	Arena.play_sound_everywhere_in(Arena.of(self), &"sky_target")


## The round is over: the crosshair fades and nothing lands.
func cancel() -> void:
	_cancelled = true


func _process(delta: float) -> void:
	_time += delta
	if _cancelled:
		_fade -= delta * 3.0
		if _fade <= 0.0:
			queue_free()
		queue_redraw()
		_faller.queue_redraw()
		return
	var falling_from := warning - _fall_time()
	if not _sound_played and _time >= falling_from:
		_sound_played = true
		Arena.play_sound_everywhere_in(Arena.of(self), &"sky_whistle" if kind == Kind.BOMB else &"missile_whoosh")
	if not _landed and _time >= warning:
		_landed = true
		landed.emit(self)
	if _time >= warning + IMPACT_TIME:
		queue_free()
	queue_redraw()
	_faller.queue_redraw()


func _draw() -> void:
	if _time < warning:
		_draw_crosshair(clampf(_time / warning, 0.0, 1.0))
	else:
		_draw_impact((_time - warning) / IMPACT_TIME)


func _draw_crosshair(progress: float) -> void:
	var color := WARN_COLOR.lerp(DANGER_COLOR, progress)
	var blink := 0.55 + 0.45 * sin(_time * (6.0 + 22.0 * progress))
	color.a = blink * _fade
	# The shadow of what's coming grows as it gets close.
	var shadow := Color(SHADOW_COLOR, SHADOW_COLOR.a * progress * progress * _fade)
	draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 8.0 + 16.0 * progress, shadow)
	draw_set_transform(Vector2.ZERO)
	draw_arc(Vector2.ZERO, RING_RADIUS, 0.0, TAU, 40, color, 3.0, true)
	var inner := lerpf(RING_RADIUS - 4.0, 5.0, progress)
	draw_arc(Vector2.ZERO, inner, 0.0, TAU, 28, Color(color, color.a * 0.8), 2.0, true)
	var spin := _time * 1.5
	for i in 4:
		var direction := Vector2.from_angle(spin + i * TAU / 4.0)
		draw_line(direction * (RING_RADIUS - 8.0), direction * (RING_RADIUS + 7.0), color, 3.0, true)
	draw_circle(Vector2.ZERO, 2.5, color)


## What's falling: high above at first, landing at the end of the warning.
func _draw_faller() -> void:
	var t := (_time - (warning - _fall_time())) / _fall_time()
	if t < 0.0 or t >= 1.0 or _cancelled:
		return
	var height := FALL_HEIGHT * (1.0 - t * t)
	if kind == Kind.BOMB:
		var size := 50.0
		var wobble := sin(_time * 14.0) * 0.15
		_faller.draw_set_transform(Vector2(0, -height), wobble, Vector2.ONE)
		_faller.draw_texture_rect(BombTexture, Rect2(-size * 0.5, -size * 0.5, size, size), false)
		_faller.draw_circle(Vector2(size * 0.22, -size * 0.45), 4.0 + 2.0 * sin(_time * 40.0), Color(1, 0.8, 0.3))
		_faller.draw_set_transform(Vector2.ZERO)
	else:
		_draw_missile(_faller, Vector2(0, -height))


## Nose down, fins up top, a flickering flame and a trail of smoke.
func _draw_missile(canvas: CanvasItem, at: Vector2) -> void:
	for i in 5:
		var puff := at + Vector2(sin(_time * 9.0 + i) * 3.0, -34.0 - i * 16.0)
		canvas.draw_circle(puff, 5.0 + i * 1.5, Color(0.8, 0.8, 0.85, 0.35 - i * 0.06))
	var flame := 14.0 + 6.0 * sin(_time * 50.0)
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -22), at + Vector2(6, -22), at + Vector2(0, -22 - flame)]),
		Color(1.0, 0.6, 0.15))
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -22), at + Vector2(3, -22), at + Vector2(0, -22 - flame * 0.6)]),
		Color(1.0, 0.95, 0.5))
	# Fins.
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -10), at + Vector2(-15, -24), at + Vector2(-7, -20)]), Color("8a1c1c"))
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(7, -10), at + Vector2(15, -24), at + Vector2(7, -20)]), Color("8a1c1c"))
	# Body and nose.
	canvas.draw_rect(Rect2(at + Vector2(-7, -22), Vector2(14, 26)), Color("d9dde6"))
	canvas.draw_rect(Rect2(at + Vector2(-7, -8), Vector2(14, 4)), Color("c0392b"))
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 4), at + Vector2(7, 4), at + Vector2(0, 18)]), Color("c0392b"))


func _draw_impact(t: float) -> void:
	if _cancelled or t >= 1.0:
		return
	if kind == Kind.BOMB:
		# A puff of dust where it hit the floor.
		for i in 6:
			var direction := Vector2.from_angle(TAU * i / 6.0)
			draw_circle(direction * (14.0 + t * 18.0) + Vector2(0, 6), 7.0 * (1.0 - t), Color(0.8, 0.78, 0.7, 0.6 * (1.0 - t)))
	else:
		draw_circle(Vector2.ZERO, 20.0 + t * 30.0, Color(1, 1, 0.85, 0.7 * (1.0 - t)))
